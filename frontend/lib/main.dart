import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/theme.dart';
import 'core/constants.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/disaster_provider.dart';
import 'providers/location_provider.dart';
import 'providers/emergency_provider.dart';
import 'providers/chat_provider.dart';
import 'providers/prediction_provider.dart';
import 'screens/login_screen.dart';
import 'screens/intro_screen.dart';
import 'screens/dashboard/admin_dashboard.dart';
import 'screens/dashboard/ngo_dashboard.dart';
import 'screens/dashboard/volunteer_dashboard.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:video_player_win/video_player_win.dart';
import 'screens/dashboard/citizen_dashboard.dart';
import 'services/fcm_service.dart';
import 'widgets/emergency_overlay.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && Platform.isWindows) {
    WindowsVideoPlayer.registerWith();
  }
  // Pre-warm SharedPreferences so it's instant when AuthProvider reads it
  final prefs = await SharedPreferences.getInstance();
  final bool hasSeenIntro = (prefs.getBool(AppConstants.introSeenKey) ?? false) ||
                            prefs.getString(AppConstants.tokenKey) != null ||
                            prefs.getString(AppConstants.userKey) != null;
  if (hasSeenIntro && !(prefs.getBool(AppConstants.introSeenKey) ?? false)) {
    await prefs.setBool(AppConstants.introSeenKey, true);
  }
  // Initialize Firebase for push notifications and analytics
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    // Initialize FCM service (requests permissions, sets up handlers)
    await FcmService().initialize();

    // Initialize Firebase Analytics safely
    try {
      final analytics = FirebaseAnalytics.instance;
      await analytics.setAnalyticsCollectionEnabled(true);
      await analytics.logEvent(name: 'hand_analytics_test');
      debugPrint('[Analytics] ✅ Initialized and test event logged');
    } catch (analyticsError) {
      debugPrint('[Analytics] Initialization error: $analyticsError');
    }
  } catch (e) {
    // Firebase init failure should not crash the app
    debugPrint('[Firebase] Initialization error: $e');
  }
  runApp(HandApp(hasSeenIntro: hasSeenIntro));
}

class HandApp extends StatelessWidget {
  final bool hasSeenIntro;

  const HandApp({super.key, this.hasSeenIntro = false});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => DisasterProvider()),
        ChangeNotifierProvider(create: (_) => LocationProvider()),
        ChangeNotifierProvider(create: (_) => EmergencyProvider()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
        ChangeNotifierProvider(create: (_) => PredictionProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (_, themeProvider, _) => MaterialApp(
          navigatorKey: navigatorKey,
          scaffoldMessengerKey: scaffoldMessengerKey,
          title: 'HAND',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeProvider.themeMode,
          home: hasSeenIntro ? const _AuthGate() : const IntroScreen(nextScreen: _AuthGate()),
        ),
      ),
    );
  }
}

class _AuthGate extends StatefulWidget {
  const _AuthGate();

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  bool _tokenRegistered = false;
  bool _sosListening = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    // Initialize listeners once logged in
    if (auth.isLoggedIn) {
      context.read<EmergencyProvider>().updateUserContext(
        userId: auth.user?.id,
        role: auth.role,
      );
      if (!_sosListening) {
        _sosListening = true;
        context.read<EmergencyProvider>().listenToSosAlerts();
      }
    } else {
      _sosListening = false;
      context.read<EmergencyProvider>().updateUserContext(userId: null, role: null);
    }

    // Register FCM token once after successful login
    if (auth.isLoggedIn && !_tokenRegistered) {
      _tokenRegistered = true;
      FcmService().registerTokenWithBackend();
      // Consume any pending initial message once dashboard mounts
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          FcmService().consumePendingInitialMessage(context);
        }
      });
    } else if (!auth.isLoggedIn) {
      _tokenRegistered = false; // Reset on logout
    }

    if (!auth.isLoggedIn) {
      return const LoginScreen();
    }

    Widget dashboard;
    switch (auth.role) {
      case 'admin':
        dashboard = const AdminDashboard();
        break;
      case 'ngo':
        dashboard = const NgoDashboard();
        break;
      case 'volunteer':
        dashboard = const VolunteerDashboard();
        break;
      default:
        dashboard = const CitizenDashboard();
    }

    return Stack(
      children: [
        dashboard,
        if (auth.role != 'citizen') const EmergencyOverlay(),
      ],
    );
  }
}
