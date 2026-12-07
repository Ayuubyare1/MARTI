import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/supabase_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _activeFilter = "All"; // "All", "Requests", "Updates"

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

  void _acceptRequest(String requestId, String eventId, String applicantId, String applicantName, String eventTitle) async {
    try {
      await SupabaseService.instance.acceptRequest(
        requestId: requestId,
        eventId: eventId,
        applicantId: applicantId,
        eventTitle: eventTitle,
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
                ),

                // Filter chips
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                  child: Row(
                    children: [
                      _buildFilterChip("All"),
                      const SizedBox(width: 8),
                      _buildFilterChip("Requests"),
                      const SizedBox(width: 8),
                      _buildFilterChip("Updates"),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Main DB Content Stream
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
                            final myEventIds = myEventsDocs.map((e) => (e['id'] ?? '').toString()).toSet();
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
                                      .from('notifications')
                                      .stream(primaryKey: ['id'])
                                      .eq('recipient_id', user.id),
                                  builder: (context, notifSnap) {
                                    if (myEventsSnap.connectionState == ConnectionState.waiting &&
                                        !myEventsSnap.hasData &&
                                        notifSnap.connectionState == ConnectionState.waiting &&
                                        !notifSnap.hasData) {
                                      return const Center(
                                        child: CircularProgressIndicator(color: Color(0xFF6366F1)),
                                      );
                                    }

                                    final notifDocs = notifSnap.data ?? [];

                                    final List<Map<String, dynamic>> items = [];

                                    for (var data in myPendingRequests) {
                                      final String applicantName = (data['applicant_display_name'] ?? '').toString().trim();

                                      items.add({
                                        'isRequestItem': true,
                                        'id': (data['id'] ?? '').toString(),
                                        'eventId': (data['event_id'] ?? '').toString(),
                                        'eventTitle': data['event_title'] ?? 'Event',
                                        'applicantId': (data['applicant_id'] ?? '').toString(),
                                        'applicantName': applicantName.isNotEmpty ? applicantName : 'Guest User',
                                        'codeUsed': data['code_used'] ?? '',
                                        'timestamp': SupabaseService.parseTimestamp(data['created_at']),
                                      });
                                    }

                                    for (var data in notifDocs) {
                                      items.add({
                                        'isRequestItem': false,
                                        'id': (data['id'] ?? '').toString(),
                                        'title': data['title'] ?? 'Notification',
                                        'message': data['message'] ?? '',
                                        'type': data['type'] ?? 'system',
                                        'eventId': (data['event_id'] ?? '').toString(),
                                        'eventTitle': data['event_title'] ?? '',
                                        'read': data['read'] == true,
                                        'timestamp': SupabaseService.parseTimestamp(data['created_at']),
                                      });
                                    }

                                    List<Map<String, dynamic>> filteredItems = items;
                                    if (_activeFilter == "Requests") {
                                      filteredItems = items.where((i) => i['isRequestItem'] == true || i['type'] == 'request').toList();
                                    } else if (_activeFilter == "Updates") {
                                      filteredItems = items.where((i) => i['isRequestItem'] == false && i['type'] != 'request').toList();
                                    }

                                    filteredItems.sort((a, b) {
                                      final aTime = a['timestamp'] as DateTime?;
                                      final bTime = b['timestamp'] as DateTime?;
                                      if (aTime == null || bTime == null) return 0;
                                      return bTime.compareTo(aTime);
                                    });

                                    if (filteredItems.isEmpty) {
                                      return Center(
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
                                              const Text(
                                                "No Notifications Yet",
                                                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                "When guests request to join your events or send updates, you will see real-time alerts right here.",
                                                textAlign: TextAlign.center,
                                                style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13, height: 1.5),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }

                                    return ListView.builder(
                                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                                      physics: const BouncingScrollPhysics(),
                                      itemCount: filteredItems.length,
                                      itemBuilder: (context, index) {
                                        final item = filteredItems[index];

                                        if (item['isRequestItem'] == true) {
                                          return _buildPendingRequestCard(item);
                                        } else {
                                          return _buildNotificationCard(item);
                                        }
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

  Widget _buildFilterChip(String label) {
    final bool isSelected = _activeFilter == label;
    return GestureDetector(
      onTap: () => setState(() => _activeFilter = label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF6366F1) : Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF6366F1) : Colors.white.withOpacity(0.12),
          ),
          boxShadow: isSelected
              ? [BoxShadow(color: const Color(0xFF6366F1).withOpacity(0.35), blurRadius: 8, offset: const Offset(0, 3))]
              : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white.withOpacity(0.6),
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            fontSize: 13,
          ),
        ),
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
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFDBB2D).withOpacity(0.18),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            "⏳ Join Request",
                            style: TextStyle(color: Color(0xFFFDBB2D), fontSize: 11, fontWeight: FontWeight.bold),
                          ),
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

    IconData icon = Icons.notifications;
    Color color = const Color(0xFF6366F1);

    if (type == 'approval') {
      icon = Icons.check_circle_rounded;
      color = Colors.green;
    } else if (type == 'rejection') {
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
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Colors.red.withOpacity(0.8),
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 26),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.03),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withOpacity(0.06)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        item['title'],
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      Text(timeStr, style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item['message'],
                    style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 13, height: 1.4),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.close, color: Colors.white.withOpacity(0.2), size: 18),
              onPressed: () => _deleteNotification(item['id']),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}
