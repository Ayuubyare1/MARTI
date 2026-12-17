import 'dart:ui';
import 'package:flutter/material.dart';
import '../services/supabase_service.dart';
import '../widgets/top_banner.dart';

/// Bottom sheet enabling an event host to directly invite registered users,
/// pick the invitation code tier, and (for paid events) choose Free vs Paid entry.
class InviteGuestSheet extends StatefulWidget {
  final Map<String, dynamic> event;

  const InviteGuestSheet({super.key, required this.event});

  @override
  State<InviteGuestSheet> createState() => _InviteGuestSheetState();
}

class _InviteGuestSheetState extends State<InviteGuestSheet> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _messageController = TextEditingController();

  List<Map<String, dynamic>> _users = [];
  final Map<String, Map<String, dynamic>> _selectedUsers = {};
  bool _loadingUsers = true;
  bool _sending = false;
  String _searchQuery = '';

  late String _selectedTier; // 'regular', 'vip', 'private'
  bool _isFreeInvite = true;

  @override
  void initState() {
    super.initState();
    final regEnabled = widget.event['regularEnabled'] ?? true;
    final vipEnabled = widget.event['vipEnabled'] ?? true;
    if (regEnabled) {
      _selectedTier = 'regular';
    } else if (vipEnabled) {
      _selectedTier = 'vip';
    } else {
      _selectedTier = 'private';
    }
    _isFreeInvite = !(widget.event['isPaid'] == true);
    _loadUsers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    try {
      final currentUid = SupabaseService.instance.currentUserId;
      final rows = await SupabaseService.instance.client
          .from('users')
          .select('id, display_name, username, email')
          .order('display_name');

      final filtered = rows.where((u) {
        final uid = (u['id'] ?? '').toString();
        return uid.isNotEmpty && uid != currentUid;
      }).toList();

      if (mounted) {
        setState(() {
          _users = List<Map<String, dynamic>>.from(filtered);
          _loadingUsers = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingUsers = false);
    }
  }

  double _tierPrice(String tier) {
    if (widget.event['isPaid'] != true) return 0.0;
    final pricingType = (widget.event['pricingType'] ?? 'single').toString();
    final generalStr = (widget.event['generalPrice'] ?? widget.event['price'] ?? '0').toString();
    String raw;
    if (pricingType == 'custom') {
      if (tier == 'vip') {
        raw = (widget.event['vipPrice'] ?? generalStr).toString();
      } else if (tier == 'private') {
        raw = (widget.event['privatePrice'] ?? generalStr).toString();
      } else {
        raw = (widget.event['regularPrice'] ?? generalStr).toString();
      }
    } else {
      raw = generalStr;
    }
    return double.tryParse(raw.replaceAll(RegExp(r'[^0-9.]'), '').trim()) ?? 0.0;
  }

  String _tierCode(String tier) {
    if (tier == 'vip') return (widget.event['vipCode'] ?? '').toString();
    if (tier == 'private') return (widget.event['privateCode'] ?? '').toString();
    return (widget.event['regularCode'] ?? '').toString();
  }

  List<Map<String, dynamic>> get _availableTiers {
    final List<Map<String, dynamic>> tiers = [];
    if (widget.event['regularEnabled'] ?? true) {
      tiers.add({
        'key': 'regular',
        'label': 'Regular',
        'code': _tierCode('regular'),
        'price': _tierPrice('regular'),
        'color': const Color(0xFF00C9FF),
      });
    }
    if (widget.event['vipEnabled'] ?? true) {
      tiers.add({
        'key': 'vip',
        'label': 'VIP',
        'code': _tierCode('vip'),
        'price': _tierPrice('vip'),
        'color': const Color(0xFFFDBB2D),
      });
    }
    if (widget.event['privateEnabled'] ?? true) {
      tiers.add({
        'key': 'private',
        'label': 'Private',
        'code': _tierCode('private'),
        'price': _tierPrice('private'),
        'color': const Color(0xFFFC466B),
      });
    }
    return tiers;
  }

  List<Map<String, dynamic>> get _filteredUsers {
    if (_searchQuery.isEmpty) return const [];
    return _users.where((u) {
      final name = (u['display_name'] ?? '').toString().toLowerCase();
      final uname = (u['username'] ?? '').toString().toLowerCase();
      final email = (u['email'] ?? '').toString().toLowerCase();
      final emailLocal = email.split('@').first;
      return name.contains(_searchQuery) ||
          uname.contains(_searchQuery) ||
          (_searchQuery.contains('@')
              ? email.contains(_searchQuery)
              : (name.isEmpty && uname.isEmpty && emailLocal.contains(_searchQuery)));
    }).toList();
  }

  String _userDisplayTitle(Map<String, dynamic> u) {
    final dName = (u['display_name'] ?? '').toString().trim();
    final uName = (u['username'] ?? '').toString().trim();
    final email = (u['email'] ?? '').toString().trim();
    if (dName.isNotEmpty) return dName;
    if (uName.isNotEmpty) return uName;
    if (email.isNotEmpty) return email;
    return 'Guest';
  }

  Future<void> _sendInvitation() async {
    if (_selectedUsers.isEmpty) {
      TopBanner.show(
        context,
        title: "Select Guests",
        message: "Search by name and select at least one person to invite.",
        icon: Icons.person_search_rounded,
        color: Colors.amber,
      );
      return;
    }

    final double tierPrice = _tierPrice(_selectedTier);
    final bool isFree = tierPrice <= 0 || _isFreeInvite;
    final double finalPrice = isFree ? 0.0 : tierPrice;
    final String selectedCode = _tierCode(_selectedTier);
    final String note = _messageController.text.trim();
    final recipients = _selectedUsers.values.toList();

    setState(() => _sending = true);

    int sentCount = 0;
    final List<String> sentNames = [];
    final List<String> errors = [];

    try {
      for (final user in recipients) {
        final String recipientId = (user['id'] ?? '').toString();
        final String recipientName = _userDisplayTitle(user);

        final error = await SupabaseService.instance.sendEventInvitation(
          event: widget.event,
          recipientId: recipientId,
          recipientName: recipientName,
          codeType: _selectedTier,
          codeUsed: selectedCode,
          isFreeInvite: isFree,
          ticketPrice: finalPrice,
          personalMessage: note,
        );

        if (error == null) {
          sentCount++;
          sentNames.add(recipientName);
        } else {
          errors.add(error);
        }
      }

      if (!mounted) return;

      if (sentCount == 0) {
        TopBanner.show(
          context,
          title: "Cannot Send Invite",
          message: errors.join('\n'),
          icon: Icons.info_outline_rounded,
          color: Colors.amber,
        );
        return;
      }

      final String priceLabel = isFree
          ? 'Free'
          : '\$${finalPrice % 1 == 0 ? finalPrice.toInt() : finalPrice.toStringAsFixed(2)}';

      Navigator.pop(context);
      if (errors.isEmpty) {
        final String who = sentCount == 1
            ? sentNames.first
            : "$sentCount guests (${sentNames.take(2).join(', ')}${sentCount > 2 ? ', +${sentCount - 2}' : ''})";
        TopBanner.show(
          context,
          title: sentCount == 1 ? "Invitation Sent!" : "Invitations Sent!",
          message: "$who received a ${_selectedTier.toUpperCase()} invitation ($priceLabel).",
          icon: Icons.send_rounded,
          color: const Color(0xFF10B981),
        );
      } else {
        TopBanner.show(
          context,
          title: "Sent $sentCount of ${recipients.length}",
          message: "Skipped: ${errors.first}${errors.length > 1 ? ' (+${errors.length - 1} more)' : ''}",
          icon: Icons.info_outline_rounded,
          color: Colors.amber,
        );
      }
    } catch (e) {
      if (mounted) {
        TopBanner.show(
          context,
          title: "Error",
          message: SupabaseService.safeUserError(
            e,
            fallback: "Failed to send invitation. Please try again.",
          ),
          icon: Icons.error_outline_rounded,
          color: Colors.redAccent,
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tiers = _availableTiers;
    final double activeTierPrice = _tierPrice(_selectedTier);
    final bool hasPaidTier = widget.event['isPaid'] == true && activeTierPrice > 0;
    final String fmtPrice = activeTierPrice % 1 == 0 ? activeTierPrice.toInt().toString() : activeTierPrice.toStringAsFixed(2);
    final filtered = _filteredUsers;

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        decoration: BoxDecoration(
          color: const Color(0xFF16161D).withOpacity(0.97),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 48,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00C9FF).withOpacity(0.16),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF00C9FF), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Invite Guest",
                            style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                          ),
                          Text(
                            (widget.event['title'] ?? 'Event').toString(),
                            style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 12.5),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Search Guest
                      Row(
                        children: [
                          const Text(
                            "1. Search & Select Guests",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          const Spacer(),
                          if (_selectedUsers.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF00C9FF).withOpacity(0.18),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                "${_selectedUsers.length} selected",
                                style: const TextStyle(
                                  color: Color(0xFF00C9FF),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => setState(() => _selectedUsers.clear()),
                              child: Text(
                                "Clear",
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.6),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white.withOpacity(0.12)),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(width: 14),
                            Icon(Icons.search_rounded, color: Colors.white.withOpacity(0.5), size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                                decoration: InputDecoration(
                                  hintText: "Type a letter or name to find guests...",
                                  hintStyle: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 13),
                                  border: InputBorder.none,
                                ),
                                onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                              ),
                            ),
                            if (_searchQuery.isNotEmpty)
                              IconButton(
                                icon: const Icon(Icons.clear, color: Colors.white60, size: 17),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              ),
                          ],
                        ),
                      ),

                      if (_selectedUsers.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _selectedUsers.entries.map((entry) {
                            final uid = entry.key;
                            final title = _userDisplayTitle(entry.value);
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF00C9FF).withOpacity(0.16),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFF00C9FF).withOpacity(0.5)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  GestureDetector(
                                    onTap: () => setState(() => _selectedUsers.remove(uid)),
                                    child: const Icon(Icons.close_rounded, color: Color(0xFF00C9FF), size: 15),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],

                      if (_searchQuery.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 200),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.03),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white.withOpacity(0.08)),
                          ),
                          child: _loadingUsers
                              ? const Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Center(child: CircularProgressIndicator(color: Color(0xFF00C9FF))),
                                )
                              : filtered.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.all(20),
                                      child: Center(
                                        child: Text(
                                          "No matching users found.",
                                          style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13),
                                        ),
                                      ),
                                    )
                                  : ListView.separated(
                                      shrinkWrap: true,
                                      padding: const EdgeInsets.all(8),
                                      itemCount: filtered.length,
                                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                                      itemBuilder: (ctx, i) {
                                        final u = filtered[i];
                                        final uid = (u['id'] ?? '').toString();
                                        final isSelected = _selectedUsers.containsKey(uid);
                                        final uName = (u['username'] ?? '').toString().trim();
                                        final email = (u['email'] ?? '').toString().trim();
                                        final title = _userDisplayTitle(u);

                                        return GestureDetector(
                                          onTap: () {
                                            setState(() {
                                              if (isSelected) {
                                                _selectedUsers.remove(uid);
                                              } else {
                                                _selectedUsers[uid] = u;
                                              }
                                            });
                                          },
                                          child: AnimatedContainer(
                                            duration: const Duration(milliseconds: 180),
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? const Color(0xFF00C9FF).withOpacity(0.16)
                                                  : Colors.white.withOpacity(0.03),
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(
                                                color: isSelected
                                                    ? const Color(0xFF00C9FF)
                                                    : Colors.transparent,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                CircleAvatar(
                                                  radius: 17,
                                                  backgroundColor: isSelected
                                                      ? const Color(0xFF00C9FF)
                                                      : const Color(0xFF6366F1).withOpacity(0.25),
                                                  child: Text(
                                                    title.isNotEmpty ? title[0].toUpperCase() : 'U',
                                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        title,
                                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                      Text(
                                                        uName.isNotEmpty ? "@$uName" : email,
                                                        style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 11.5),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Icon(
                                                  isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                                  color: isSelected ? const Color(0xFF00C9FF) : Colors.white.withOpacity(0.3),
                                                  size: 20,
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                        ),
                      ],

                      const SizedBox(height: 20),

                      // 2. Choose Code Type
                      const Text(
                        "2. Select Access Code Type",
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: tiers.map((tier) {
                          final key = tier['key'] as String;
                          final label = tier['label'] as String;
                          final code = tier['code'] as String;
                          final tPrice = tier['price'] as double;
                          final Color tColor = tier['color'] as Color;
                          final bool selected = _selectedTier == key;

                          return Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _selectedTier = key),
                              child: Container(
                                margin: EdgeInsets.only(right: key == tiers.last['key'] ? 0 : 8),
                                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                decoration: BoxDecoration(
                                  color: selected ? tColor.withOpacity(0.2) : Colors.white.withOpacity(0.04),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: selected ? tColor : Colors.white.withOpacity(0.1),
                                    width: selected ? 1.6 : 1.0,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      label,
                                      style: TextStyle(
                                        color: selected ? tColor : Colors.white70,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      tPrice > 0
                                          ? "\$${tPrice % 1 == 0 ? tPrice.toInt() : tPrice.toStringAsFixed(2)}"
                                          : "Free",
                                      style: TextStyle(
                                        color: tPrice > 0 ? const Color(0xFF10B981) : Colors.white54,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                    if (code.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        code,
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.45),
                                          fontSize: 9.5,
                                          fontFamily: 'monospace',
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),

                      const SizedBox(height: 20),

                      // 3. Payment Option (for paid events)
                      if (hasPaidTier) ...[
                        const Text(
                          "3. Ticket Payment for This Guest",
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _paymentOptionCard(
                                title: "Free Invite",
                                subtitle: "Guest joins free (\$0)",
                                icon: Icons.card_giftcard_rounded,
                                color: const Color(0xFF10B981),
                                selected: _isFreeInvite,
                                onTap: () => setState(() => _isFreeInvite = true),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _paymentOptionCard(
                                title: "Guest Pays",
                                subtitle: "Pays \$$fmtPrice via MARTIWOLLET",
                                icon: Icons.account_balance_wallet_rounded,
                                color: Colors.amber,
                                selected: !_isFreeInvite,
                                onTap: () => setState(() => _isFreeInvite = false),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                      ],

                      // 4. Optional Personal Note
                      Text(
                        hasPaidTier ? "4. Note (Optional)" : "3. Note (Optional)",
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _messageController,
                        maxLines: 2,
                        style: const TextStyle(color: Colors.white, fontSize: 13.5),
                        decoration: InputDecoration(
                          hintText: "Add a short welcome message...",
                          hintStyle: TextStyle(color: Colors.white.withOpacity(0.35), fontSize: 13),
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.05),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: Color(0xFF00C9FF)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),

              // Send Button
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton.icon(
                    onPressed: _sending ? null : _sendInvitation,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                    label: Text(
                      _sending
                          ? "Sending..."
                          : _selectedUsers.length > 1
                              ? "Send Invitations (${_selectedUsers.length})"
                              : "Send Invitation",
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00C9FF),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      elevation: 8,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _paymentOptionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.16) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : Colors.white.withOpacity(0.1),
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: selected ? color : Colors.white54, size: 18),
                const Spacer(),
                if (selected) Icon(Icons.check_circle_rounded, color: color, size: 16),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
