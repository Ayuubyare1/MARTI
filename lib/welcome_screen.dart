import 'dart:ui';
import 'dart:math';
import 'package:flutter/material.dart';
import 'auth/login_screen.dart';
import 'auth/signup_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with TickerProviderStateMixin {
  late AnimationController _orbController;
  late AnimationController _entryController;
  late Animation<double> _fadeAnim;
  late Animation<double> _scaleAnim;
  late Animation<Offset> _slideAnim;
  late Animation<Offset> _btnSlideAnim;
  int _currentFeature = 0;

  final List<Map<String, dynamic>> _features = [
    {
      'icon': Icons.celebration_rounded,
      'color': const Color(0xFF6366F1),
      'title': 'Create Events',
      'sub': 'Design beautiful invitations for any occasion in seconds.',
    },
    {
      'icon': Icons.qr_code_scanner_rounded,
      'color': const Color(0xFF06B6D4),
      'title': 'Scan & Verify',
      'sub': 'Check in guests at the venue instantly with QR scanning.',
    },
    {
      'icon': Icons.group_rounded,
      'color': const Color(0xFFFC466B),
      'title': 'Manage Guests',
      'sub': 'Track RSVPs, approvals, and VIP lists all in one place.',
    },
  ];

  @override
  void initState() {
    super.initState();

    _orbController = AnimationController(
      duration: const Duration(seconds: 16),
      vsync: this,
    )..repeat();

    _entryController = AnimationController(
      duration: const Duration(milliseconds: 1100),
      vsync: this,
    );

    _fadeAnim = CurvedAnimation(parent: _entryController, curve: Curves.easeOut);
    _scaleAnim = Tween<double>(begin: 0.88, end: 1.0).animate(
        CurvedAnimation(parent: _entryController, curve: Curves.easeOutBack));
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.3), end: Offset.zero)
        .animate(CurvedAnimation(
            parent: _entryController, curve: Curves.easeOutCubic));
    _btnSlideAnim = Tween<Offset>(begin: const Offset(0, 0.5), end: Offset.zero)
        .animate(CurvedAnimation(
            parent: _entryController,
            curve: const Interval(0.3, 1.0, curve: Curves.easeOutCubic)));

    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) _entryController.forward();
    });

    // Auto-rotate feature cards
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 3));
      if (!mounted) return false;
      setState(() => _currentFeature = (_currentFeature + 1) % _features.length);
      return true;
    });
  }

  @override
  void dispose() {
    _orbController.dispose();
    _entryController.dispose();
    super.dispose();
  }

  void _go(Widget screen) {
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => screen,
        transitionsBuilder: (_, animation, __, child) {
          const begin = Offset(0.0, 1.0);
          const end = Offset.zero;
          final tween = Tween(begin: begin, end: end)
              .chain(CurveTween(curve: Curves.easeOutCubic));
          return SlideTransition(position: animation.drive(tween), child: child);
        },
        transitionDuration: const Duration(milliseconds: 500),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final feature = _features[_currentFeature];
    final featureColor = feature['color'] as Color;

    return Scaffold(
      backgroundColor: const Color(0xFF060610),
      body: Stack(
        children: [
          // ── Background orbs ─────────────────────────────
          AnimatedBuilder(
            animation: _orbController,
            builder: (_, __) {
              final t = _orbController.value * 2 * pi;
              return Stack(children: [
                Positioned(
                  top: -100 + sin(t * 0.8) * 60,
                  right: -60 + cos(t * 0.8) * 60,
                  child: _orb(350, const Color(0xFF6366F1), 0.45),
                ),
                Positioned(
                  top: size.height * 0.35 + cos(t) * 50,
                  left: -100 + sin(t) * 50,
                  child: _orb(300, const Color(0xFF8B5CF6), 0.35),
                ),
                Positioned(
                  bottom: size.height * 0.15 + sin(t * 1.3) * 40,
                  right: size.width * 0.1 + cos(t * 1.3) * 40,
                  child: _orb(220, const Color(0xFF06B6D4), 0.3),
                ),
              ]);
            },
          ),

          // ── Glassmorphism overlay ───────────────────────
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 100, sigmaY: 100),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.35),
                      const Color(0xFF060610).withOpacity(0.85),
                      const Color(0xFF060610),
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // ── Main content ────────────────────────────────
          SafeArea(
            child: Column(
              children: [
                // Top section: Logo + Feature card
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(height: 20),

                        // App name badge
                        FadeTransition(
                          opacity: _fadeAnim,
                          child: ScaleTransition(
                            scale: _scaleAnim,
                            child: Column(
                              children: [
                                // Glowing logo
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 600),
                                  curve: Curves.easeOutCubic,
                                  padding: const EdgeInsets.all(22),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        featureColor.withOpacity(0.8),
                                        featureColor.withOpacity(0.5),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: featureColor.withOpacity(0.5),
                                        blurRadius: 40,
                                        spreadRadius: 4,
                                      ),
                                    ],
                                  ),
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 400),
                                    child: Icon(
                                      feature['icon'] as IconData,
                                      key: ValueKey(_currentFeature),
                                      color: Colors.white,
                                      size: 46,
                                    ),
                                  ),
                                ),

                                const SizedBox(height: 32),

                                // App title
                                const Text(
                                  "Marti",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 52,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -2.5,
                                    height: 1,
                                  ),
                                ),

                                const SizedBox(height: 10),

                                Text(
                                  "Premium Event & Invitation Platform",
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.45),
                                    fontSize: 14,
                                    letterSpacing: 0.5,
                                  ),
                                ),

                                const SizedBox(height: 44),

                                // Animated Feature card
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 500),
                                  transitionBuilder: (child, anim) =>
                                      FadeTransition(
                                          opacity: anim,
                                          child: SlideTransition(
                                            position: Tween<Offset>(
                                                    begin: const Offset(0.1, 0),
                                                    end: Offset.zero)
                                                .animate(anim),
                                            child: child,
                                          )),
                                  child: Container(
                                    key: ValueKey(_currentFeature),
                                    padding: const EdgeInsets.all(24),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.04),
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(
                                          color: featureColor.withOpacity(0.2),
                                          width: 1.5),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: featureColor.withOpacity(0.15),
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                          child: Icon(
                                              feature['icon'] as IconData,
                                              color: featureColor,
                                              size: 24),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                feature['title'] as String,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                feature['sub'] as String,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withOpacity(0.5),
                                                  fontSize: 13,
                                                  height: 1.4,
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

                                // Page dots
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(
                                    _features.length,
                                    (i) => AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 300),
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 4),
                                      width: i == _currentFeature ? 24 : 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: i == _currentFeature
                                            ? featureColor
                                            : Colors.white.withOpacity(0.2),
                                        borderRadius:
                                            BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom buttons panel
                SlideTransition(
                  position: _btnSlideAnim,
                  child: FadeTransition(
                    opacity: _fadeAnim,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.03),
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(40)),
                        border: Border(
                            top: BorderSide(
                                color: Colors.white.withOpacity(0.07),
                                width: 1)),
                      ),
                      padding: const EdgeInsets.fromLTRB(28, 32, 28, 48),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Sign In  button
                          SizedBox(
                            width: double.infinity,
                            height: 62,
                            child: ElevatedButton(
                              onPressed: () => _go(const LoginScreen()),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(22)),
                                padding: EdgeInsets.zero,
                              ),
                              child: Ink(
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF6366F1),
                                      Color(0xFF8B5CF6)
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(22),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF6366F1)
                                          .withOpacity(0.45),
                                      blurRadius: 24,
                                      offset: const Offset(0, 10),
                                    ),
                                  ],
                                ),
                                child: Container(
                                  alignment: Alignment.center,
                                  child: const Text(
                                    "Sign In",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          // Create Account button
                          SizedBox(
                            width: double.infinity,
                            height: 62,
                            child: OutlinedButton(
                              onPressed: () => _go(const SignUpScreen()),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                    color: Colors.white.withOpacity(0.15),
                                    width: 1.5),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(22)),
                              ),
                              child: const Text(
                                "Create Account",
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.4),
                              ),
                            ),
                          ),

                          const SizedBox(height: 20),

                          Text(
                            "By continuing, you agree to our Terms & Privacy Policy.",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: Colors.white.withOpacity(0.25),
                                fontSize: 12,
                                height: 1.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _orb(double size, Color color, double opacity) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withOpacity(opacity),
        ),
      );
}
