import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/supabase_service.dart';

class GlobalRequestsSheet extends StatefulWidget {
  const GlobalRequestsSheet({super.key});

  @override
  State<GlobalRequestsSheet> createState() => _GlobalRequestsSheetState();
}

class _GlobalRequestsSheetState extends State<GlobalRequestsSheet> {
  String _filter = "All Events";
  final List<String> _filters = ["All Events"];

  Color _codeColor(String code) {
    switch (code) {
      case "VIP": return const Color(0xFFFDBB2D);
      case "Private": return const Color(0xFFFC466B);
      default: return const Color(0xFF00C9FF);
    }
  }

  void _acceptRequest(Map<String, dynamic> req) async {
    if (req['docId'] != null) {
      try {
        await SupabaseService.instance.acceptRequest(
          requestId: req['docId'].toString(),
          eventId: req['eventId']?.toString(),
          applicantId: req['applicantId']?.toString(),
          eventTitle: (req['event'] ?? 'Event').toString(),
          tier: (req['code'] ?? '').toString().toLowerCase(),
        );
      } catch (_) {}
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${req['name']} accepted for ${req['event']}"),
          backgroundColor: Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _declineRequest(Map<String, dynamic> req) async {
    double refunded = 0.0;
    if (req['docId'] != null) {
      try {
        refunded = await SupabaseService.instance.declineRequest(
          requestId: req['docId'].toString(),
          applicantId: req['applicantId']?.toString(),
          eventId: req['eventId']?.toString(),
          eventTitle: (req['event'] ?? 'Event').toString(),
        );
      } catch (_) {}
    }
    if (mounted) {
      final refundMsg = refunded > 0
          ? " (\$${refunded.toStringAsFixed(refunded % 1 == 0 ? 0 : 2)} refunded to MARTIWOLLET)"
          : "";
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${req['name']}'s request declined.$refundMsg"),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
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
        child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: SupabaseService.instance.currentUserId != null
              ? Supabase.instance.client
                  .from('events')
                  .stream(primaryKey: ['id'])
                  .eq('creator_id', SupabaseService.instance.currentUserId!)
              : const Stream.empty(),
          builder: (context, myEventsSnap) {
            final myEventsList = myEventsSnap.data ?? [];
            final myEventsById = {
              for (final e in myEventsList) (e['id'] ?? '').toString(): e,
            };
            final myEventIds = myEventsById.keys.toSet();

            return StreamBuilder<List<Map<String, dynamic>>>(
              stream: Supabase.instance.client
                  .from('requests')
                  .stream(primaryKey: ['id'])
                  .eq('status', 'Pending'),
              builder: (context, snapshot) {
                final docs = (snapshot.data ?? [])
                    .where((r) => myEventIds.contains((r['event_id'] ?? '').toString()))
                    .toList();
                final List<Map<String, dynamic>> requestsList = docs.map((data) {
                  final evt = myEventsById[(data['event_id'] ?? '').toString()];
                  final codeUsed = (data['code_used'] ?? '').toString();
                  final String codeType = SupabaseService.resolveCodeTier(
                    codeUsed: codeUsed,
                    tierName: data['tier_name']?.toString(),
                    vipCode: evt?['vip_code']?.toString(),
                    regularCode: evt?['regular_code']?.toString(),
                    privateCode: evt?['private_code']?.toString(),
                  );

                  final String name = (data['applicant_display_name'] ?? '').toString().trim();

                  return {
                    "docId": data['id'],
                    "name": name.isNotEmpty ? name : 'Applicant',
                    "code": codeType,
                    "event": data['event_title'] ?? 'Event',
                    "status": 'Pending',
                    "eventId": data['event_id'],
                    "applicantId": data['applicant_id'],
                  };
                }).toList();

            final filtered = _filter == "All Events"
                ? requestsList
                : requestsList.where((r) => r['event'] == _filter).toList();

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
                          color: const Color(0xFF6366F1).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.notifications_active, color: Color(0xFF6366F1), size: 24),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "Pending Requests",
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                            Text(
                              "${requestsList.length} total pending",
                              style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Request List
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.done_all, color: Colors.white.withOpacity(0.2), size: 60),
                              const SizedBox(height: 16),
                              Text("No pending requests!", style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 16)),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                          physics: const BouncingScrollPhysics(),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            final req = filtered[i];
                            final cColor = _codeColor(req['code']);

                            return Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.04),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white.withOpacity(0.08)),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 22,
                                    backgroundColor: cColor.withOpacity(0.2),
                                    child: Text(
                                      req['name'][0].toUpperCase(),
                                      style: TextStyle(color: cColor, fontWeight: FontWeight.bold, fontSize: 18),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        RichText(
                                          text: TextSpan(
                                            style: const TextStyle(color: Colors.white, fontSize: 14),
                                            children: [
                                              TextSpan(
                                                text: req['name'],
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                              ),
                                              TextSpan(
                                                text: " requested for ",
                                                style: TextStyle(color: Colors.white.withOpacity(0.5)),
                                              ),
                                              TextSpan(
                                                text: req['event'],
                                                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF6366F1)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: cColor.withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(req['code'], style: TextStyle(color: cColor, fontSize: 11, fontWeight: FontWeight.bold)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Accept / Decline
                                  Row(
                                    children: [
                                      GestureDetector(
                                        onTap: () => _acceptRequest(req),
                                        child: Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: Colors.green.withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: Colors.green.withOpacity(0.3)),
                                          ),
                                          child: Icon(Icons.check, color: Colors.green.shade400, size: 20),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      GestureDetector(
                                        onTap: () => _declineRequest(req),
                                        child: Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: Colors.red.withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: Colors.red.withOpacity(0.3)),
                                          ),
                                          child: Icon(Icons.close, color: Colors.red.shade400, size: 20),
                                        ),
                                      ),
                                    ],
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
