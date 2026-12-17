import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'guests_sheet.dart';
import 'join_event_sheet.dart';
import 'my_reinvited_sheet.dart';
import 'scanner_screen.dart';
import '../widgets/notify_guests_sheet.dart';
import '../widgets/top_banner.dart';
import '../services/supabase_service.dart';

class EventDetailSheet extends StatefulWidget {
  final Map<String, dynamic> item;
  const EventDetailSheet({super.key, required this.item});

  @override
  State<EventDetailSheet> createState() => _EventDetailSheetState();
}

class _EventDetailSheetState extends State<EventDetailSheet> {
  bool _showQr = false;
  bool _showMyCodes = false;
  bool _isEventPaused = false;
  bool _isScanned = false;
  int _scanAttempts = 0;
  StreamSubscription<List<Map<String, dynamic>>>? _requestsSub;
  Map<String, dynamic>? _myRequest;
  bool _loadingMyRequest = false;

  @override
  void initState() {
    super.initState();
    // Load the real paused/active status from Firestore data
    final status = (widget.item['status'] ?? '').toString().toLowerCase();
    _isEventPaused = status == 'paused';
    if (widget.item['isMine'] != true) {
      final eventId = (widget.item['id'] ?? '').toString();
      if (eventId.isNotEmpty) {
        _loadingMyRequest = true;
        _requestsSub = Supabase.instance.client
            .from('requests')
            .stream(primaryKey: ['id'])
            .eq('event_id', eventId)
            .listen(
          (rows) {
            if (!mounted) return;
            final uid = SupabaseService.instance.currentUserId ?? '';
            final matching = rows
                .where((r) {
                  final st = (r['status'] ?? '').toString();
                  return (r['applicant_id'] ?? '').toString() == uid &&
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
            setState(() {
              _myRequest = matching.isNotEmpty ? matching.first : null;
              _loadingMyRequest = false;
            });
          },
          onError: (_) {
            if (mounted) setState(() => _loadingMyRequest = false);
          },
        );
      }
    }
  }

  @override
  void dispose() {
    _requestsSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final Color color = item['color'] as Color;
    final bool isMine = item['isMine'] == true;

    // Use the real codes directly from Firestore (passed via item map)
    final String regularCode = (item['regularCode'] ?? '').toString();
    final String vipCode = (item['vipCode'] ?? '').toString();
    final String privateCode = (item['privateCode'] ?? '').toString();

    final bool isPaid = item['isPaid'] == true;
    final String generalPrice = (item['generalPrice'] ?? item['price'] ?? '').toString();
    final String vipPrice = (item['vipPrice'] ?? generalPrice).toString();
    final String regularPrice = (item['regularPrice'] ?? generalPrice).toString();
    final String privatePrice = (item['privatePrice'] ?? generalPrice).toString();

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        decoration: BoxDecoration(
          color: const Color(0xFF16161D).withOpacity(0.95),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(40),
            topRight: Radius.circular(40),
          ),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Stack(
          children: [
            // Ambient glow
            Positioned(
              top: -50, left: 50, right: 50,
              child: Container(
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withOpacity(0.3),
                ),
              ),
            ),
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 50, sigmaY: 50),
                child: Container(color: Colors.transparent),
              ),
            ),

            // Main content
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: SizedBox(
                    height: 36,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 50,
                          height: 5,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.3),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        if (!isMine)
                          Align(
                            alignment: Alignment.centerRight,
                            child: GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.12),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white.withOpacity(0.22)),
                                ),
                                child: const Icon(Icons.close_rounded, color: Colors.white, size: 19),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Header banner
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Container(
                    height: 170,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: LinearGradient(
                        colors: [color.withOpacity(0.85), color],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(color: color.withOpacity(0.3), blurRadius: 20, offset: const Offset(0, 10)),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          right: -20, top: -20,
                          child: Icon(item['icon'] as IconData, size: 140, color: Colors.white.withOpacity(0.18)),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(22.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.3),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      item['type'] as String,
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withOpacity(0.28),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              item['isPublic'] == true ? Icons.public_rounded : Icons.lock_rounded,
                                              size: 13,
                                              color: Colors.white,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              item['isPublic'] == true ? "PUBLIC" : "PRIVATE",
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 10, letterSpacing: 0.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: _isEventPaused ? Colors.amber.shade900 : Colors.green.shade700,
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(_isEventPaused ? Icons.pause_circle_filled : Icons.check_circle, size: 14, color: Colors.white),
                                            const SizedBox(width: 4),
                                            Text(
                                              _isEventPaused ? "PAUSED" : "ACTIVE",
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 0.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                item['title'] as String,
                                style: const TextStyle(
                                  fontSize: 26, fontWeight: FontWeight.w900,
                                  color: Colors.white, letterSpacing: -0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // Scrollable details
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Builder(
                          builder: (context) {
                            final String dateStr = (item['date'] ?? '').toString().trim();
                            final String timeStr = (item['time'] ?? '').toString().trim();
                            final String dateTimeVal = timeStr.isNotEmpty
                                ? (dateStr.isNotEmpty ? "$dateStr • $timeStr" : timeStr)
                                : dateStr;
                            final String locationStr = (item['location'] ?? '').toString().trim();
                            final bool allowRefund = item['allowRefund'] == true;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (dateTimeVal.isNotEmpty) ...[
                                  _detailRow(Icons.calendar_today, "Date & Time", dateTimeVal, color),
                                  const SizedBox(height: 18),
                                ],
                                if (locationStr.isNotEmpty) ...[
                                  _detailRow(Icons.location_on, "Location", locationStr, color),
                                  const SizedBox(height: 18),
                                ],
                                if (!isMine) ...[
                                  _detailRow(Icons.person, "Hosted By", item['hostName'] ?? 'Event Host', color),
                                  const SizedBox(height: 18),
                                ],
                                if (isPaid) ...[
                                  _detailRow(
                                    Icons.currency_exchange_rounded,
                                    "Refund",
                                    allowRefund ? "Refund Allowed" : "No Self-Refund",
                                    allowRefund ? const Color(0xFF10B981) : Colors.amber,
                                  ),
                                  const SizedBox(height: 18),
                                ],
                              ],
                            );
                          },
                        ),

                        if (isMine) ...[
                          // Start / Pause Event Action Button
                          GestureDetector(
                            onTap: () async {
                              final newPaused = !_isEventPaused;
                              setState(() => _isEventPaused = newPaused);

                              // Write to Supabase so it persists
                              final String docId = (item['id'] ?? '').toString();
                              if (docId.isNotEmpty) {
                                try {
                                  await SupabaseService.instance.client
                                      .from('events')
                                      .update({'status': newPaused ? 'Paused' : 'Active'})
                                      .eq('id', docId);
                                } catch (_) {}
                              }

                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Row(
                                      children: [
                                        Icon(newPaused ? Icons.pause_circle_filled : Icons.play_circle_fill, color: Colors.white),
                                        const SizedBox(width: 10),
                                        Text(
                                          newPaused ? "Event is now PAUSED" : "Event is now STARTED & ACTIVE",
                                          style: const TextStyle(fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                    backgroundColor: newPaused ? Colors.amber.shade900 : Colors.green.shade700,
                                    behavior: SnackBarBehavior.floating,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  ),
                                );
                              }
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: _isEventPaused ? Colors.green.withOpacity(0.18) : Colors.amber.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: _isEventPaused ? Colors.green.withOpacity(0.5) : Colors.amber.withOpacity(0.5),
                                  width: 1.5,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    _isEventPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                                    color: _isEventPaused ? const Color(0xFF92FE9D) : Colors.amberAccent,
                                    size: 24,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _isEventPaused ? "Start Event" : "Pause Event",
                                    style: TextStyle(
                                      color: _isEventPaused ? const Color(0xFF92FE9D) : Colors.amberAccent,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Notify All Guests Action Button (Event Creator)
                          GestureDetector(
                            onTap: () {
                              NotifyGuestsSheet.show(
                                context,
                                eventId: (item['id'] ?? '').toString(),
                                eventTitle: (item['title'] ?? 'Event').toString(),
                              );
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: const Color(0xFF00C9FF).withOpacity(0.14),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: const Color(0xFF00C9FF).withOpacity(0.45),
                                  width: 1.4,
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.campaign_rounded, color: Color(0xFF00C9FF), size: 22),
                                  SizedBox(width: 8),
                                  Text(
                                    "Notify Guests",
                                    style: TextStyle(
                                      color: Color(0xFF00C9FF),
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15.5,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Income of this Event & Withdrawal to MARTIWOLLET
                          _buildIncomeSection(context, item, color),

                          const SizedBox(height: 20),

                          // Guests row — tappable & stream-connected
                          StreamBuilder<List<Map<String, dynamic>>>(
                            stream: Supabase.instance.client
                                .from('requests')
                                .stream(primaryKey: ['id']),
                            builder: (context, reqSnap) {
                              final String eventId = (item['id'] ?? '').toString().trim();
                              final String eventTitle = (item['title'] ?? '').toString().trim().toLowerCase();
                              final String regularCode = (item['regularCode'] ?? '').toString().trim();
                              final String vipCode = (item['vipCode'] ?? '').toString().trim();
                              final String privateCode = (item['privateCode'] ?? '').toString().trim();

                              int pendingCount = 0;
                              int confirmedCount = 0;

                              if (reqSnap.hasData) {
                                for (var data in reqSnap.data!) {
                                  final String rEventId = (data['event_id'] ?? '').toString().trim();
                                  final String rEventTitle = (data['event_title'] ?? '').toString().trim().toLowerCase();
                                  final String rCodeUsed = (data['code_used'] ?? '').toString().trim();
                                  final String status = (data['status'] ?? 'Pending').toString();

                                  final bool matchById = eventId.isNotEmpty && rEventId == eventId;
                                  final bool matchByTitle = eventTitle.isNotEmpty && rEventTitle == eventTitle;
                                  final bool matchByCode = (regularCode.isNotEmpty && rCodeUsed == regularCode) ||
                                      (vipCode.isNotEmpty && rCodeUsed == vipCode) ||
                                      (privateCode.isNotEmpty && rCodeUsed == privateCode);

                                  if (matchById || matchByTitle || matchByCode) {
                                    if (status == 'Accepted') {
                                      confirmedCount++;
                                    } else if (status == 'Pending') {
                                      pendingCount++;
                                    }
                                    // Rejected are intentionally excluded
                                  }
                                }
                              }

                              final int totalCount = confirmedCount + pendingCount;

                              // Build descriptive subtitle
                              final bool hasGuestLimit = item['hasGuestLimit'] == true;
                              final String limitType = (item['guestLimitType'] ?? 'overall').toString();
                              final int maxGuests = (item['maxGuests'] as num?)?.toInt() ?? 0;
                              String limitTag = "";
                              if (hasGuestLimit) {
                                if (limitType == 'overall' && maxGuests > 0) {
                                  limitTag = " • Cap: $confirmedCount/$maxGuests";
                                } else if (limitType == 'per_code') {
                                  limitTag = " • Tier Capped";
                                }
                              }

                              String guestSubtitle;
                              if (totalCount == 0) {
                                guestSubtitle = reqSnap.connectionState == ConnectionState.waiting
                                    ? "Loading..."
                                    : "No requests yet$limitTag";
                              } else if (pendingCount > 0 && confirmedCount > 0) {
                                guestSubtitle = "$totalCount Total • $confirmedCount Accepted • $pendingCount Pending$limitTag";
                              } else if (pendingCount > 0) {
                                guestSubtitle = "$pendingCount Pending$limitTag";
                              } else {
                                guestSubtitle = "$confirmedCount Confirmed Guest${confirmedCount == 1 ? '' : 's'}$limitTag";
                              }

                              return GestureDetector(
                                onTap: () {
                                  showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    useSafeArea: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (_) => GuestsSheet(event: item),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: pendingCount > 0
                                        ? const Color(0xFFFDBB2D).withOpacity(0.1)
                                        : color.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: pendingCount > 0
                                          ? const Color(0xFFFDBB2D).withOpacity(0.5)
                                          : color.withOpacity(0.25),
                                      width: pendingCount > 0 ? 1.5 : 1.0,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: pendingCount > 0
                                                  ? const Color(0xFFFDBB2D).withOpacity(0.18)
                                                  : color.withOpacity(0.15),
                                              borderRadius: BorderRadius.circular(14),
                                            ),
                                            child: Icon(Icons.people, color: pendingCount > 0 ? const Color(0xFFFDBB2D) : color, size: 22),
                                          ),
                                          if (pendingCount > 0)
                                            Positioned(
                                              top: -4, right: -4,
                                              child: Container(
                                                padding: const EdgeInsets.all(4),
                                                decoration: const BoxDecoration(
                                                  color: Color(0xFFFC466B),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Text(
                                                  '$pendingCount',
                                                  style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(
                                                  "Guests & Applicants",
                                                  style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 12),
                                                ),
                                                if (totalCount > 0) ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: color.withOpacity(0.2),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Text(
                                                      '$totalCount',
                                                      style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              guestSubtitle,
                                              style: TextStyle(
                                                color: pendingCount > 0 ? const Color(0xFFFDBB2D) : Colors.white,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        pendingCount > 0 ? Icons.notifications_active_rounded : Icons.chevron_right,
                                        color: pendingCount > 0 ? const Color(0xFFFDBB2D) : color,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 20),

                          // Toggles Row: Show QR Code, Show My Codes, Check Code
                          Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _showQr = !_showQr;
                                    if (_showQr) _showMyCodes = false;
                                  }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    decoration: BoxDecoration(
                                      color: _showQr ? color.withOpacity(0.3) : color.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: color.withOpacity(0.4)),
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(_showQr ? Icons.visibility_off : Icons.qr_code_2, color: color, size: 18),
                                        const SizedBox(height: 4),
                                        Text(
                                          _showQr ? "Hide QR" : "Show QR",
                                          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _showMyCodes = !_showMyCodes;
                                    if (_showMyCodes) _showQr = false;
                                  }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    decoration: BoxDecoration(
                                      color: _showMyCodes ? const Color(0xFF00C9FF).withOpacity(0.3) : const Color(0xFF00C9FF).withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: const Color(0xFF00C9FF).withOpacity(0.4)),
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(_showMyCodes ? Icons.visibility_off : Icons.vpn_key_rounded, color: const Color(0xFF00C9FF), size: 18),
                                        const SizedBox(height: 4),
                                        Text(
                                          _showMyCodes ? "Hide Codes" : "Show Codes",
                                          style: const TextStyle(color: Color(0xFF00C9FF), fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => _showQuickCheckSheet(context, item),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF6366F1).withOpacity(0.18),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: const Color(0xFF6366F1).withOpacity(0.4)),
                                    ),
                                    child: const Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.flash_on_rounded, color: Color(0xFF6366F1), size: 18),
                                        SizedBox(height: 4),
                                        Text(
                                          "Quick Check",
                                          style: TextStyle(color: Color(0xFF6366F1), fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // QR Code (shown/hidden with animation)
                          AnimatedCrossFade(
                            duration: const Duration(milliseconds: 350),
                            crossFadeState: _showQr ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                            firstChild: Padding(
                              padding: const EdgeInsets.only(top: 20.0),
                              child: Center(
                                child: Column(
                                  children: [
                                    // Real QR Code with download capability
                                    _CreatorQrCard(item: item, color: color),
                                  ],
                                ),
                              ),
                            ),
                            secondChild: const SizedBox.shrink(),
                          ),

                          // Show My Codes Section
                          AnimatedCrossFade(
                            duration: const Duration(milliseconds: 350),
                            crossFadeState: _showMyCodes ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                            firstChild: Padding(
                              padding: const EdgeInsets.only(top: 16.0),
                              child: Builder(
                                builder: (context) {
                                  final bool isRegEnabled = item['regularEnabled'] ?? true;
                                  final bool isVipEnabled = item['vipEnabled'] ?? true;
                                  final bool isPrvEnabled = item['privateEnabled'] ?? true;
                                  final String regAccessMode = (item['regularAccessMode'] ?? 'who_get').toString();
                                  final String vipAccessMode = (item['vipAccessMode'] ?? 'who_get').toString();
                                  final String prvAccessMode = (item['privateAccessMode'] ?? 'who_get').toString();
                                  final bool isEventPublic = item['isPublic'] == true;
                                  final bool regPub = isEventPublic && (item['regularPublic'] ?? false);
                                  final bool vipPub = isEventPublic && (item['vipPublic'] ?? false);
                                  final bool prvPub = isEventPublic && (item['privatePublic'] ?? false);
                                  final bool regApp = item['regularRequiresApproval'] ?? (item['requiresApproval'] ?? false);
                                  final bool vipApp = item['vipRequiresApproval'] ?? (item['requiresApproval'] ?? false);
                                  final bool prvApp = item['privateRequiresApproval'] ?? (item['requiresApproval'] ?? false);

                                  return Column(
                                    children: [
                                      _buildCodeCard("Regular Code", regularCode, const Color(0xFF00C9FF), price: isPaid ? regularPrice : null, isEnabled: isRegEnabled, isInvitedOnly: regAccessMode == 'who_invited', visibilityBadge: regPub ? "PUBLIC" : "PRIVATE", approvalBadge: regApp ? "APPROVAL ON" : null),
                                      const SizedBox(height: 10),
                                      _buildCodeCard("VIP Code", vipCode, const Color(0xFFFDBB2D), price: isPaid ? vipPrice : null, isEnabled: isVipEnabled, isInvitedOnly: vipAccessMode == 'who_invited', visibilityBadge: vipPub ? "PUBLIC" : "PRIVATE", approvalBadge: vipApp ? "APPROVAL ON" : null),
                                      const SizedBox(height: 10),
                                      _buildCodeCard("Private Code", privateCode, const Color(0xFFFC466B), price: isPaid ? privatePrice : null, isEnabled: isPrvEnabled, isInvitedOnly: prvAccessMode == 'who_invited', visibilityBadge: prvPub ? "PUBLIC" : "PRIVATE", approvalBadge: prvApp ? "APPROVAL ON" : null),
                                    ],
                                  );
                                },
                              ),
                            ),
                            secondChild: const SizedBox.shrink(),
                          ),
                        ] else ...[
                          // Attendee Section: Real-time status & Personal Code Display
                          Builder(
                            builder: (context) {
                              final myReqData = _myRequest;

                              if (myReqData == null) {
                                final bool isEventPublic = item['isPublic'] == true;
                                final bool isRegEnabled = item['regularEnabled'] ?? true;
                                final bool isVipEnabled = item['vipEnabled'] ?? true;
                                final bool isPrvEnabled = item['privateEnabled'] ?? true;
                                final bool regOpen = (item['regularAccessMode'] ?? 'who_get') != 'who_invited';
                                final bool vipOpen = (item['vipAccessMode'] ?? 'who_get') != 'who_invited';
                                final bool prvOpen = (item['privateAccessMode'] ?? 'who_get') != 'who_invited';
                                final bool showReg = isEventPublic && (item['regularPublic'] ?? false) && isRegEnabled && regOpen && regularCode.isNotEmpty;
                                final bool showVip = isEventPublic && (item['vipPublic'] ?? false) && isVipEnabled && vipOpen && vipCode.isNotEmpty;
                                final bool showPrv = isEventPublic && (item['privatePublic'] ?? false) && isPrvEnabled && prvOpen && privateCode.isNotEmpty;

                                if (!showReg && !showVip && !showPrv) {
                                  return const SizedBox.shrink();
                                }

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (showReg) ...[
                                      _buildCodeCard("Regular Code", regularCode, const Color(0xFF00C9FF), price: isPaid ? regularPrice : null),
                                      const SizedBox(height: 10),
                                    ],
                                    if (showVip) ...[
                                      _buildCodeCard("VIP Code", vipCode, const Color(0xFFFDBB2D), price: isPaid ? vipPrice : null),
                                      const SizedBox(height: 10),
                                    ],
                                    if (showPrv) ...[
                                      _buildCodeCard("Private Code", privateCode, const Color(0xFFFC466B), price: isPaid ? privatePrice : null),
                                      const SizedBox(height: 10),
                                    ],
                                  ],
                                );
                              }

                              final bool isScannedIn = myReqData['is_scanned'] == true;
                              final bool reinviteStopped = myReqData['reinvite_stopped'] == true;
                              final String codeUsed = (myReqData['code_used'] ?? '').toString().toUpperCase();
                              final String rawSubCode = (myReqData['personal_referral_code'] ?? '').toString().toUpperCase();
                              final bool joinedViaReferral = codeUsed.startsWith('REF-');
                              final bool allowReferral = item['allowReferral'] == true;
                              final String upperVipCode = vipCode.toUpperCase();
                              final String upperRegularCode = regularCode.toUpperCase();
                              final String upperPrivateCode = privateCode.toUpperCase();
                              final bool isDirectPrivate = allowReferral &&
                                  !joinedViaReferral &&
                                  ((upperPrivateCode.isNotEmpty && codeUsed == upperPrivateCode) ||
                                      (codeUsed.isEmpty && rawSubCode.startsWith('REF-')));
                              final String personalSubCode =
                                  (isDirectPrivate && rawSubCode.startsWith('REF-')) ? rawSubCode : '';
                              final bool canUseReferral = (myReqData['status'] ?? '').toString() == 'Accepted' &&
                                  isDirectPrivate &&
                                  personalSubCode.isNotEmpty &&
                                  !reinviteStopped;
                              final String displayCode = codeUsed.isNotEmpty
                                  ? codeUsed
                                  : (upperPrivateCode.isNotEmpty ? upperPrivateCode : 'PENDING');

                              // Determine Code Type
                              String codeTypeLabel = "Registered Guest";
                              Color codeTypeColor = const Color(0xFF6366F1);

                              if (displayCode == upperVipCode && upperVipCode.isNotEmpty) {
                                codeTypeLabel = "VIP Access";
                                codeTypeColor = const Color(0xFFFDBB2D);
                              } else if (displayCode == upperRegularCode && upperRegularCode.isNotEmpty) {
                                codeTypeLabel = "Regular Access";
                                codeTypeColor = const Color(0xFF00C9FF);
                              } else if ((displayCode == upperPrivateCode && upperPrivateCode.isNotEmpty) ||
                                  displayCode.startsWith('REF-') ||
                                  isDirectPrivate) {
                                codeTypeLabel = "Private Access";
                                codeTypeColor = const Color(0xFFFC466B);
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (isScannedIn) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: Colors.green.withOpacity(0.14),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: Colors.green.withOpacity(0.4)),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 18),
                                          SizedBox(width: 8),
                                          Text(
                                            "Checked In ✓",
                                            style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 13),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],

                                  // Guest Code & Access Type Card
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.04),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: codeTypeColor.withOpacity(0.3), width: 1.2),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: codeTypeColor.withOpacity(0.18),
                                                borderRadius: BorderRadius.circular(10),
                                                border: Border.all(color: codeTypeColor.withOpacity(0.4)),
                                              ),
                                              child: Text(
                                                codeTypeLabel.toUpperCase(),
                                                style: TextStyle(color: codeTypeColor, fontWeight: FontWeight.bold, fontSize: 11),
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.copy_rounded, color: Colors.white70, size: 18),
                                              onPressed: () {
                                                Clipboard.setData(ClipboardData(text: displayCode));
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(
                                                    content: Text("Code copied: $displayCode"),
                                                    backgroundColor: codeTypeColor,
                                                    behavior: SnackBarBehavior.floating,
                                                  ),
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        SelectableText(
                                          displayCode,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 20,
                                            letterSpacing: 2.5,
                                            fontFamily: 'monospace',
                                          ),
                                        ),
                                        if (personalSubCode.isNotEmpty && !joinedViaReferral && personalSubCode != codeUsed) ...[
                                          const SizedBox(height: 10),
                                          if (reinviteStopped)
                                            Container(
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(
                                                color: Colors.red.withOpacity(0.08),
                                                borderRadius: BorderRadius.circular(12),
                                                border: Border.all(color: Colors.red.withOpacity(0.3)),
                                              ),
                                              child: Row(
                                                children: [
                                                  const Icon(Icons.block_rounded, color: Colors.redAccent, size: 16),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      "Re-invite sub-code stopped by host — hidden",
                                                      style: TextStyle(color: Colors.red.shade300, fontWeight: FontWeight.w700, fontSize: 12),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            )
                                          else
                                            Container(
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withOpacity(0.04),
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                              child: Row(
                                                children: [
                                                  const Icon(Icons.share_rounded, color: Color(0xFFFC466B), size: 16),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      "Personal Sub-Code for Friends: $personalSubCode",
                                                      style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ],
                                    ),
                                  ),

                                  if (canUseReferral) ...[
                                    const SizedBox(height: 16),
                                    GestureDetector(
                                      onTap: () {
                                        showModalBottomSheet(
                                          context: context,
                                          isScrollControlled: true,
                                          useSafeArea: true,
                                          backgroundColor: Colors.transparent,
                                          builder: (_) => MyReinvitedSheet(event: item),
                                        );
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(vertical: 16),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.06),
                                          borderRadius: BorderRadius.circular(18),
                                          border: Border.all(
                                            color: Colors.white.withOpacity(0.12),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.group_add_rounded,
                                              color: Colors.white.withOpacity(0.8),
                                              size: 18,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              "My Re-invited",
                                              style: TextStyle(
                                                color: Colors.white.withOpacity(0.9),
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 20),

                                  // Leave Event Button for Joined Attendees
                                  GestureDetector(
                                    onTap: () async {
                                      final bool allowRefund = item['allowRefund'] == true;
                                      final bool? confirm = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          backgroundColor: const Color(0xFF1E1E2E),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                                          title: const Row(
                                            children: [
                                              Icon(Icons.exit_to_app_rounded, color: Colors.redAccent, size: 28),
                                              SizedBox(width: 10),
                                              Text("Leave Event?", style: TextStyle(color: Colors.white)),
                                            ],
                                          ),
                                          content: Text(
                                            allowRefund
                                                ? "Are you sure you want to leave this event? If you paid for a ticket, the full amount will be refunded to your MARTIWOLLET. You will need an invitation code to join again."
                                                : "Are you sure you want to leave this event? This event does NOT allow self-refunds, so any paid ticket will NOT be refunded. You will need an invitation code to join again.",
                                            style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 15, height: 1.5),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(ctx, false),
                                              child: const Text("Cancel", style: TextStyle(color: Colors.white70)),
                                            ),
                                            ElevatedButton(
                                              onPressed: () => Navigator.pop(ctx, true),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: Colors.redAccent,
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                              ),
                                              child: const Text("Leave", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                            ),
                                          ],
                                        ),
                                      );

                                      if (confirm == true) {
                                        final user = SupabaseService.instance.currentUser;
                                        if (user != null) {
                                          final String docId = (item['id'] ?? '').toString();
                                          final double refunded = await SupabaseService.instance.leaveEvent(
                                            eventId: docId,
                                            userId: user.id,
                                          );

                                          if (mounted) {
                                            Navigator.pop(context);
                                            final String refundMsg = refunded > 0
                                                ? " \$${refunded.toStringAsFixed(refunded % 1 == 0 ? 0 : 2)} refunded to your MARTIWOLLET."
                                                : "";
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text("You have successfully left the event.$refundMsg"),
                                                backgroundColor: Colors.green,
                                              ),
                                            );
                                          }
                                        }
                                      }
                                    },
                                    child: Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      decoration: BoxDecoration(
                                        color: Colors.redAccent.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: Colors.redAccent.withOpacity(0.4)),
                                      ),
                                      child: const Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.exit_to_app_rounded, color: Colors.redAccent, size: 20),
                                          SizedBox(width: 8),
                                          Text(
                                            "Leave Event",
                                            style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 14),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],

                        if ((item['description'] ?? '').toString().trim().isNotEmpty) ...[
                          const SizedBox(height: 24),
                          const Text(
                            "About Event",
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            (item['description'] ?? '').toString().trim(),
                            style: TextStyle(fontSize: 14, color: Colors.white.withOpacity(0.7), height: 1.5),
                          ),
                        ],
                        const SizedBox(height: 110),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // Bottom action button: Close Details for owner, Join Event for others
            if (isMine)
              Positioned(
                bottom: 30, left: 24, right: 24,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 58),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    elevation: 10,
                    shadowColor: color.withOpacity(0.4),
                  ),
                  child: const Text("Close Details", style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ),
              )
            else if (!_loadingMyRequest)
              Positioned(
                bottom: 30, left: 24, right: 24,
                child: _buildGuestBottomAction(
                  context,
                  item: item,
                  regularCode: regularCode,
                  vipCode: vipCode,
                  privateCode: privateCode,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuestBottomAction(
    BuildContext context, {
    required Map<String, dynamic> item,
    required String regularCode,
    required String vipCode,
    required String privateCode,
  }) {
    final myReq = _myRequest;
    if (myReq != null) {
      final String st = (myReq['status'] ?? '').toString();
      final bool isPending = st == 'Pending';
      final Color badgeColor = isPending ? Colors.amber : const Color(0xFF10B981);
      return Container(
        width: double.infinity,
        height: 54,
        decoration: BoxDecoration(
          color: const Color(0xFF16161D).withOpacity(0.95),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: badgeColor.withOpacity(0.45), width: 1.4),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isPending ? Icons.hourglass_top_rounded : Icons.check_circle_rounded,
              color: badgeColor,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              isPending ? "Request Pending" : "Already Joined ✓",
              style: TextStyle(
                color: badgeColor,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    }

    final bool isEventPublic = item['isPublic'] == true;
    final bool isRegEnabled = item['regularEnabled'] ?? true;
    final bool isVipEnabled = item['vipEnabled'] ?? true;
    final bool isPrvEnabled = item['privateEnabled'] ?? true;
    final bool regOpen = (item['regularAccessMode'] ?? 'who_get') != 'who_invited';
    final bool vipOpen = (item['vipAccessMode'] ?? 'who_get') != 'who_invited';
    final bool prvOpen = (item['privateAccessMode'] ?? 'who_get') != 'who_invited';
    final bool showReg = isEventPublic && (item['regularPublic'] ?? false) && isRegEnabled && regOpen && regularCode.isNotEmpty;
    final bool showVip = isEventPublic && (item['vipPublic'] ?? false) && isVipEnabled && vipOpen && vipCode.isNotEmpty;
    final bool showPrv = isEventPublic && (item['privatePublic'] ?? false) && isPrvEnabled && prvOpen && privateCode.isNotEmpty;

    final bool isPaid = item['isPaid'] == true;
    final String generalPrice = (item['generalPrice'] ?? item['price'] ?? '').toString();
    final String regPrice = (item['regularPrice'] ?? generalPrice).toString();
    final String vipPrice = (item['vipPrice'] ?? generalPrice).toString();
    final String prvPrice = (item['privatePrice'] ?? generalPrice).toString();

    final List<Map<String, dynamic>> publicCodes = [
      if (showReg)
        {
          'label': 'Regular',
          'code': regularCode,
          'price': isPaid ? regPrice : '',
          'color': const Color(0xFF00C9FF),
        },
      if (showVip)
        {
          'label': 'VIP',
          'code': vipCode,
          'price': isPaid ? vipPrice : '',
          'color': const Color(0xFFFDBB2D),
        },
      if (showPrv)
        {
          'label': 'Private',
          'code': privateCode,
          'price': isPaid ? prvPrice : '',
          'color': const Color(0xFFFC466B),
        },
    ];

    // Pre-fill only when there is a single obvious public code; when 2+ are public,
    // let the guest tap the exact tier code they want inside JoinEventSheet.
    final String? suggestedCode =
        publicCodes.length == 1 ? publicCodes.first['code'] as String : null;

    return ElevatedButton.icon(
      onPressed: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (_) => JoinEventSheet(
            initialCode: suggestedCode,
            publicCodes: publicCodes,
          ),
        );
      },
      icon: const Icon(Icons.login_rounded, size: 22),
      label: const Text("Join Event", style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF00C9FF),
        foregroundColor: Colors.white,
        minimumSize: const Size(double.infinity, 58),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        elevation: 10,
        shadowColor: const Color(0xFF00C9FF).withOpacity(0.4),
      ),
    );
  }

  void _showQuickCheckSheet(BuildContext context, Map<String, dynamic> event) {
    final TextEditingController codeCtrl = TextEditingController();
    Map<String, dynamic>? foundResult;
    String? resultDocId;
    bool isSearching = false;
    bool searched = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<void> performCheck() async {
              final String input = codeCtrl.text.trim().toUpperCase();
              if (input.isEmpty) return;

              setSheetState(() {
                isSearching = true;
                searched = false;
                foundResult = null;
                resultDocId = null;
              });

              try {
                final rows = await SupabaseService.instance.client
                    .from('requests')
                    .select()
                    .eq('event_id', (event['id'] ?? '').toString());

                for (var data in rows) {
                  final String codeUsed = (data['code_used'] ?? '').toString().trim().toUpperCase();
                  final String referralCode = (data['personal_referral_code'] ?? '').toString().trim().toUpperCase();

                  if (codeUsed == input || referralCode == input) {
                    foundResult = data;
                    resultDocId = data['id']?.toString();
                    break;
                  }
                }
              } catch (_) {
              } finally {
                setSheetState(() {
                  isSearching = false;
                  searched = true;
                });
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF16161D),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                  border: Border.all(color: Colors.white.withOpacity(0.12)),
                ),
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44, height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.flash_on_rounded, color: Color(0xFF6366F1), size: 24),
                            SizedBox(width: 8),
                            Text(
                              "Quick Code Check",
                              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF00C9FF)),
                          onPressed: () {
                            Navigator.pop(ctx);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ScannerScreen(scanAttempts: _scanAttempts, event: event),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    Container(
                      height: 52,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white.withOpacity(0.15)),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(width: 14),
                          const Icon(Icons.vpn_key_rounded, color: Color(0xFF6366F1), size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: codeCtrl,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              decoration: InputDecoration(
                                hintText: "Enter guest code or sub-code...",
                                hintStyle: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 13),
                                border: InputBorder.none,
                              ),
                              onSubmitted: (_) => performCheck(),
                            ),
                          ),
                          GestureDetector(
                            onTap: performCheck,
                            child: Container(
                              margin: const EdgeInsets.all(6),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6366F1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: isSearching
                                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                  : const Text("Check", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    if (searched && foundResult != null) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white.withOpacity(0.12)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  foundResult!['applicant_display_name'] ?? 'Guest User',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: (foundResult!['status'] == 'Accepted' ? Colors.green : Colors.amber).withOpacity(0.18),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    foundResult!['status'] ?? 'Pending',
                                    style: TextStyle(
                                      color: foundResult!['status'] == 'Accepted' ? Colors.green : Colors.amber,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (foundResult!['code_used'] != null)
                              Text("Code Used: ${foundResult!['code_used']}", style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12)),
                            if (foundResult!['reinvited'] != null)
                              Text("Re-invite Usage: ${foundResult!['reinvited']} / ${foundResult!['reinvite_limit'] ?? 2}", style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12)),

                            const SizedBox(height: 14),

                            if (foundResult!['is_scanned'] == true)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: Colors.green.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: Colors.green.withOpacity(0.4)),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.check_circle, color: Colors.green, size: 18),
                                    SizedBox(width: 8),
                                    Text("Already Checked-In ✓", style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 13)),
                                  ],
                                ),
                              )
                            else
                              GestureDetector(
                                onTap: () async {
                                  if (resultDocId != null) {
                                    await SupabaseService.instance.client
                                        .from('requests')
                                        .update({
                                      'is_scanned': true,
                                      'scanned_at': DateTime.now().toUtc().toIso8601String(),
                                    }).eq('id', resultDocId!);
                                    setSheetState(() {
                                      foundResult!['is_scanned'] = true;
                                    });
                                    if (mounted) {
                                      TopBanner.show(
                                        context,
                                        title: "Guest Admitted!",
                                        message: "${foundResult!['applicant_display_name']} is now checked in.",
                                        icon: Icons.check_circle_rounded,
                                        color: Colors.green.shade700,
                                      );
                                    }
                                  }
                                },
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF6366F1),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Center(
                                    child: Text(
                                      "Admit Guest (Mark Checked-In)",
                                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ] else if (searched) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.red.withOpacity(0.2)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                "No registered guest or sub-code found matching this code.",
                                style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ─── Income & Withdrawal Section ─────────────────────────────────
  Widget _buildIncomeSection(BuildContext context, Map<String, dynamic> item, Color color) {
    final bool isPaid = item['isPaid'] == true;
    if (!isPaid) return const SizedBox.shrink();

    final double totalRevenue = (item['totalRevenue'] as num?)?.toDouble() ?? 0.0;
    final double withdrawnAmount = (item['withdrawnAmount'] as num?)?.toDouble() ?? 0.0;
    final double available = (totalRevenue - withdrawnAmount).clamp(0.0, double.infinity);
    final String fmtTotal = totalRevenue % 1 == 0 ? totalRevenue.toInt().toString() : totalRevenue.toStringAsFixed(2);
    final String fmtWithdrawn = withdrawnAmount % 1 == 0 ? withdrawnAmount.toInt().toString() : withdrawnAmount.toStringAsFixed(2);

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [const Color(0xFF10B981).withOpacity(0.12), color.withOpacity(0.08)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF10B981).withOpacity(0.35), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withOpacity(0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.monetization_on_rounded, color: Color(0xFF10B981), size: 20),
              ),
              const SizedBox(width: 10),
              const Text(
                "Income of this Event",
                style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w900, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _buildIncomeStatCard("Total Earned", "\$$fmtTotal", const Color(0xFF10B981))),
              const SizedBox(width: 10),
              Expanded(child: _buildIncomeStatCard("Withdrawn", "\$$fmtWithdrawn", Colors.amber)),
            ],
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: available <= 0
                ? null
                : () => _handleWithdraw(context, item, available, color),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                gradient: available > 0
                    ? const LinearGradient(colors: [Color(0xFF10B981), Color(0xFF059669)])
                    : null,
                color: available <= 0 ? Colors.white.withOpacity(0.06) : null,
                borderRadius: BorderRadius.circular(16),
                boxShadow: available > 0
                    ? [BoxShadow(color: const Color(0xFF10B981).withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 4))]
                    : [],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.account_balance_wallet_rounded,
                    color: available > 0 ? Colors.white : Colors.white30,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    available > 0 ? "Withdraw to MARTIWOLLET" : "Nothing to Withdraw",
                    style: TextStyle(
                      color: available > 0 ? Colors.white : Colors.white30,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIncomeStatCard(String label, String value, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Text(value, style: TextStyle(color: accent, fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 3),
          Text(label, style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 10)),
        ],
      ),
    );
  }

  Future<void> _handleWithdraw(
    BuildContext context,
    Map<String, dynamic> item,
    double available,
    Color color,
  ) async {
    final String eventId = (item['id'] ?? '').toString();
    final String creatorId = (item['creatorId'] ?? '').toString();
    final double commission = available * 0.05;
    final double netPayout = available * 0.95;

    final String fmtAvail = available % 1 == 0 ? available.toInt().toString() : available.toStringAsFixed(2);
    final String fmtNet = netPayout % 1 == 0 ? netPayout.toInt().toString() : netPayout.toStringAsFixed(2);
    final String fmtComm = commission % 1 == 0 ? commission.toInt().toString() : commission.toStringAsFixed(2);

    if (!context.mounted) return;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF16161D).withOpacity(0.97),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: const Color(0xFF10B981).withOpacity(0.4), width: 1.5),
              boxShadow: [
                BoxShadow(color: const Color(0xFF10B981).withOpacity(0.2), blurRadius: 30, spreadRadius: 2),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withOpacity(0.18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF10B981), size: 36),
                ),
                const SizedBox(height: 16),
                const Text(
                  "Withdraw to MARTIWOLLET",
                  style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
                  ),
                  child: Column(
                    children: [
                      _buildWithdrawRow("Available Balance", "\$$fmtAvail", Colors.white),
                      const SizedBox(height: 8),
                      _buildWithdrawRow("Platform Fee (5%)", "-\$$fmtComm", Colors.redAccent),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Divider(color: Colors.white12, height: 1),
                      ),
                      _buildWithdrawRow("You Will Receive", "\$$fmtNet", const Color(0xFF10B981)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  "The net amount will be deposited directly into your MARTIWOLLET.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 12, height: 1.5),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: Colors.white.withOpacity(0.2)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text("Cancel", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 6,
                        ),
                        child: const Text("Withdraw Now", style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      final String targetUid = creatorId.isNotEmpty ? creatorId : (SupabaseService.instance.currentUserId ?? '');
      final bool added = await SupabaseService.instance.addMartiWalletBalance(
        netPayout,
        targetUid.isNotEmpty ? targetUid : null,
      );
      if (!added) {
        if (context.mounted) {
          TopBanner.show(
            context,
            title: "Withdrawal Failed",
            message: "Could not deposit funds to your MARTIWOLLET.",
            icon: Icons.error_outline_rounded,
            color: Colors.redAccent,
          );
        }
        return;
      }

      await SupabaseService.instance.client.rpc('record_event_withdrawal', params: {
        'p_event_id': eventId,
        'p_amount': available,
      });

      if (context.mounted) {
        TopBanner.show(
          context,
          title: "Withdrawal Successful!",
          message: "\$$fmtNet deposited to your MARTIWOLLET (5% platform fee deducted).",
          icon: Icons.check_circle_rounded,
          color: const Color(0xFF10B981),
        );
      }
    } catch (_) {
      if (context.mounted) {
        TopBanner.show(
          context,
          title: "Error",
          message: "Something went wrong. Please try again.",
          icon: Icons.error_outline_rounded,
          color: Colors.redAccent,
        );
      }
    }
  }

  Widget _buildWithdrawRow(String label, String value, Color valueColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 13)),
        Text(value, style: TextStyle(color: valueColor, fontWeight: FontWeight.w800, fontSize: 14)),
      ],
    );
  }

  Widget _buildCodeCard(
    String type,
    String code,
    Color badgeColor, {
    String? price,
    bool isEnabled = true,
    bool isInvitedOnly = false,
    String? visibilityBadge,
    String? approvalBadge,
  }) {
    final String cleanPrice = (price ?? '').trim();
    final bool hasPaidPrice = cleanPrice.isNotEmpty && cleanPrice != '0';
    final String priceText = hasPaidPrice ? "\$$cleanPrice" : "Free";

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: isEnabled ? 1.0 : 0.45,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isEnabled
                ? [
                    Colors.white.withOpacity(0.045),
                    badgeColor.withOpacity(0.06),
                  ]
                : [
                    Colors.white.withOpacity(0.02),
                    Colors.white.withOpacity(0.01),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isEnabled ? badgeColor.withOpacity(0.32) : Colors.white.withOpacity(0.1),
            width: isEnabled ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: isEnabled ? badgeColor.withOpacity(0.16) : Colors.white.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          type,
                          style: TextStyle(
                            color: isEnabled ? badgeColor : Colors.white60,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: (hasPaidPrice ? const Color(0xFF10B981) : const Color(0xFF00C9FF)).withOpacity(0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          priceText,
                          style: TextStyle(
                            color: hasPaidPrice ? const Color(0xFF10B981) : const Color(0xFF00C9FF),
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      if (isInvitedOnly)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.amber.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            "INVITED ONLY",
                            style: TextStyle(
                              color: Colors.amber,
                              fontWeight: FontWeight.w800,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      if (visibilityBadge != null)
                        Icon(
                          visibilityBadge == 'PUBLIC' ? Icons.public_rounded : Icons.lock_rounded,
                          color: visibilityBadge == 'PUBLIC' ? const Color(0xFF00C9FF) : Colors.white54,
                          size: 14,
                        ),
                      if (approvalBadge != null)
                        const Icon(
                          Icons.verified_user_rounded,
                          color: Color(0xFF818CF8),
                          size: 14,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    code,
                    style: TextStyle(
                      color: isEnabled ? Colors.white : Colors.white38,
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      letterSpacing: 2.0,
                      fontFamily: 'monospace',
                      decoration: isEnabled ? null : TextDecoration.lineThrough,
                    ),
                  ),
                ],
              ),
            ),
            if (isEnabled)
              IconButton(
                icon: const Icon(Icons.copy_rounded, color: Colors.white70, size: 19),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: code));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("$type copied: $code"),
                      backgroundColor: badgeColor,
                      behavior: SnackBarBehavior.floating,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String title, String subtitle, Color iconColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.15),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 2),
              Text(title, style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(0.5), fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(fontSize: 15, color: Colors.white, fontWeight: FontWeight.w600, height: 1.3)),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Creator QR Code Card with Download ──────────────────────────────────────
class _CreatorQrCard extends StatefulWidget {
  final Map<String, dynamic> item;
  final Color color;
  const _CreatorQrCard({required this.item, required this.color});

  @override
  State<_CreatorQrCard> createState() => _CreatorQrCardState();
}

class _CreatorQrCardState extends State<_CreatorQrCard> {
  final GlobalKey _qrKey = GlobalKey();
  bool _downloading = false;

  Future<void> _downloadQr() async {
    setState(() => _downloading = true);
    try {
      // Capture the QR widget as image
      final boundary =
          _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;

      final image = await boundary.toImage(pixelRatio: 4.0);
      final byteData = await image.toByteData(format: ImageByteFormat.png);
      if (byteData == null) return;

      final Uint8List pngBytes = byteData.buffer.asUint8List();

      // Save to Pictures/Marti directory
      final Directory extDir = await getApplicationDocumentsDirectory();
      final String martiDir = '${extDir.path}/Marti_QR';
      await Directory(martiDir).create(recursive: true);

      final String title = (widget.item['title'] ?? 'event')
          .toString()
          .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      final String fileName = 'QR_$title.png';
      final File file = File('$martiDir/$fileName');
      await file.writeAsBytes(pngBytes);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.download_done_rounded,
                    color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'QR Code saved!\n$martiDir/$fileName',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.green.shade700,
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Download failed: $e'),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String eventId = (widget.item['id'] ?? '').toString();
    final String eventTitle = (widget.item['title'] ?? 'Event').toString();
    // QR encodes the event ID — scanner looks up the event from Firestore by this ID
    final String qrData = eventId.isNotEmpty ? 'MARTI_EVENT:$eventId' : eventTitle;

    return Column(
      children: [
        // QR Code card
        RepaintBoundary(
          key: _qrKey,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: widget.color.withOpacity(0.35),
                  blurRadius: 24,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: Column(
              children: [
                QrImageView(
                  data: qrData,
                  version: QrVersions.auto,
                  size: 200,
                  backgroundColor: Colors.white,
                  eyeStyle: QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: const Color(0xFF0A0A0F),
                  ),
                  dataModuleStyle: QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: const Color(0xFF0A0A0F),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  eventTitle,
                  style: TextStyle(
                    color: widget.color,
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                    letterSpacing: 0.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Scan to Check-in',
                  style: TextStyle(
                    color: Colors.grey.shade500,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Download button
        GestureDetector(
          onTap: _downloading ? null : _downloadQr,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  widget.color.withOpacity(0.85),
                  widget.color,
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: widget.color.withOpacity(0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _downloading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded,
                        color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Text(
                  _downloading ? 'Saving...' : 'Download QR Code',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 6),
        Text(
          'Print and place at the venue entrance for guest check-in',
          style: TextStyle(
              color: Colors.white.withOpacity(0.45), fontSize: 11),
        ),
      ],
    );
  }
}
