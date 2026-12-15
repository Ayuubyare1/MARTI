import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/supabase_service.dart';
import '../widgets/top_banner.dart';

class MyReinvitedSheet extends StatefulWidget {
  final Map<String, dynamic> event;
  const MyReinvitedSheet({super.key, required this.event});

  @override
  State<MyReinvitedSheet> createState() => _MyReinvitedSheetState();
}

class _MyReinvitedSheetState extends State<MyReinvitedSheet> {
  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    TopBanner.show(
      context,
      title: "Copied!",
      message: "Personal referral code copied: $text",
      icon: Icons.copy_rounded,
      color: const Color(0xFF00C9FF),
    );
  }

  void _confirmRemove(BuildContext context, Map<String, dynamic> guest) {
    final bool isScanned = guest['scanned'] == true;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(
              isScanned ? Icons.qr_code_scanner : Icons.person_remove,
              color: isScanned ? Colors.orange : Colors.red,
              size: 24,
            ),
            const SizedBox(width: 10),
            Text(
              isScanned ? "Already Scanned" : "Remove Re-invite?",
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        content: isScanned
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "${guest['name']} has already been scanned and is currently at the venue.",
                    style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 14, height: 1.5),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orange.withOpacity(0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: Colors.orange, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            "Cannot remove a guest who is already at the venue.",
                            style: TextStyle(color: Colors.orange.shade300, fontSize: 12, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : Text(
                "Are you sure you want to revoke your invite for ${guest['name']}? They will no longer be able to use your code.",
                style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 14, height: 1.5),
              ),
        actions: isScanned
            ? [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white.withOpacity(0.1),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text("OK", style: TextStyle(color: Colors.white)),
                ),
              ]
            : [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text("Cancel", style: TextStyle(color: Colors.white.withOpacity(0.5))),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () async {
                    if (guest['docId'] != null) {
                      try {
                        await SupabaseService.instance.client
                            .from('requests')
                            .delete()
                            .eq('id', guest['docId']);
                      } catch (_) {}
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      TopBanner.show(
                        context,
                        title: "Revoked",
                        message: "${guest['name']}'s invite has been revoked.",
                        icon: Icons.person_remove_rounded,
                        color: Colors.redAccent,
                      );
                    }
                  },
                  child: const Text("Remove", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color color = (widget.event['color'] as Color?) ?? const Color(0xFFFC466B);
    final user = SupabaseService.instance.currentUser;
    final String eventId = (widget.event['id'] ?? '').toString();

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.82,
        decoration: BoxDecoration(
          color: const Color(0xFF16161D).withOpacity(0.97),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(40),
            topRight: Radius.circular(40),
          ),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: user == null
            ? const Center(child: Text("Please log in.", style: TextStyle(color: Colors.white54)))
            : StreamBuilder<List<Map<String, dynamic>>>(
                stream: Supabase.instance.client
                    .from('requests')
                    .stream(primaryKey: ['id'])
                    .eq('event_id', eventId),
                builder: (context, userReqSnap) {
                  final userReqDocs = (userReqSnap.data ?? [])
                      .where((r) {
                        final st = (r['status'] ?? '').toString();
                        return (r['applicant_id'] ?? '').toString() == user.id &&
                            st != 'Rejected' &&
                            st != 'Left';
                      })
                      .toList()
                    ..sort((a, b) {
                      final aDt = SupabaseService.parseTimestamp(a['created_at']);
                      final bDt = SupabaseService.parseTimestamp(b['created_at']);
                      if (aDt == null || bDt == null) return 0;
                      return bDt.compareTo(aDt);
                    });
                  Map<String, dynamic>? userReqData;
                  String personalReferralCode = "";
                  String codeUsed = "";
                  bool reinviteStopped = false;
                  int limit = 2;

                  if (userReqDocs.isNotEmpty) {
                    userReqData = userReqDocs.first;
                    personalReferralCode = (userReqData['personal_referral_code'] ?? '').toString().trim();
                    codeUsed = (userReqData['code_used'] ?? '').toString().trim().toUpperCase();
                    reinviteStopped = userReqData['reinvite_stopped'] == true;
                    limit = (userReqData['reinvite_limit'] as num?)?.toInt() ?? (widget.event['referralLimit'] as num?)?.toInt() ?? 2;
                  }

                  final bool allowReferral = widget.event['allowReferral'] == true;
                  final String eventPrivateCode = (widget.event['privateCode'] ?? '').toString().trim().toUpperCase();
                  final bool joinedViaReferral = codeUsed.startsWith('REF-');
                  final bool isDirectPrivate = allowReferral &&
                      !joinedViaReferral &&
                      (eventPrivateCode.isEmpty || codeUsed == eventPrivateCode);
                  final String validRefCode = (isDirectPrivate && personalReferralCode.toUpperCase().startsWith('REF-'))
                      ? personalReferralCode
                      : '';
                  final bool isAcceptedGuest = (userReqData?['status'] ?? '').toString() == 'Accepted';
                  final bool canReinvite = isAcceptedGuest && validRefCode.isNotEmpty && !reinviteStopped;

                  return StreamBuilder<List<Map<String, dynamic>>>(
                    stream: validRefCode.isNotEmpty
                        ? Supabase.instance.client
                            .from('requests')
                            .stream(primaryKey: ['id'])
                            .eq('code_used', validRefCode)
                        : const Stream.empty(),
                    builder: (context, guestsSnap) {
                      final guestDocs = (guestsSnap.data ?? [])
                          .where((gData) {
                            final st = (gData['status'] ?? '').toString();
                            return st != 'Rejected' && st != 'Left';
                          })
                          .toList();
                      final List<Map<String, dynamic>> reinvitedGuests = guestDocs.map((gData) {
                        final String rawName = (gData['applicant_display_name'] ?? '').toString().trim();
                        return {
                          'docId': gData['id'],
                          'name': rawName.isNotEmpty ? rawName : 'Guest User',
                          'status': gData['status'] == 'Accepted' ? 'Confirmed' : 'Pending',
                          'scanned': gData['is_scanned'] == true,
                        };
                      }).toList();

                      final int usedCount = reinvitedGuests.length;

                      return Column(
                        children: [
                          const SizedBox(height: 12),
                          Center(
                            child: Container(
                              width: 50, height: 5,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.3),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24.0),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: color.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(Icons.group_add, color: color, size: 24),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        "My Re-invited Guests",
                                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        "$usedCount / $limit used",
                                        style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Personal Referral Sub-Code Banner Card
                          if (canReinvite)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24.0),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: color.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: color.withOpacity(0.35), width: 1.5),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(Icons.vpn_key_rounded, color: color, size: 16),
                                            const SizedBox(width: 6),
                                            Text(
                                              "Your Personal Referral Sub-Code",
                                              style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          personalReferralCode,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 22,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 2,
                                          ),
                                        ),
                                      ],
                                    ),
                                    IconButton(
                                      onPressed: () => _copyToClipboard(personalReferralCode),
                                      icon: const Icon(Icons.copy_rounded, color: Colors.white),
                                      tooltip: "Copy Referral Code",
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.white.withOpacity(0.1),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24.0),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: reinviteStopped ? Colors.red.withOpacity(0.08) : Colors.white.withOpacity(0.04),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: reinviteStopped ? Colors.red.withOpacity(0.3) : Colors.white.withOpacity(0.1)),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      reinviteStopped ? Icons.block_rounded : Icons.lock_outline_rounded,
                                      color: reinviteStopped ? Colors.redAccent : Colors.white54,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        reinviteStopped
                                            ? "Re-inviting has been stopped by the host. Your code is disabled and hidden."
                                            : (joinedViaReferral
                                                ? "Guests who joined using a referral code cannot re-invite others."
                                                : "Re-invite is only available to guests who joined using a Private Code with re-inviting enabled."),
                                        style: TextStyle(
                                          color: reinviteStopped ? Colors.red.shade200 : Colors.white.withOpacity(0.5),
                                          fontSize: 13,
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          const SizedBox(height: 20),

                          // Guests List
                          Expanded(
                            child: reinvitedGuests.isEmpty
                                ? Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(32.0),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            canReinvite
                                                ? Icons.group_add_outlined 
                                                : Icons.block_outlined,
                                            size: 48,
                                            color: Colors.white.withOpacity(0.2),
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            canReinvite
                                                ? "You haven't re-invited anyone yet."
                                                : (reinviteStopped ? "Re-invite stopped." : "No re-invite access."),
                                            style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 15),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            canReinvite
                                                ? "Share your personal referral code above with up to $limit friends to invite them to this event!"
                                                : (reinviteStopped
                                                    ? "Your re-invite privilege has been stopped by the host."
                                                    : "This feature is only available to direct Private Code guests."),
                                            textAlign: TextAlign.center,
                                            style: TextStyle(color: Colors.white.withOpacity(0.35), fontSize: 12, height: 1.4),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                                    physics: const BouncingScrollPhysics(),
                                    itemCount: reinvitedGuests.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                                    itemBuilder: (context, i) {
                                      final guest = reinvitedGuests[i];
                                      final isScanned = guest['scanned'] == true;

                                      return Container(
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.04),
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(
                                            color: isScanned
                                                ? const Color(0xFF92FE9D).withOpacity(0.3)
                                                : Colors.white.withOpacity(0.08),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Stack(
                                              children: [
                                                CircleAvatar(
                                                  radius: 22,
                                                  backgroundColor: color.withOpacity(0.2),
                                                  child: Text(
                                                    guest['name'][0].toUpperCase(),
                                                    style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 18),
                                                  ),
                                                ),
                                                if (isScanned)
                                                  Positioned(
                                                    right: 0, bottom: 0,
                                                    child: Container(
                                                      width: 14, height: 14,
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFF92FE9D),
                                                        shape: BoxShape.circle,
                                                        border: Border.all(color: const Color(0xFF16161D), width: 2),
                                                      ),
                                                      child: const Icon(Icons.check, size: 8, color: Colors.black),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Text(
                                                        guest['name'],
                                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                                      ),
                                                      if (isScanned) ...[
                                                        const SizedBox(width: 6),
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                          decoration: BoxDecoration(
                                                            color: const Color(0xFF92FE9D).withOpacity(0.15),
                                                            borderRadius: BorderRadius.circular(6),
                                                          ),
                                                          child: const Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              Icon(Icons.qr_code_scanner, size: 10, color: Color(0xFF92FE9D)),
                                                              SizedBox(width: 3),
                                                              Text("At Venue", style: TextStyle(color: Color(0xFF92FE9D), fontSize: 10, fontWeight: FontWeight.bold)),
                                                            ],
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                    decoration: BoxDecoration(
                                                      color: guest['status'] == 'Confirmed'
                                                          ? const Color(0xFF92FE9D).withOpacity(0.15)
                                                          : Colors.orange.withOpacity(0.15),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Text(
                                                      guest['status'],
                                                      style: TextStyle(
                                                        color: guest['status'] == 'Confirmed' ? const Color(0xFF92FE9D) : Colors.orange,
                                                        fontSize: 11, fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            // Remove button
                                            GestureDetector(
                                              onTap: () => _confirmRemove(context, guest),
                                              child: Tooltip(
                                                message: isScanned ? "Already at venue — cannot remove" : "Revoke invite",
                                                child: Container(
                                                  padding: const EdgeInsets.all(8),
                                                  decoration: BoxDecoration(
                                                    color: isScanned
                                                        ? Colors.white.withOpacity(0.04)
                                                        : Colors.red.withOpacity(0.12),
                                                    borderRadius: BorderRadius.circular(12),
                                                    border: Border.all(
                                                      color: isScanned
                                                          ? Colors.white.withOpacity(0.08)
                                                          : Colors.red.withOpacity(0.3),
                                                    ),
                                                  ),
                                                  child: Icon(
                                                    Icons.person_remove_outlined,
                                                    color: isScanned ? Colors.white.withOpacity(0.2) : Colors.red.shade400,
                                                    size: 18,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}
