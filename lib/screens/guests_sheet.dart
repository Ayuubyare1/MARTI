import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'request_details_screen.dart';
import 'invite_guest_sheet.dart';
import '../services/supabase_service.dart';
import '../widgets/modern_confirm_dialog.dart';
import '../widgets/notify_guests_sheet.dart';

class GuestsSheet extends StatefulWidget {
  final Map<String, dynamic> event;
  const GuestsSheet({super.key, required this.event});

  @override
  State<GuestsSheet> createState() => _GuestsSheetState();
}

class _GuestsSheetState extends State<GuestsSheet> {
  String _filter = "Requests";
  final List<String> _filters = ["All", "Requests", "Regular", "VIP", "Private", "Left"];
  String _searchQuery = "";
  final TextEditingController _searchController = TextEditingController();
  StreamSubscription? _requestsSubscription;
  bool _isLoadingRealData = true;

  final List<Map<String, dynamic>> _guests = [];
  final List<Map<String, dynamic>> _leftGuests = [];
  final Set<String> _expandedInviterIds = <String>{};

  @override
  void initState() {
    super.initState();
    _listenToRealRequests();
  }

  void _listenToRealRequests() {
    final eventId = widget.event['id']?.toString();
    final eventTitle = widget.event['title']?.toString();
    final vipCode = (widget.event['vipCode'] ?? '').toString().trim();
    final regularCode = (widget.event['regularCode'] ?? '').toString().trim();
    final privateCode = (widget.event['privateCode'] ?? '').toString().trim();
    final bool allowReferral = widget.event['allowReferral'] == true;

    setState(() { _isLoadingRealData = true; });

    _requestsSubscription = Supabase.instance.client
        .from('requests')
        .stream(primaryKey: ['id'])
        .listen((rows) {
      final List<Map<String, dynamic>> matchedGuests = [];
      final List<Map<String, dynamic>> rawLeftRows = [];
      final Set<String> allRefCodes = <String>{};
      final Set<String> activeApplicantIds = <String>{};

      final sortedRows = List<Map<String, dynamic>>.from(rows)
        ..sort((a, b) {
          final aDt = SupabaseService.parseTimestamp(a['created_at']);
          final bDt = SupabaseService.parseTimestamp(b['created_at']);
          if (aDt == null || bDt == null) return 0;
          return bDt.compareTo(aDt);
        });

      for (var data in sortedRows) {
        final String docEventId = (data['event_id'] ?? '').toString();
        final String docEventTitle = (data['event_title'] ?? '').toString();
        final String codeUsed = (data['code_used'] ?? '').toString().trim();

        final bool isMatch = (eventId != null && eventId.isNotEmpty && docEventId == eventId) ||
            (eventTitle != null && eventTitle.isNotEmpty && docEventTitle.toLowerCase() == eventTitle.toLowerCase()) ||
            (vipCode.isNotEmpty && codeUsed.toUpperCase() == vipCode.toUpperCase()) ||
            (regularCode.isNotEmpty && codeUsed.toUpperCase() == regularCode.toUpperCase()) ||
            (privateCode.isNotEmpty && codeUsed.toUpperCase() == privateCode.toUpperCase());

        if (isMatch) {
          final String rawStatus = (data['status'] ?? 'Pending').toString();
          if (rawStatus == 'Rejected') continue;

          final String status = rawStatus == 'Accepted'
              ? 'Confirmed'
              : (rawStatus == 'Left' ? 'Left' : 'Pending');

          final String applicantId = (data['applicant_id'] ?? '').toString().trim();
          final String rawName = (data['applicant_display_name'] ?? '').toString().trim();
          final String name = rawName.isNotEmpty ? rawName : 'Guest User';
          final String personalRefUp = (data['personal_referral_code'] ?? '').toString().trim().toUpperCase();

          final String codeType = SupabaseService.resolveCodeTier(
            codeUsed: codeUsed,
            tierName: data['tier_name']?.toString(),
            vipCode: vipCode,
            regularCode: regularCode,
            privateCode: privateCode,
          );

          final String removedCodeUsed = (data['removed_code_used'] ?? '').toString().trim();
          final String removedTierRaw = (data['removed_tier_name'] ?? '').toString().trim();
          final String removedCodeType = (removedCodeUsed.isNotEmpty || removedTierRaw.isNotEmpty)
              ? SupabaseService.resolveCodeTier(
                  codeUsed: removedCodeUsed,
                  tierName: removedTierRaw,
                  vipCode: vipCode,
                  regularCode: regularCode,
                  privateCode: privateCode,
                )
              : '';

          final bool isDirectPrivate = codeType == 'Private' && !codeUsed.toUpperCase().startsWith('REF-');
          final String effectiveRef = (allowReferral && isDirectPrivate && personalRefUp.startsWith('REF-'))
              ? personalRefUp
              : '';

          if (status != 'Left' && effectiveRef.isNotEmpty) {
            allRefCodes.add(effectiveRef);
          }

          final guestItem = <String, dynamic>{
            "docId": data['id'],
            "name": name,
            "code": codeType,
            "codeUsed": codeUsed,
            "personalReferralCode": effectiveRef,
            "status": status,
            "scanned": data['is_scanned'] == true,
            "wasRemovedBefore": status != 'Left' && data['was_removed_before'] == true,
            "removedCodeUsed": status != 'Left' ? removedCodeUsed : '',
            "removedCodeType": status != 'Left' ? removedCodeType : '',
            "applicantId": applicantId,
            "eventId": docEventId,
            "reinvited": data['reinvited'] ?? 0,
            "reinviteLimit": data['reinvite_limit'] ?? 2,
            "reinviteStopped": data['reinvite_stopped'] ?? false,
          };

          if (status == 'Left') {
            rawLeftRows.add({
              ...guestItem,
              "canReinvite": false,
              "reinvitedGuests": <Map<String, dynamic>>[],
            });
          } else {
            if (applicantId.isNotEmpty) {
              activeApplicantIds.add(applicantId);
            }
            matchedGuests.add(guestItem);
          }
        }
      }

      // Only show users in "Left" who have NOT rejoined (one latest entry per user)
      final Set<String> seenLeftApplicants = <String>{};
      final List<Map<String, dynamic>> matchedLeft = [];
      for (final leftItem in rawLeftRows) {
        final String aid = (leftItem['applicantId'] ?? '').toString();
        if (aid.isNotEmpty) {
          if (activeApplicantIds.contains(aid)) continue;
          if (!seenLeftApplicants.add(aid)) continue;
        }
        matchedLeft.add(leftItem);
      }

      // Separate guests who joined via a REF-... sub-code into dropdowns under their inviter
      final Map<String, List<Map<String, dynamic>>> childrenByRefCode = <String, List<Map<String, dynamic>>>{};
      final List<Map<String, dynamic>> topLevelList = [];

      for (final g in matchedGuests) {
        final String usedUp = (g['codeUsed'] ?? '').toString().trim().toUpperCase();
        final bool isChild = usedUp.startsWith('REF-') || (usedUp.isNotEmpty && allRefCodes.contains(usedUp));
        if (isChild && allRefCodes.contains(usedUp)) {
          childrenByRefCode.putIfAbsent(usedUp, () => []).add(g);
        } else {
          topLevelList.add(g);
        }
      }

      final List<Map<String, dynamic>> realList = [];
      for (final g in topLevelList) {
        final String usedUp = (g['codeUsed'] ?? '').toString().trim().toUpperCase();
        final String pRef = (g['personalReferralCode'] ?? '').toString().trim().toUpperCase();
        final bool joinedViaRef = usedUp.startsWith('REF-');
        final bool isDirectPrivate = g['code'] == 'Private' && !joinedViaRef;
        final List<Map<String, dynamic>> children = pRef.isNotEmpty ? (childrenByRefCode[pRef] ?? []) : [];

        realList.add({
          ...g,
          // Only direct Private Code holders when allowReferral is ON get re-invite capability
          "canReinvite": allowReferral && isDirectPrivate && pRef.startsWith('REF-'),
          "reinvitedGuests": children,
          "reinvited": children.length,
        });
      }

      if (mounted) {
        setState(() {
          _guests.clear();
          _guests.addAll(realList);
          _leftGuests.clear();
          _leftGuests.addAll(matchedLeft);
          _isLoadingRealData = false;
        });
      }
    }, onError: (_) {
      if (mounted) setState(() { _isLoadingRealData = false; });
    });
  }

  void _acceptGuest(Map<String, dynamic> guest) async {
    setState(() {
      final idx = _guests.indexWhere((g) => g['docId'] == guest['docId']);
      if (idx != -1) _guests[idx]['status'] = 'Confirmed';
    });

    final targetEventId = widget.event['id']?.toString();
    final eventTitle = (widget.event['title'] ?? 'Event').toString();

    if (guest['docId'] != null) {
      try {
        await SupabaseService.instance.acceptRequest(
          requestId: guest['docId'].toString(),
          eventId: targetEventId,
          applicantId: guest['applicantId']?.toString(),
          eventTitle: eventTitle,
          tier: (guest['code'] ?? '').toString().toLowerCase(),
        );
      } catch (_) {}
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Text('${guest['name']} has been ACCEPTED!'),
            ],
          ),
          backgroundColor: Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _rejectGuest(Map<String, dynamic> guest) async {
    setState(() {
      _guests.removeWhere((g) => g['docId'] == guest['docId']);
    });

    double refunded = 0.0;
    if (guest['docId'] != null) {
      try {
        final eventTitle = (widget.event['title'] ?? 'Event').toString();
        refunded = await SupabaseService.instance.declineRequest(
          requestId: guest['docId'].toString(),
          applicantId: guest['applicantId']?.toString(),
          eventId: widget.event['id']?.toString(),
          eventTitle: eventTitle,
        );
      } catch (_) {}
    }

    if (mounted) {
      final refundMsg = refunded > 0
          ? " (\$${refunded.toStringAsFixed(refunded % 1 == 0 ? 0 : 2)} refunded to MARTIWOLLET)"
          : "";
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.cancel_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(child: Text('${guest['name']} has been REJECTED.$refundMsg')),
            ],
          ),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  void dispose() {
    _requestsSubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    List<Map<String, dynamic>> result;
    if (_filter == "Left") {
      result = _leftGuests;
    } else if (_filter == "All") {
      result = _guests;
    } else if (_filter == "Requests") {
      result = _guests.where((g) {
        if (g['status'] == 'Pending') return true;
        final children = (g['reinvitedGuests'] as List<Map<String, dynamic>>?) ?? [];
        return children.any((c) => c['status'] == 'Pending');
      }).toList();
    } else {
      result = _guests.where((g) => g['code'] == _filter).toList();
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      result = result.where((g) {
        if (g['name'].toString().toLowerCase().contains(q)) return true;
        final children = (g['reinvitedGuests'] as List<Map<String, dynamic>>?) ?? [];
        return children.any((c) => c['name'].toString().toLowerCase().contains(q));
      }).toList();
    }

    return result;
  }

  Color _codeColor(String code) {
    switch (code) {
      case "VIP": return const Color(0xFFFDBB2D);
      case "Private": return const Color(0xFFFC466B);
      case "Left": return Colors.blueGrey.shade300;
      default: return const Color(0xFF00C9FF);
    }
  }

  Widget _statCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withOpacity(0.14),
              color.withOpacity(0.04),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: color.withOpacity(0.28),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 17),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w900,
                fontSize: 22,
                letterSpacing: -0.5,
                shadows: [
                  Shadow(color: color.withOpacity(0.5), blurRadius: 8),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withOpacity(0.55),
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmRemove(Map<String, dynamic> guest) async {
    final bool isScanned = guest['scanned'] == true;
    if (isScanned) {
      await ModernConfirmDialog.show(
        context,
        title: "Already At Venue",
        message: "${guest['name']} is already scanned in and cannot be removed.",
        icon: Icons.qr_code_scanner_rounded,
        accentColor: Colors.orange,
        badgeText: "Checked In",
        confirmLabel: "OK",
        singleAction: true,
      );
      return;
    }

    final bool confirmed = await ModernConfirmDialog.show(
      context,
      title: "Remove Guest?",
      message: "Remove ${guest['name']} from this event? Any paid ticket is refunded to their MARTIWOLLET.",
      icon: Icons.person_remove_rounded,
      accentColor: Colors.redAccent,
      badgeText: "Auto Refund",
      confirmLabel: "Remove",
    );
    if (!confirmed) return;

    setState(() {
      _guests.removeWhere((g) => g['docId'] == guest['docId']);
    });

    double refunded = 0.0;
    final targetEventId = widget.event['id']?.toString();
    final eventTitle = (widget.event['title'] ?? 'Event').toString();
    if (guest['docId'] != null) {
      try {
        refunded = await SupabaseService.instance.removeGuest(
          requestId: guest['docId'].toString(),
          applicantId: guest['applicantId']?.toString(),
          eventId: targetEventId,
          eventTitle: eventTitle,
        );
      } catch (_) {}
    }

    if (mounted) {
      final refundMsg = refunded > 0
          ? " \$${refunded.toStringAsFixed(refunded % 1 == 0 ? 0 : 2)} refunded to MARTIWOLLET."
          : "";
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.person_remove, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(child: Text("${guest['name']} has been removed.$refundMsg")),
            ],
          ),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showRequestDetails(Map<String, dynamic> guest) {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) {
          return RequestDetailsScreen(
            guest: guest,
            eventTitle: widget.event['title'],
            onAccept: () {
              setState(() {
                final idx = _guests.indexWhere((g) => g['name'] == guest['name']);
                if (idx != -1) _guests[idx]['status'] = 'Confirmed';
              });
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("${guest['name']} has been accepted."),
                  backgroundColor: Colors.green,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            onDecline: () {
              Navigator.pop(context);
              _confirmRemove(guest);
            },
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          // Slide from left to right: start at (-1.0, 0.0) -> (0.0, 0.0)
          const begin = Offset(-1.0, 0.0);
          const end = Offset.zero;
          const curve = Curves.easeOutCubic;
          var tween = Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
          return SlideTransition(
            position: animation.drive(tween),
            child: child,
          );
        },
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.event['color'] as Color;

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        decoration: BoxDecoration(
          color: const Color(0xFF16161D).withOpacity(0.97),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(40),
            topRight: Radius.circular(40),
          ),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Column(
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
                    child: Icon(Icons.people, color: color, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.event['title'],
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          "${_guests.length} Guests total",
                          style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      NotifyGuestsSheet.show(
                        context,
                        eventId: (widget.event['id'] ?? '').toString(),
                        eventTitle: (widget.event['title'] ?? 'Event').toString(),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withOpacity(0.18),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF6366F1).withOpacity(0.45)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.campaign_rounded, color: Color(0xFF6366F1), size: 16),
                          SizedBox(width: 5),
                          Text(
                            "Notify",
                            style: TextStyle(color: Color(0xFF6366F1), fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => InviteGuestSheet(event: widget.event),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00C9FF).withOpacity(0.16),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF00C9FF).withOpacity(0.45)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF00C9FF), size: 16),
                          SizedBox(width: 5),
                          Text(
                            "Invite",
                            style: TextStyle(color: Color(0xFF00C9FF), fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ── Stats Panel ──
            Builder(
              builder: (context) {
                final allGuestsFlat = <Map<String, dynamic>>[
                  ..._guests,
                  for (final g in _guests) ...((g['reinvitedGuests'] as List<Map<String, dynamic>>?) ?? []),
                ];
                final totalGuests = allGuestsFlat.length;
                final attended = allGuestsFlat.where((g) => g['scanned'] == true).length;
                final pending = allGuestsFlat.where((g) => g['status'] == 'Pending').length;
                final vipCount = allGuestsFlat.where((g) => g['code'] == 'VIP').length;

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Row(
                    children: [
                      _statCard(
                        label: 'Total',
                        value: '$totalGuests',
                        icon: Icons.groups_rounded,
                        color: color,
                      ),
                      const SizedBox(width: 8),
                      _statCard(
                        label: 'Attended',
                        value: '$attended',
                        icon: Icons.qr_code_scanner_rounded,
                        color: const Color(0xFF92FE9D),
                      ),
                      const SizedBox(width: 8),
                      _statCard(
                        label: 'Pending',
                        value: '$pending',
                        icon: Icons.hourglass_top_rounded,
                        color: const Color(0xFFFDBB2D),
                      ),
                      const SizedBox(width: 8),
                      _statCard(
                        label: 'VIP',
                        value: '$vipCount',
                        icon: Icons.star_rounded,
                        color: const Color(0xFFFDBB2D),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 16),

            // Search Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Container(
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withOpacity(0.1)),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: "Search guests...",
                    hintStyle: TextStyle(color: Colors.white.withOpacity(0.4)),
                    prefixIcon: Icon(Icons.search, color: Colors.white.withOpacity(0.4)),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Filter chips
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemCount: _filters.length,
                itemBuilder: (context, i) {
                  final f = _filters[i];
                  final selected = _filter == f;
                  final chipColor = f == "All" ? color : _codeColor(f);
                  return GestureDetector(
                    onTap: () => setState(() => _filter = f),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: selected ? chipColor : Colors.white.withOpacity(0.07),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selected ? chipColor : Colors.white.withOpacity(0.15),
                        ),
                        boxShadow: selected
                            ? [BoxShadow(color: chipColor.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 3))]
                            : [],
                      ),
                      child: Text(
                        f,
                        style: TextStyle(
                          color: selected ? Colors.white : Colors.white.withOpacity(0.6),
                          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),

            // Guest list
            Expanded(
              child: _isLoadingRealData
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF6366F1)))
                  : _filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32.0),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF6366F1).withOpacity(0.12),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: const Color(0xFF6366F1).withOpacity(0.3)),
                                  ),
                                  child: const Icon(Icons.groups_outlined, size: 48, color: Color(0xFF6366F1)),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  "No Guests or Requests Yet",
                                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _filter == "Requests"
                                      ? "When users enter invitation codes requiring approval, their requests will show up here live."
                                      : (_filter == "Left"
                                          ? "No guests have voluntarily left this event."
                                          : "No attendees have registered for this event yet."),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13, height: 1.5),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                      physics: const BouncingScrollPhysics(),
                      itemCount: _filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, i) {
                        final guest = _filtered[i];
                        final bool canReinvite = guest['canReinvite'] == true;
                        final List<Map<String, dynamic>> reinvitedChildren =
                            (guest['reinvitedGuests'] as List<Map<String, dynamic>>?) ?? [];
                        final String guestDocId = (guest['docId'] ?? '').toString();
                        final bool isExpanded = _expandedInviterIds.contains(guestDocId);
                        final isScanned = guest['scanned'] == true;
                        final cColor = _codeColor(guest['code']);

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
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: canReinvite
                                    ? () {
                                        setState(() {
                                          if (isExpanded) {
                                            _expandedInviterIds.remove(guestDocId);
                                          } else {
                                            _expandedInviterIds.add(guestDocId);
                                          }
                                        });
                                      }
                                    : null,
                                child: _buildGuestHeaderRow(guest, cColor, isScanned, canReinvite: canReinvite, reinvitedCount: reinvitedChildren.length, isExpanded: isExpanded),
                              ),

                              // Collapsible Drop-down for re-invited guests (hidden until inviter is tapped!)
                              if (canReinvite && isExpanded) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFC466B).withOpacity(0.06),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: const Color(0xFFFC466B).withOpacity(0.22)),
                                  ),
                                  child: reinvitedChildren.isEmpty
                                      ? Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                                          child: Text(
                                            "No re-invited guests yet.",
                                            style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 12),
                                          ),
                                        )
                                      : Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Padding(
                                              padding: const EdgeInsets.only(bottom: 8, left: 4),
                                              child: Text(
                                                "Re-invited by ${guest['name']} (${reinvitedChildren.length})",
                                                style: const TextStyle(
                                                  color: Color(0xFFFC466B),
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            ...reinvitedChildren.map((child) {
                                              final childScanned = child['scanned'] == true;
                                              return Container(
                                                margin: const EdgeInsets.only(bottom: 8),
                                                padding: const EdgeInsets.all(10),
                                                decoration: BoxDecoration(
                                                  color: Colors.white.withOpacity(0.04),
                                                  borderRadius: BorderRadius.circular(12),
                                                  border: Border.all(color: Colors.white.withOpacity(0.07)),
                                                ),
                                                child: _buildGuestHeaderRow(
                                                  child,
                                                  const Color(0xFFFC466B),
                                                  childScanned,
                                                  compact: true,
                                                ),
                                              );
                                            }),
                                          ],
                                        ),
                                ),
                              ],

                              // Private code re-invite controls (only for direct Private Code holders, never REF-... joiners)
                              if (canReinvite) ...[
                                const SizedBox(height: 12),
                                Divider(color: Colors.white.withOpacity(0.07)),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text("Re-inviting", style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 12)),
                                        const SizedBox(height: 2),
                                        Text(
                                          guest['reinviteStopped'] == true
                                              ? "Stopped"
                                              : "${reinvitedChildren.length}/${guest['reinviteLimit']} used",
                                          style: TextStyle(
                                            color: guest['reinviteStopped'] == true ? Colors.red.shade300 : const Color(0xFFFC466B),
                                            fontWeight: FontWeight.bold, fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        if (guest['reinviteStopped'] != true)
                                          GestureDetector(
                                            onTap: () => _showChangeLimitDialog(guest),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFC466B).withOpacity(0.15),
                                                borderRadius: BorderRadius.circular(10),
                                                border: Border.all(color: const Color(0xFFFC466B).withOpacity(0.3)),
                                              ),
                                              child: const Row(
                                                children: [
                                                  Icon(Icons.edit, size: 13, color: Color(0xFFFC466B)),
                                                  SizedBox(width: 4),
                                                  Text("Change Limit", style: TextStyle(color: Color(0xFFFC466B), fontSize: 11, fontWeight: FontWeight.bold)),
                                                ],
                                              ),
                                            ),
                                          ),
                                        const SizedBox(width: 8),
                                        GestureDetector(
                                          onTap: () async {
                                            final bool newStopped = !(guest['reinviteStopped'] == true);
                                            setState(() {
                                              final idx = _guests.indexWhere((g) => g['docId'] == guest['docId']);
                                              if (idx != -1) {
                                                _guests[idx]['reinviteStopped'] = newStopped;
                                              }
                                            });
                                            if (guest['docId'] != null) {
                                              try {
                                                await SupabaseService.instance.client
                                                    .from('requests')
                                                    .update({'reinvite_stopped': newStopped})
                                                    .eq('id', guest['docId']);
                                              } catch (_) {}
                                            }
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: guest['reinviteStopped'] == true
                                                  ? Colors.green.withOpacity(0.15)
                                                  : Colors.red.withOpacity(0.15),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(
                                                color: guest['reinviteStopped'] == true
                                                    ? Colors.green.withOpacity(0.4)
                                                    : Colors.red.withOpacity(0.4),
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  guest['reinviteStopped'] == true ? Icons.play_arrow : Icons.block,
                                                  size: 13,
                                                  color: guest['reinviteStopped'] == true ? Colors.green : Colors.red,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  guest['reinviteStopped'] == true ? "Resume" : "Stop",
                                                  style: TextStyle(
                                                    color: guest['reinviteStopped'] == true ? Colors.green : Colors.red,
                                                    fontSize: 11, fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuestHeaderRow(
    Map<String, dynamic> guest,
    Color cColor,
    bool isScanned, {
    bool canReinvite = false,
    int reinvitedCount = 0,
    bool isExpanded = false,
    bool compact = false,
  }) {
    final String nameStr = (guest['name'] ?? 'G').toString();
    final String initial = nameStr.isNotEmpty ? nameStr[0].toUpperCase() : 'G';
    return Row(
      children: [
        Stack(
          children: [
            CircleAvatar(
              radius: compact ? 17 : 22,
              backgroundColor: cColor.withOpacity(0.2),
              child: Text(
                initial,
                style: TextStyle(color: cColor, fontWeight: FontWeight.bold, fontSize: compact ? 14 : 18),
              ),
            ),
            if (isScanned)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 14,
                  height: 14,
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
                  Flexible(
                    child: Text(
                      nameStr,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: compact ? 13.5 : 15),
                      overflow: TextOverflow.ellipsis,
                    ),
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
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: cColor.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      (guest['codeUsed'] ?? '').toString().isNotEmpty
                          ? "${guest['code']} • ${guest['codeUsed']}"
                          : (guest['code'] ?? 'Regular').toString(),
                      style: TextStyle(color: cColor, fontSize: 10.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: guest['status'] == 'Confirmed'
                          ? const Color(0xFF92FE9D).withOpacity(0.15)
                          : (guest['status'] == 'Left'
                              ? Colors.blueGrey.withOpacity(0.22)
                              : Colors.orange.withOpacity(0.15)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      guest['status'],
                      style: TextStyle(
                        color: guest['status'] == 'Confirmed'
                            ? const Color(0xFF92FE9D)
                            : (guest['status'] == 'Left' ? Colors.blueGrey.shade200 : Colors.orange),
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (guest['wasRemovedBefore'] == true)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.redAccent.withOpacity(0.45)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.history_rounded, color: Colors.redAccent, size: 11),
                          SizedBox(width: 4),
                          Text(
                            "Removed Earlier",
                            style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  if (!canReinvite && guest['reinviteStopped'] == true && guest['status'] != 'Left')
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.withOpacity(0.35)),
                      ),
                      child: Text(
                        "Re-invite Stopped",
                        style: TextStyle(color: Colors.red.shade300, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  if (canReinvite)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFC466B).withOpacity(0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFC466B).withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            "Re-invited ($reinvitedCount)",
                            style: const TextStyle(color: Color(0xFFFC466B), fontSize: 10.5, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                            color: const Color(0xFFFC466B),
                            size: 14,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (guest['wasRemovedBefore'] == true && guest['status'] != 'Left') ...[
                const SizedBox(height: 6),
                Builder(
                  builder: (context) {
                    final String prevCode = (guest['removedCodeUsed'] ?? '').toString().trim();
                    final String prevType = (guest['removedCodeType'] ?? '').toString().trim();
                    final String nowCode = (guest['codeUsed'] ?? '').toString().trim();
                    final String nowType = (guest['code'] ?? 'Regular').toString().trim();
                    final String prevLabel = prevType.isNotEmpty && prevCode.isNotEmpty
                        ? "$prevType • $prevCode"
                        : (prevCode.isNotEmpty ? prevCode : (prevType.isNotEmpty ? prevType : "Unknown"));
                    final String nowLabel = nowCode.isNotEmpty ? "$nowType • $nowCode" : nowType;

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.redAccent.withOpacity(0.25)),
                      ),
                      child: Text(
                        "Removed on: $prevLabel  →  Now: $nowLabel",
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 6),
        if (guest['status'] == 'Pending')
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () => _acceptGuest(guest),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFF92FE9D).withOpacity(0.18),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF92FE9D).withOpacity(0.4)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: Color(0xFF92FE9D), size: 15),
                      SizedBox(width: 4),
                      Text("Accept", style: TextStyle(color: Color(0xFF92FE9D), fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () => _rejectGuest(guest),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFC466B).withOpacity(0.18),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFC466B).withOpacity(0.4)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.cancel_rounded, color: Color(0xFFFC466B), size: 15),
                      SizedBox(width: 4),
                      Text("Reject", style: TextStyle(color: Color(0xFFFC466B), fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
            ],
          )
        else if (guest['status'] == 'Confirmed')
          GestureDetector(
            onTap: () => _confirmRemove(guest),
            child: Tooltip(
              message: isScanned ? "Already at venue — cannot remove" : "Remove guest",
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isScanned ? Colors.white.withOpacity(0.04) : Colors.red.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isScanned ? Colors.white.withOpacity(0.08) : Colors.red.withOpacity(0.3),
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
    );
  }

  void _showChangeLimitDialog(Map<String, dynamic> guest) {
    final controller = TextEditingController(text: '${guest['reinviteLimit']}');
    const accent = Color(0xFFFC466B);
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Change Invite Limit',
      barrierColor: Colors.black.withValues(alpha: 0.68),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (ctx, _, __) => const SizedBox.shrink(),
      transitionBuilder: (ctx, anim, _, __) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1.0).animate(curved),
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 26,
                  right: 26,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: Material(
                  color: Colors.transparent,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              const Color(0xFF1A1A24).withValues(alpha: 0.96),
                              const Color(0xFF111118).withValues(alpha: 0.98),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: accent.withValues(alpha: 0.36), width: 1.3),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: accent.withValues(alpha: 0.16),
                                border: Border.all(color: accent.withValues(alpha: 0.45)),
                              ),
                              child: const Icon(Icons.group_add_rounded, color: accent, size: 28),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              "Change Invite Limit",
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 19),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              "Current limit: ${guest['reinviteLimit']} (${guest['reinvited']} used)",
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 13),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: controller,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20),
                              decoration: InputDecoration(
                                hintText: "New limit",
                                hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3)),
                                filled: true,
                                fillColor: Colors.white.withValues(alpha: 0.06),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: const BorderSide(color: accent, width: 1.5),
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white70,
                                      side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
                                      backgroundColor: Colors.white.withValues(alpha: 0.04),
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    child: const Text("Cancel", style: TextStyle(fontWeight: FontWeight.w700)),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: accent,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    onPressed: () async {
                                      final newLimit = int.tryParse(controller.text);
                                      if (newLimit != null && newLimit > 0) {
                                        setState(() {
                                          final idx = _guests.indexWhere((g) => g['docId'] == guest['docId']);
                                          if (idx != -1) _guests[idx]['reinviteLimit'] = newLimit;
                                        });
                                        if (guest['docId'] != null) {
                                          try {
                                            await SupabaseService.instance.client
                                                .from('requests')
                                                .update({'reinvite_limit': newLimit})
                                                .eq('id', guest['docId']);
                                          } catch (_) {}
                                        }
                                        if (ctx.mounted) Navigator.pop(ctx);
                                      }
                                    },
                                    child: const Text("Save", style: TextStyle(fontWeight: FontWeight.w800)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
