import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../services/supabase_service.dart';
import '../widgets/top_banner.dart';
import 'dart:ui' as ui;

class ScannerScreen extends StatefulWidget {
  final int scanAttempts;
  final Map<String, dynamic>? event;

  const ScannerScreen({
    super.key,
    required this.scanAttempts,
    this.event,
  });

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _lineController;
  final TextEditingController _manualCtrl = TextEditingController();
  final MobileScannerController _cam = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    autoStart: true,
  );

  bool _detected = false;
  bool _verifying = false;
  bool _torchOn = false;

  @override
  void initState() {
    super.initState();
    _lineController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _lineController.dispose();
    _manualCtrl.dispose();
    _cam.dispose();
    super.dispose();
  }

  Future<void> _verifyCode(String raw) async {
    final rawTrimmed = raw.trim();
    if (rawTrimmed.isEmpty || _verifying) return;

    setState(() {
      _verifying = true;
      _detected = true;
    });

    try {
      final user = SupabaseService.instance.currentUser;
      final client = SupabaseService.instance.client;

      // ── CASE 1: Attendee scanning Host's event QR (MARTI_EVENT:eventId) ──
      if (rawTrimmed.startsWith('MARTI_EVENT:')) {
        final scannedEventId = rawTrimmed.substring('MARTI_EVENT:'.length).trim();

        if (scannedEventId.isEmpty) {
          _showResult(
            title: 'Invalid QR Code',
            message: 'This QR code does not contain a valid event ID.',
            label: 'Invalid',
            labelColor: Colors.red,
            success: false,
          );
          return;
        }

        // Load event data via secure RPC (works even before guest list check)
        final isUuid = RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).hasMatch(scannedEventId);
        final rawEvent = isUuid
            ? await client.rpc('get_event_scan_info', params: {'p_event_id': scannedEventId})
            : null;
        final Map<String, dynamic>? eventData =
            rawEvent is Map ? Map<String, dynamic>.from(rawEvent) : null;

        if (eventData == null) {
          _showResult(
            title: 'Event Not Found',
            message: 'No event found for this QR code.',
            label: 'Unknown Event',
            labelColor: Colors.red,
            success: false,
          );
          return;
        }

        final eventTitle = (eventData['title'] ?? 'Event').toString();
        final hostName = (eventData['creator_name'] ?? 'Event Host').toString();
        final bool allowReferral = eventData['allow_referral'] == true;

        if (user == null) {
          _showResult(
            title: 'Not Logged In',
            message: 'You must be logged in to check in.',
            label: 'Error',
            labelColor: Colors.red,
            success: false,
          );
          return;
        }

        final creatorId = (eventData['creator_id'] ?? '').toString();
        if (user.id == creatorId) {
          _showResult(
            title: 'Event Host',
            message: 'You are the host of "$eventTitle".',
            label: 'Host',
            labelColor: Colors.purpleAccent,
            success: true,
          );
          return;
        }

        // Find the current user's latest request for this event
        final myReqs = await client
            .from('requests')
            .select()
            .eq('event_id', scannedEventId)
            .eq('applicant_id', user.id)
            .order('created_at', ascending: false);

        if (myReqs.isEmpty) {
          _showResult(
            title: 'Not on Guest List',
            message: 'You are not on the guest list for "$eventTitle".\nPlease join using an invitation code first.',
            label: 'Not Registered',
            labelColor: Colors.redAccent,
            success: false,
          );
          return;
        }

        final myReqData = myReqs.firstWhere(
          (r) {
            final st = (r['status'] ?? '').toString();
            return st != 'Rejected' && st != 'Left';
          },
          orElse: () => myReqs.first,
        );
        final bool alreadyScanned = myReqData['is_scanned'] == true;
        final String status = (myReqData['status'] ?? 'Pending').toString();
        final String codeUsed = (myReqData['code_used'] ?? '').toString();

        if (status == 'Rejected' || status == 'Left') {
          _showResult(
            title: 'Access Denied',
            message: status == 'Left'
                ? 'You left "$eventTitle". Please rejoin with a valid code first.'
                : 'Your request to join "$eventTitle" was declined by the host.',
            label: status,
            labelColor: Colors.redAccent,
            success: false,
          );
          return;
        } else if (status != 'Accepted') {
          _showResult(
            title: 'Request Pending',
            message: 'Your request to join "$eventTitle" is still pending host approval.\nHost: $hostName',
            label: 'Pending',
            labelColor: const Color(0xFFFDBB2D),
            success: false,
          );
          return;
        }

        if (alreadyScanned) {
          _showResult(
            title: 'Already Checked In ✓',
            message: 'You have already been checked in to "$eventTitle".\nHost: $hostName',
            label: 'Already Scanned',
            labelColor: Colors.greenAccent,
            success: true,
          );
          return;
        }

        // Mark as scanned
        await client.from('requests').update({
          'is_scanned': true,
          'scanned_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', myReqData['id']);

        // Determine access label
        String label = 'Registered Guest';
        Color labelColor = const Color(0xFF6366F1);
        final vip = (eventData['vip_code'] ?? '').toString().toUpperCase();
        final regular = (eventData['regular_code'] ?? '').toString().toUpperCase();
        final priv = (eventData['private_code'] ?? '').toString().toUpperCase();
        final codeUp = codeUsed.toUpperCase();
        if (vip.isNotEmpty && codeUp == vip) {
          label = 'VIP Access';
          labelColor = const Color(0xFFFDBB2D);
        } else if (regular.isNotEmpty && codeUp == regular) {
          label = 'Regular Access';
          labelColor = const Color(0xFF00C9FF);
        } else if ((priv.isNotEmpty && codeUp == priv) || codeUp.startsWith('REF-')) {
          label = allowReferral && codeUp == priv ? 'Private Access (Can Re-invite)' : 'Private Access';
          labelColor = const Color(0xFFFC466B);
        }

        _showResult(
          title: 'Checked In Successfully ✓',
          message: 'Welcome! You are officially checked in to "$eventTitle".\nHost: $hostName',
          label: label,
          labelColor: labelColor,
          success: true,
        );
        return;
      }

      // ── CASE 2: Host scanning a guest's referral sub-code (REF-...) ──
      final code = rawTrimmed.toUpperCase();
      final eventId = (widget.event?['id'] ?? '').toString();
      final eventTitle = (widget.event?['title'] ?? 'Event').toString();

      final refRows = await client
          .from('requests')
          .select()
          .eq('personal_referral_code', code);

      if (refRows.isNotEmpty) {
        final rd = refRows.first;
        final referrer = (rd['applicant_display_name'] ?? '').toString().trim();
        final stopped = rd['reinvite_stopped'] == true;
        final used = (rd['reinvited'] as num?)?.toInt() ?? 0;
        final limit = (rd['reinvite_limit'] as num?)?.toInt() ?? 2;

        if (stopped) {
          _showResult(
            title: 'Access Denied',
            message: 'Re-invitation from "$referrer" has been stopped.',
            label: 'Stopped',
            labelColor: Colors.red,
            success: false,
            extra: 'Usage: $used / $limit',
          );
          return;
        }

        if (used >= limit) {
          _showResult(
            title: 'Referral Limit Reached',
            message: 'Code from "$referrer" — limit of $limit people reached.',
            label: 'Limit Exceeded',
            labelColor: Colors.redAccent,
            success: false,
            extra: 'Usage: $used / $limit',
          );
          return;
        }

        // Mark the re-invited guest's request as scanned (if found)
        if (user != null && eventId.isNotEmpty) {
          await client.from('requests').update({
            'is_scanned': true,
            'scanned_at': DateTime.now().toUtc().toIso8601String(),
          }).eq('event_id', eventId).eq('applicant_id', user.id);
        }

        _showResult(
          title: 'Re-invited Guest Verified ✓',
          message: 'Welcome! Re-invited by: $referrer.\nYou are officially part of "$eventTitle".',
          label: 'Private Sub-Code',
          labelColor: const Color(0xFF92FE9D),
          success: true,
          extra: 'Usage: ${used + 1} / $limit',
        );
        return;
      }

      // ── CASE 3: Host scanning a known guest's used code ──
      final cuRows = eventId.isNotEmpty
          ? await client
              .from('requests')
              .select()
              .eq('code_used', code)
              .eq('event_id', eventId)
          : await client
              .from('requests')
              .select()
              .eq('code_used', code);

      if (cuRows.isNotEmpty) {
        final gd = cuRows.first;
        final guestName = (gd['applicant_display_name'] ?? '').toString().trim();
        final status = (gd['status'] ?? 'Pending').toString();
        final alreadyScanned = gd['is_scanned'] == true;

        if (alreadyScanned) {
          _showResult(
            title: 'Already Checked In',
            message: '${guestName.isNotEmpty ? guestName : 'This guest'} was already scanned in.',
            label: 'Already Scanned',
            labelColor: Colors.greenAccent,
            success: true,
          );
          return;
        }

        if (status == 'Accepted') {
          await client.from('requests').update({
            'is_scanned': true,
            'scanned_at': DateTime.now().toUtc().toIso8601String(),
          }).eq('id', gd['id']);
        }

        _showResult(
          title: status == 'Accepted' ? 'Guest Checked In ✓' : 'Status: $status',
          message: 'Guest: ${guestName.isNotEmpty ? guestName : 'Guest'} • Status: $status',
          label: 'Registered Guest',
          labelColor: status == 'Accepted'
              ? const Color(0xFF92FE9D)
              : const Color(0xFFFDBB2D),
          success: status == 'Accepted',
        );
        return;
      }

      // ── CASE 4: Nothing matched ──
      _showResult(
        title: 'Invalid Code',
        message: 'No guest or event matches this code.',
        label: 'Unknown',
        labelColor: Colors.red,
        success: false,
      );
    } catch (e) {
      if (mounted) {
        TopBanner.show(
          context,
          title: 'Scan Error',
          message: SupabaseService.safeUserError(
            e,
            fallback: 'Could not verify QR code. Please try again.',
          ),
          icon: Icons.error_outline_rounded,
          color: Colors.redAccent,
        );
        setState(() {
          _detected = false;
          _verifying = false;
        });
      }
    }
  }

  void _showResult({
    required String title,
    required String message,
    required String label,
    required Color labelColor,
    required bool success,
    String? extra,
  }) {
    if (!mounted) return;
    setState(() => _verifying = false);

    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withOpacity(0.65),
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (context, anim1, anim2) {
        return BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: AlertDialog(
            backgroundColor: const Color(0xFF13131A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(32),
              side: BorderSide(color: labelColor.withOpacity(0.3), width: 1.5),
            ),
            titlePadding: const EdgeInsets.only(top: 32, left: 24, right: 24, bottom: 16),
            contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            actionsPadding: const EdgeInsets.all(24),
            title: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: labelColor.withOpacity(0.15),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: labelColor.withOpacity(0.4),
                        blurRadius: 24,
                        spreadRadius: 2,
                      )
                    ],
                  ),
                  child: Icon(
                    success ? Icons.verified_rounded : Icons.gpp_bad_rounded,
                    color: labelColor,
                    size: 64,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 24,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    color: labelColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: labelColor.withOpacity(0.25)),
                  ),
                  child: Text(
                    label.toUpperCase(),
                    style: TextStyle(
                      color: labelColor,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.85),
                    fontSize: 15,
                    height: 1.6,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (extra != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      extra,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.6),
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: labelColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    elevation: 8,
                    shadowColor: labelColor.withOpacity(0.5),
                  ),
                  onPressed: () {
                    Navigator.pop(context); // close dialog
                    Navigator.pop(context, success); // close scanner
                  },
                  child: Text(
                    success ? 'Done \u2713' : 'Close',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Real camera live preview — fills entire screen
          Positioned.fill(
            child: MobileScanner(
              controller: _cam,
              fit: BoxFit.cover,
              onDetect: (capture) {
                if (_detected) return;
                final code = capture.barcodes.firstOrNull?.rawValue;
                if (code != null && code.trim().isNotEmpty) {
                  _verifyCode(code);
                }
              },
              errorBuilder: (context, error, child) {
                return Container(
                  color: const Color(0xFF0A0A0F),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.no_photography_rounded,
                            size: 64, color: Colors.white24),
                        const SizedBox(height: 16),
                        const Text(
                          'Camera Permission Required',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Please allow camera access in Settings',
                          style: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                              fontSize: 13),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6366F1),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            Navigator.pop(context, null);
                          },
                          icon: const Icon(Icons.settings_rounded,
                              color: Colors.white, size: 18),
                          label: const Text('Open Settings',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Dark vignette so UI elements are readable
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 0.75,
                  colors: [
                    Colors.transparent,
                    Colors.black.withOpacity(0.70),
                  ],
                ),
              ),
            ),
          ),

          // All controls & overlays in SafeArea
          SafeArea(
            child: Column(
              children: [
                // Top bar
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _circleBtn(
                        icon: Icons.close_rounded,
                        onTap: () => Navigator.pop(context, null),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: Colors.white.withOpacity(0.15)),
                        ),
                        child: const Text(
                          'Scan Event QR Code',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      _circleBtn(
                        icon: _torchOn
                            ? Icons.flash_on_rounded
                            : Icons.flash_off_rounded,
                        color: _torchOn ? Colors.amberAccent : Colors.white,
                        onTap: () async {
                          await _cam.toggleTorch();
                          setState(() => _torchOn = !_torchOn);
                        },
                      ),
                    ],
                  ),
                ),

                const Spacer(),

                // Viewfinder with animated scan line
                _buildViewfinder(),

                const SizedBox(height: 20),

                // Hint
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Place the event QR code here to verify',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w500),
                  ),
                ),

                const SizedBox(height: 36),
              ],
            ),
          ),

          // Full-screen verifying spinner
          if (_verifying)
            Positioned.fill(
              child: Container(
                color: Colors.black54,
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        color: Color(0xFF00C9FF),
                        strokeWidth: 3,
                      ),
                      SizedBox(height: 14),
                      Text(
                        'Verifying...',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildViewfinder() {
    const size = 270.0;
    const cs = 28.0;
    const ct = 4.0;
    const color = Color(0xFF00C9FF);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          // Four corner brackets
          ..._corners(size, cs, ct, color),

          // Animated red gradient scan line
          AnimatedBuilder(
            animation: _lineController,
            builder: (_, __) => Positioned(
              top: _lineController.value * (size - 4),
              left: 16,
              right: 16,
              child: Container(
                height: 2.5,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [
                    Colors.transparent,
                    Color(0xFFFC466B),
                    Colors.transparent,
                  ]),
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFC466B).withOpacity(0.8),
                      blurRadius: 8,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _corners(double size, double cs, double ct, Color c) {
    Widget corner(double top, double left,
        {bool borderTop = false,
        bool borderBottom = false,
        bool borderLeft = false,
        bool borderRight = false}) =>
        Positioned(
          top: top,
          left: left,
          child: Container(
            width: cs,
            height: cs,
            decoration: BoxDecoration(
              border: Border(
                top: borderTop
                    ? BorderSide(color: c, width: ct)
                    : BorderSide.none,
                bottom: borderBottom
                    ? BorderSide(color: c, width: ct)
                    : BorderSide.none,
                left: borderLeft
                    ? BorderSide(color: c, width: ct)
                    : BorderSide.none,
                right: borderRight
                    ? BorderSide(color: c, width: ct)
                    : BorderSide.none,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        );

    return [
      corner(0, 0, borderTop: true, borderLeft: true),
      corner(0, size - cs, borderTop: true, borderRight: true),
      corner(size - cs, 0, borderBottom: true, borderLeft: true),
      corner(size - cs, size - cs, borderBottom: true, borderRight: true),
    ];
  }

  Widget _circleBtn({
    required IconData icon,
    required VoidCallback onTap,
    Color color = Colors.white,
  }) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.black54,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withOpacity(0.15)),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
      );
}
