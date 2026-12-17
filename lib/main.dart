import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'welcome_screen.dart';
import 'dashboard.dart';
import 'screens/splash_screen.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return const Material(
      color: Color(0xFF0A0A0C),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Something went wrong. Please restart or try again.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ),
      ),
    );
  };
  await Supabase.initialize(
    url: 'https://uaydddyqquwzaekwckzb.supabase.co',
    publishableKey: 'sb_publishable_EVrpP5BrBqo8VHQ0U1YZ8g_3nHz1zaR',
  );
  await NotificationService.instance.init();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: NotificationService.instance.navigatorKey,
      title: 'Marti App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          secondary: Colors.white,
        ),
        useMaterial3: true,
      ),
      home: const SplashScreen(nextScreen: AuthWrapper()),
    );
  }
}

/// Routes users to [DashboardScreen] when signed-in, or [WelcomeScreen] when not.
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;

        if (snapshot.connectionState == ConnectionState.waiting &&
            session == null) {
          return const Scaffold(
            backgroundColor: Color(0xFF080810),
            body: Center(
              child: CircularProgressIndicator(
                color: Color(0xFF6366F1),
                strokeWidth: 2.5,
              ),
            ),
          );
        }

        if (session != null) {
          return const DashboardScreen();
        }

        NotificationService.instance.stopRealtimeMonitoring();
        return const WelcomeScreen();
      },
    );
  }
}

