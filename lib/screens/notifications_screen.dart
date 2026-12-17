import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/notification_service.dart';
import '../services/supabase_service.dart';
import '../widgets/marti_wallet_dialogs.dart';
import '../widgets/top_banner.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _activeFilter = "All"; // "All", "Invites", "Requests", "Reminders", "Host Updates", "Activity"

  String _categoryForItem(Map<String, dynamic> item) {
    if (item['isInvitationItem'] == true) return 'Invites';
    if (item['isRequestItem'] == true || item['type'] == 'request') return 'Requests';
    final t = (item['type'] ?? '').toString();
    if (t == 'reminder_12h') return 'Reminders';
    if (t == 'host_update') return 'Host Updates';
    return 'Activity';
  }

  String _categoryBadgeLabel(String type) {
    switch (type) {
      case 'reminder_12h':
        return 'Reminder';
      case 'host_update':
        return 'Host Update';
      case 'approval':
        return 'Approved';
      case 'rejection':
        return 'Declined';
      case 'removal':
        return 'Removed';
      case 'event':
        return 'Event';
      default:
        return 'Activity';
    }
  }

  String _formatTimestamp(DateTime? dt) {
    if (dt == null) return "Just now";
    final diff = DateTime.now().difference(dt);

    if (diff.inSeconds < 60) return "Just now";
    if (diff.inMinutes < 60) return "${diff.inMinutes}m ago";
    if (diff.inHours < 24) return "${diff.inHours}h ago";
    if (diff.inDays == 1) return "Yesterday";
    if (diff.inDays < 7) return "${diff.inDays}d ago";
    return "${dt.day}/${dt.month}/${dt.year}";
  }

  void _acceptRequest(String requestId, String eventId, String applicantId, String applicantName, String eventTitle, {String tier = ''}) async {
    try {
      await SupabaseService.instance.acceptRequest(
        requestId: requestId,
        eventId: eventId,
        applicantId: applicantId,
        eventTitle: eventTitle,
        tier: tier,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("$applicantName accepted for $eventTitle"),
            backgroundColor: Colors.green.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {}
  }

  void _declineRequest(String requestId, String applicantId, String applicantName, String eventTitle, String eventId) async {
    try {
      final refunded = await SupabaseService.instance.declineRequest(
        requestId: requestId,
        applicantId: applicantId,
        eventId: eventId,
        eventTitle: eventTitle,
      );
      if (mounted) {
        final refundMsg = refunded > 0
            ? " (\$${refunded.toStringAsFixed(refunded % 1 == 0 ? 0 : 2)} refunded to MARTIWOLLET)"
            : "";
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("$applicantName's request was declined.$refundMsg"),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _acceptInvitation(Map<String, dynamic> item) async {
    final user = SupabaseService.instance.currentUser;
    if (user == null) return;

    final String invId = (item['id'] ?? '').toString();
    final String eventTitle = (item['eventTitle'] ?? 'Event').toString();
    final String codeType = (item['codeType'] ?? 'regular').toString().toUpperCase();
    final bool isFree = item['isFreeInvite'] == true;
    final double ticketPrice = (item['ticketPrice'] as num?)?.toDouble() ?? 0.0;
    final bool allowRefund = item['allowRefund'] == true;

    if (!isFree && ticketPrice > 0) {
      final double balance = await SupabaseService.instance.getMartiWalletBalance(user.id);
      if (balance < ticketPrice) {
        if (mounted) {
          TopBanner.show(
            context,
            title: "Insufficient MARTIWOLLET Balance",
            message: "Your balance is \$${balance.toStringAsFixed(2)}. This ticket requires \$${ticketPrice.toStringAsFixed(2)}.",
            icon: Icons.account_balance_wallet_outlined,
            color: Colors.redAccent,
          );
        }
        return;
      }

      if (!mounted) return;
      final String? pin = await MartiWalletDialogs.showPinDialog(
        context: context,
        eventTitle: eventTitle,
        tierName: "$codeType Ticket",
        price: ticketPrice,
        balance: balance,
        allowRefund: allowRefund,
      );
      if (pin == null || pin.isEmpty || !mounted) return;

      final bool confirmed = await MartiWalletDialogs.showPaymentConfirmationDialog(
        context: context,
        price: ticketPrice,
        eventTitle: eventTitle,
        allowRefund: allowRefund,
      );
      if (!confirmed || !mounted) return;
    }

    try {
      final res = await SupabaseService.instance.acceptEventInvitation(invId);
      if (!mounted) return;
      if (res['ok'] == true) {
        NotificationService.instance.syncEventRemindersAndSchedule();
        TopBanner.show(
          context,
          title: "Invitation Accepted!",
          message: !isFree && ticketPrice > 0
              ? "Paid \$${ticketPrice % 1 == 0 ? ticketPrice.toInt() : ticketPrice.toStringAsFixed(2)} via MARTIWOLLET. You joined '$eventTitle'."
              : "You joined '$eventTitle' for free! Check the Marti > Attending tab.",
          icon: Icons.check_circle_rounded,
          color: const Color(0xFF10B981),
        );
      } else {
        TopBanner.show(
          context,
          title: "Cannot Accept",
          message: (res['error'] ?? 'Could not accept invitation.').toString(),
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
            fallback: "Could not accept invitation. Please try again.",
          ),
          icon: Icons.error_outline_rounded,
          color: Colors.redAccent,
        );
      }
    }
  }

  Future<void> _declineInvitation(Map<String, dynamic> item) async {
    try {
      await SupabaseService.instance.declineEventInvitation(
        invitationId: (item['id'] ?? '').toString(),
        hostId: item['hostId']?.toString(),
        eventId: item['eventId']?.toString(),
        eventTitle: (item['eventTitle'] ?? 'Event').toString(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Declined invitation to '${item['eventTitle']}'."),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {}
  }

  void _deleteNotification(String notifId) async {
    try {
      await SupabaseService.instance.client
          .from('notifications')
          .delete()
          .eq('id', notifId);
    } catch (_) {}
  }

  void _clearAllNotifications(String userId) async {
    try {
      await SupabaseService.instance.client
          .from('notifications')
          .delete()
          .eq('recipient_id', userId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("All notifications cleared."),
            backgroundColor: Color(0xFF6366F1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final user = SupabaseService.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0C),
      body: Stack(
        children: [
          // Background Glows
          Positioned(
            top: -60, right: -60,
            child: Container(
              width: 250, height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF6366F1).withOpacity(0.12),
              ),
            ),
          ),
          Positioned(
            bottom: 120, left: -60,
            child: Container(
              width: 220, height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFFC466B).withOpacity(0.08),
              ),
            ),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
              child: Container(color: Colors.transparent),
            ),
          ),

          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title & Clear All
                Padding(
                  padding: const EdgeInsets.only(left: 24, top: 20, right: 24, bottom: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Notifications",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                      if (user != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () => NotificationService.instance.markAllAsRead(user.id),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00C9FF).withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFF00C9FF).withOpacity(0.35)),
                                ),
                                child: const Text(
                                  "Mark Read",
                                  style: TextStyle(color: Color(0xFF00C9FF), fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => _clearAllNotifications(user.id),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.06),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white.withOpacity(0.1)),
                                ),
                                child: const Text(
                                  "Clear All",
                                  style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),

                // Main DB Content Stream (with live Category tabs & counts)
                Expanded(
                  child: user == null
                      ? const Center(
                          child: Text("Please log in to view notifications.", style: TextStyle(color: Colors.white54)),
                        )
                      : StreamBuilder<List<Map<String, dynamic>>>(
                          stream: Supabase.instance.client
                              .from('events')
                              .stream(primaryKey: ['id'])
                              .eq('creator_id', user.id),
                          builder: (context, myEventsSnap) {
                            final myEventsDocs = myEventsSnap.data ?? [];
                            final myEventsById = {
                              for (final e in myEventsDocs) (e['id'] ?? '').toString(): e,
                            };
                            final myEventIds = myEventsById.keys.toSet();
                            final myEventTitles = myEventsDocs.map((e) => (e['title'] ?? '').toString().toLowerCase()).toSet();

                            return StreamBuilder<List<Map<String, dynamic>>>(
                              stream: Supabase.instance.client
                                  .from('requests')
                                  .stream(primaryKey: ['id'])
                                  .eq('status', 'Pending'),
                              builder: (context, pendingReqSnap) {
                                final pendingDocs = pendingReqSnap.data ?? [];

                                final myPendingRequests = pendingDocs.where((data) {
                                  final String eventId = (data['event_id'] ?? '').toString();
                                  final String eventTitle = (data['event_title'] ?? '').toString().toLowerCase();
                                  return myEventIds.contains(eventId) || (eventTitle.isNotEmpty && myEventTitles.contains(eventTitle));
                                }).toList();

                                return StreamBuilder<List<Map<String, dynamic>>>(
                                  stream: Supabase.instance.client
                                      .from('invitations')
                                      .stream(primaryKey: ['id'])
                                      .eq('recipient_id', user.id),
                                  builder: (context, invSnap) {
                                    return StreamBuilder<List<Map<String, dynamic>>>(
                                      stream: Supabase.instance.client
                                          .from('notifications')
                                          .stream(primaryKey: ['id'])
                                          .eq('recipient_id', user.id),
                                      builder: (context, notifSnap) {
                                        if (myEventsSnap.connectionState == ConnectionState.waiting &&
                                            !myEventsSnap.hasData &&
                                            notifSnap.connectionState == ConnectionState.waiting &&
                                            !notifSnap.hasData &&
                                            invSnap.connectionState == ConnectionState.waiting &&
                                            !invSnap.hasData) {
                                          return const Center(
                                            child: CircularProgressIndicator(color: Color(0xFF6366F1)),
                                          );
                                        }

                                        final pendingInvDocs = (invSnap.data ?? [])
                                            .where((inv) => (inv['status'] ?? 'Pending') == 'Pending')
                                            .toList();
                                        final pendingInvEventIds = pendingInvDocs
                                            .map((inv) => (inv['event_id'] ?? '').toString())
                                            .toSet();

                                        final notifDocs = notifSnap.data ?? [];

                                        final List<Map<String, dynamic>> items = [];

                                        for (var inv in pendingInvDocs) {
                                          items.add({
                                            'isInvitationItem': true,
                                            'isRequestItem': false,
                                            'id': (inv['id'] ?? '').toString(),
                                            'eventId': (inv['event_id'] ?? '').toString(),
                                            'eventTitle': inv['event_title'] ?? 'Event',
                                            'eventDate': inv['event_date'] ?? '',
                                            'eventTime': inv['event_time'] ?? '',
                                            'eventLocation': inv['event_location'] ?? '',
                                            'hostId': (inv['host_id'] ?? '').toString(),
                                            'hostName': (inv['host_name'] ?? 'Event Host').toString(),
                                            'codeType': (inv['code_type'] ?? 'regular').toString(),
                                            'codeUsed': (inv['code_used'] ?? '').toString(),
                                            'isFreeInvite': inv['is_free_invite'] == true,
                                            'ticketPrice': (inv['ticket_price'] as num?)?.toDouble() ?? 0.0,
                                            'allowRefund': inv['allow_refund'] == true,
                                            'personalMessage': (inv['personal_message'] ?? '').toString(),
                                            'timestamp': SupabaseService.parseTimestamp(inv['created_at']),
                                          });
                                        }

                                        for (var data in myPendingRequests) {
                                          final String applicantName = (data['applicant_display_name'] ?? '').toString().trim();
                                          final String rEventId = (data['event_id'] ?? '').toString();
                                          final evt = myEventsById[rEventId];
                                          final String codeUsed = (data['code_used'] ?? '').toString();
                                          final String codeType = SupabaseService.resolveCodeTier(
                                            codeUsed: codeUsed,
                                            tierName: data['tier_name']?.toString(),
                                            vipCode: evt?['vip_code']?.toString(),
                                            regularCode: evt?['regular_code']?.toString(),
                                            privateCode: evt?['private_code']?.toString(),
                                          );

                                          final String removedCodeUsed = (data['removed_code_used'] ?? '').toString().trim();
                                          final String removedTierRaw = (data['removed_tier_name'] ?? '').toString().trim();
                                          final String removedCodeType = (removedCodeUsed.isNotEmpty || removedTierRaw.isNotEmpty)
                                              ? SupabaseService.resolveCodeTier(
                                                  codeUsed: removedCodeUsed,
                                                  tierName: removedTierRaw,
                                                  vipCode: evt?['vip_code']?.toString(),
                                                  regularCode: evt?['regular_code']?.toString(),
                                                  privateCode: evt?['private_code']?.toString(),
                                                )
                                              : '';

                                          items.add({
                                            'isInvitationItem': false,
                                            'isRequestItem': true,
                                            'id': (data['id'] ?? '').toString(),
                                            'eventId': rEventId,
                                            'eventTitle': data['event_title'] ?? 'Event',
                                            'applicantId': (data['applicant_id'] ?? '').toString(),
                                            'applicantName': applicantName.isNotEmpty ? applicantName : 'Guest User',
                                            'codeUsed': codeUsed,
                                            'codeType': codeType,
                                            'wasRemovedBefore': data['was_removed_before'] == true,
                                            'removedCodeUsed': removedCodeUsed,
                                            'removedCodeType': removedCodeType,
                                            'timestamp': SupabaseService.parseTimestamp(data['created_at']),
                                          });
                                        }

                                        for (var data in notifDocs) {
                                          final nType = (data['type'] ?? 'system').toString();
                                          final nEvtId = (data['event_id'] ?? '').toString();
                                          // Avoid duplicate plain card while the interactive invitation card is pending
                                          if (nType == 'invitation' && pendingInvEventIds.contains(nEvtId)) {
                                            continue;
                                          }
                                          items.add({
                                            'isInvitationItem': false,
                                            'isRequestItem': false,
                                            'id': (data['id'] ?? '').toString(),
                                            'title': data['title'] ?? 'Notification',
                                            'message': data['message'] ?? '',
                                            'type': nType,
                                            'eventId': nEvtId,
                                            'eventTitle': data['event_title'] ?? '',
                                            'read': data['read'] == true,
                                            'timestamp': SupabaseService.parseTimestamp(data['created_at']),
                                          });
                                        }

                                        final Map<String, int> counts = {
                                          'All': items.length,
                                          'Invites': 0,
                                          'Requests': 0,
                                          'Reminders': 0,
                                          'Host Updates': 0,
                                          'Activity': 0,
                                        };
                                        for (final item in items) {
                                          final cat = _categoryForItem(item);
                                          counts[cat] = (counts[cat] ?? 0) + 1;
                                        }

                                        final List<Map<String, dynamic>> filteredItems = _activeFilter == "All"
                                            ? List<Map<String, dynamic>>.from(items)
                                            : items.where((i) => _categoryForItem(i) == _activeFilter).toList();

                                        filteredItems.sort((a, b) {
                                          final aTime = a['timestamp'] as DateTime?;
                                          final bTime = b['timestamp'] as DateTime?;
                                          if (aTime == null || bTime == null) return 0;
                                          return bTime.compareTo(aTime);
                                        });

                                        return Column(
                                          children: [
                                            Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
                                              child: SingleChildScrollView(
                                                scrollDirection: Axis.horizontal,
                                                child: Row(
                                                  children: [
                                                    _buildCategoryChip("All", Icons.apps_rounded, const Color(0xFF6366F1), counts['All'] ?? 0),
                                                    const SizedBox(width: 8),
                                                    _buildCategoryChip("Invites", Icons.mail_rounded, const Color(0xFF00C9FF), counts['Invites'] ?? 0),
                                                    const SizedBox(width: 8),
                                                    _buildCategoryChip("Requests", Icons.person_add_rounded, const Color(0xFFFDBB2D), counts['Requests'] ?? 0),
                                                    const SizedBox(width: 8),
                                                    _buildCategoryChip("Reminders", Icons.alarm_on_rounded, const Color(0xFFF59E0B), counts['Reminders'] ?? 0),
                                                    const SizedBox(width: 8),
                                                    _buildCategoryChip("Host Updates", Icons.campaign_rounded, const Color(0xFF00C9FF), counts['Host Updates'] ?? 0),
                                                    const SizedBox(width: 8),
                                                    _buildCategoryChip("Activity", Icons.bolt_rounded, const Color(0xFF10B981), counts['Activity'] ?? 0),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Expanded(
                                              child: filteredItems.isEmpty
                                                  ? Center(
                                                      child: Padding(
                                                        padding: const EdgeInsets.all(32.0),
                                                        child: Column(
                                                          mainAxisAlignment: MainAxisAlignment.center,
                                                          children: [
                                                            Container(
                                                              padding: const EdgeInsets.all(22),
                                                              decoration: BoxDecoration(
                                                                color: const Color(0xFF6366F1).withOpacity(0.12),
                                                                shape: BoxShape.circle,
                                                                border: Border.all(color: const Color(0xFF6366F1).withOpacity(0.3)),
                                                              ),
                                                              child: const Icon(Icons.notifications_none_rounded, size: 50, color: Color(0xFF6366F1)),
                                                            ),
                                                            const SizedBox(height: 20),
                                                            Text(
                                                              _activeFilter == "All"
                                                                  ? "No Notifications Yet"
                                                                  : "No $_activeFilter Yet",
                                                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                                                            ),
                                                            const SizedBox(height: 8),
                                                            Text(
                                                              "When guests request to join your events, hosts invite you, or updates arrive, they will appear right here.",
                                                              textAlign: TextAlign.center,
                                                              style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13, height: 1.5),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    )
                                                  : ListView.builder(
                                                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                                                      physics: const BouncingScrollPhysics(),
                                                      itemCount: filteredItems.length,
                                                      itemBuilder: (context, index) {
                                                        final item = filteredItems[index];

                                                        if (item['isInvitationItem'] == true) {
                                                          return _buildInvitationCard(item);
                                                        } else if (item['isRequestItem'] == true) {
                                                          return _buildPendingRequestCard(item);
                                                        } else {
                                                          return _buildNotificationCard(item);
                                                        }
                                                      },
                                                    ),
                                            ),
                                          ],
                                        );
                                      },
                                    );
                                  },
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(String label, IconData icon, Color accent, int count) {
    final bool isSelected = _activeFilter == label;
    return GestureDetector(
      onTap: () => setState(() => _activeFilter = label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? accent : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? accent : Colors.white.withOpacity(0.11),
          ),
          boxShadow: isSelected
              ? [BoxShadow(color: accent.withOpacity(0.32), blurRadius: 8, offset: const Offset(0, 3))]
              : [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: isSelected ? Colors.white : accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.white.withOpacity(0.72),
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.black.withOpacity(0.24) : accent.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: isSelected ? Colors.white : accent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInvitationCard(Map<String, dynamic> item) {
    final String timeStr = _formatTimestamp(item['timestamp'] as DateTime?);
    final String hostName = (item['hostName'] ?? 'Event Host').toString();
    final String eventTitle = (item['eventTitle'] ?? 'Event').toString();
    final String eventDate = (item['eventDate'] ?? '').toString();
    final String eventTime = (item['eventTime'] ?? '').toString();
    final String codeType = (item['codeType'] ?? 'regular').toString().toUpperCase();
    final bool isFree = item['isFreeInvite'] == true;
    final double ticketPrice = (item['ticketPrice'] as num?)?.toDouble() ?? 0.0;
    final String personalMsg = (item['personalMessage'] ?? '').toString().trim();

    final Color tierColor = codeType == 'VIP'
        ? const Color(0xFFFDBB2D)
        : (codeType == 'PRIVATE' ? const Color(0xFFFC466B) : const Color(0xFF00C9FF));
    final String fmtPrice = ticketPrice % 1 == 0 ? ticketPrice.toInt().toString() : ticketPrice.toStringAsFixed(2);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF00C9FF).withOpacity(0.06),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF00C9FF).withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF00C9FF).withOpacity(0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.mail_rounded, color: Color(0xFF00C9FF), size: 13),
                    SizedBox(width: 5),
                    Text(
                      "Event Invitation",
                      style: TextStyle(color: Color(0xFF00C9FF), fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(timeStr, style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),
          RichText(
            text: TextSpan(
              style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.35),
              children: [
                TextSpan(text: hostName, style: const TextStyle(fontWeight: FontWeight.bold)),
                TextSpan(text: " invited you to ", style: TextStyle(color: Colors.white.withOpacity(0.75))),
                TextSpan(text: eventTitle, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF00C9FF))),
              ],
            ),
          ),
          if (eventDate.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              eventTime.isNotEmpty ? "$eventDate • $eventTime" : eventDate,
              style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: tierColor.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  codeType,
                  style: TextStyle(color: tierColor, fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: (isFree || ticketPrice <= 0 ? const Color(0xFF10B981) : Colors.amber).withOpacity(0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  (isFree || ticketPrice <= 0) ? "Free" : "\$$fmtPrice",
                  style: TextStyle(
                    color: (isFree || ticketPrice <= 0) ? const Color(0xFF10B981) : Colors.amber,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (personalMsg.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '"$personalMsg"',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 12.5, fontStyle: FontStyle.italic),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _acceptInvitation(item),
                  icon: const Icon(Icons.check_circle_rounded, size: 18, color: Colors.white),
                  label: Text(
                    (isFree || ticketPrice <= 0) ? "Accept" : "Accept & Pay \$$fmtPrice",
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    elevation: 4,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _declineInvitation(item),
                  icon: const Icon(Icons.cancel_rounded, size: 18, color: Color(0xFFFC466B)),
                  label: const Text("Decline", style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFFC466B))),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFFC466B)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPendingRequestCard(Map<String, dynamic> item) {
    final String timeStr = _formatTimestamp(item['timestamp'] as DateTime?);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFDBB2D).withOpacity(0.06),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFFDBB2D).withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: const Color(0xFFFDBB2D).withOpacity(0.2),
                child: Text(
                  item['applicantName'][0].toUpperCase(),
                  style: const TextStyle(color: Color(0xFFFDBB2D), fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: 6,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFDBB2D).withOpacity(0.18),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                "Join Request",
                                style: TextStyle(color: Color(0xFFFDBB2D), fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                            if (item['wasRemovedBefore'] == true)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.redAccent.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.redAccent.withOpacity(0.45)),
                                ),
                                child: const Text(
                                  "Removed Earlier",
                                  style: TextStyle(color: Colors.redAccent, fontSize: 10.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                          ],
                        ),
                        Text(timeStr, style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    RichText(
                      text: TextSpan(
                        style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.3),
                        children: [
                          TextSpan(
                            text: item['applicantName'],
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          TextSpan(
                            text: " requested to join ",
                            style: TextStyle(color: Colors.white.withOpacity(0.7)),
                          ),
                          TextSpan(
                            text: item['eventTitle'],
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF6366F1)),
                          ),
                        ],
                      ),
                    ),
                    if (item['wasRemovedBefore'] == true) ...[
                      const SizedBox(height: 8),
                      Builder(
                        builder: (context) {
                          final String prevCode = (item['removedCodeUsed'] ?? '').toString().trim();
                          final String prevType = (item['removedCodeType'] ?? '').toString().trim();
                          final String nowCode = (item['codeUsed'] ?? '').toString().trim();
                          final String nowType = (item['codeType'] ?? 'Regular').toString().trim();
                          final String prevLabel = prevType.isNotEmpty && prevCode.isNotEmpty
                              ? "$prevType • $prevCode"
                              : (prevCode.isNotEmpty ? prevCode : (prevType.isNotEmpty ? prevType : "Unknown"));
                          final String nowLabel = nowCode.isNotEmpty ? "$nowType • $nowCode" : nowType;

                          return Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.redAccent.withOpacity(0.3)),
                            ),
                            child: Text(
                              "Removed on: $prevLabel  →  Now: $nowLabel",
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11.5,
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
            ],
          ),
          const SizedBox(height: 14),

          // Accept / Decline Buttons
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _acceptRequest(
                    item['id'],
                    item['eventId'],
                    item['applicantId'],
                    item['applicantName'],
                    item['eventTitle'],
                    tier: (item['codeType'] ?? '').toString().toLowerCase(),
                  ),
                  icon: const Icon(Icons.check_circle_rounded, size: 18, color: Colors.white),
                  label: const Text("Accept", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    elevation: 4,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _declineRequest(
                    item['id'],
                    item['applicantId'],
                    item['applicantName'],
                    item['eventTitle'],
                    item['eventId'],
                  ),
                  icon: const Icon(Icons.cancel_rounded, size: 18, color: Color(0xFFFC466B)),
                  label: const Text("Decline", style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFFC466B))),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFFC466B)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(Map<String, dynamic> item) {
    final String timeStr = _formatTimestamp(item['timestamp'] as DateTime?);
    final String type = item['type'] ?? 'system';
    final bool isUnread = item['read'] != true;

    IconData icon = Icons.notifications;
    Color color = const Color(0xFF6366F1);

    if (type == 'reminder_12h') {
      icon = Icons.alarm_on_rounded;
      color = const Color(0xFFF59E0B);
    } else if (type == 'host_update') {
      icon = Icons.campaign_rounded;
      color = const Color(0xFF00C9FF);
    } else if (type == 'approval') {
      icon = Icons.check_circle_rounded;
      color = Colors.green;
    } else if (type == 'rejection' || type == 'removal') {
      icon = Icons.cancel_rounded;
      color = const Color(0xFFFC466B);
    } else if (type == 'event') {
      icon = Icons.event;
      color = const Color(0xFF00C9FF);
    }

    return Dismissible(
      key: Key(item['id']),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _deleteNotification(item['id']),
      background: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.red.withOpacity(0.8),
          borderRadius: BorderRadius.circular(18),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 24),
      ),
      child: GestureDetector(
        onTap: () {
          if (isUnread) {
            NotificationService.instance.markAsRead((item['id'] ?? '').toString());
          }
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: isUnread
                ? color.withOpacity(0.09)
                : Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isUnread
                  ? color.withOpacity(0.35)
                  : Colors.white.withOpacity(0.06),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _categoryBadgeLabel(type).toUpperCase(),
                            style: TextStyle(
                              color: color,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(timeStr, style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 11.5)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (isUnread) ...[
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                        Expanded(
                          child: Text(
                            item['title'],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14.5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item['message'],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 13, height: 1.35),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.close, color: Colors.white.withOpacity(0.22), size: 17),
                onPressed: () => _deleteNotification(item['id']),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
