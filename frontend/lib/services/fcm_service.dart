import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants.dart';
import '../core/theme.dart';
import '../main.dart' show navigatorKey, scaffoldMessengerKey;
import '../models/disaster_model.dart';
import '../providers/disaster_provider.dart';
import '../widgets/disaster_detail_sheet.dart';

/// Background message handler — must be a top-level function.
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  // FCM automatically displays notifications in the system tray on Android.
}

class FcmService {
  static final FcmService _instance = FcmService._internal();
  factory FcmService() => _instance;
  FcmService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  bool _initialized = false;
  RemoteMessage? _pendingInitialMessage;
  StreamSubscription<String>? _tokenRefreshSubscription;

  // Deduplication cache: "eventType:disasterId" -> last seen timestamp
  final Map<String, DateTime> _recentEvents = {};

  bool _isDuplicate(String eventType, int disasterId) {
    final now = DateTime.now();
    _recentEvents.removeWhere((_, time) => now.difference(time).inSeconds > 60);

    final key = '$eventType:$disasterId';
    final lastTime = _recentEvents[key];
    if (lastTime != null && now.difference(lastTime).inSeconds < 4) {
      return true;
    }
    _recentEvents[key] = now;
    return false;
  }

  /// Call this once after Firebase.initializeApp() in main.dart.
  Future<void> initialize() async {
    if (_initialized) {
      debugPrint('[FCM] ℹ️ FcmService already initialized, skipping duplicate setup');
      return;
    }
    _initialized = true;

    // Register background message handler
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Request permissions (Android 13+, iOS)
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      debugPrint('[FCM] ❌ Notification permission denied');
      return;
    }

    // Cache initial message if app was launched by tapping a notification while terminated
    try {
      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null) {
        _pendingInitialMessage = initialMessage;
        debugPrint('[FCM] 📦 Cached pending initial message: ${initialMessage.data}');
      }
    } catch (e) {
      debugPrint('[FCM] ⚠️ Error retrieving initial message: $e');
    }

    // Foreground messages — show an in-app SnackBar with a VIEW action
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('[FCM] 📩 Foreground message received: ${message.data}');
      _handleForegroundMessage(message);
    });

    // Background taps — app brought from background to foreground via notification tap
    FirebaseMessaging.onMessageOpenedApp.listen(_handleBackgroundNotificationTap);

    debugPrint('[FCM] ✅ FcmService initialized successfully');
  }

  /// Handles notification taps while the app was in the background
  void _handleBackgroundNotificationTap(RemoteMessage message) {
    debugPrint('[FCM] 👆 Notification tapped from background: ${message.data}');
    final ctx = navigatorKey.currentContext;
    if (ctx != null) {
      _openDisasterDetail(message.data, ctx);
    }
  }

  /// Consumes the pending initial message after the user is authenticated
  /// and the dashboard has mounted.
  void consumePendingInitialMessage(BuildContext context) {
    final message = _pendingInitialMessage;
    if (message == null) return;
    _pendingInitialMessage = null; // Ensure consumed only once
    debugPrint('[FCM] 🚀 Consuming pending initial message');
    _openDisasterDetail(message.data, context);
  }

  static const MethodChannel _systemNotificationChannel =
      MethodChannel('com.reliefsync/notifications');

  /// Displays a real Android OS heads-up status bar notification with sound and red bell icon
  static Future<void> showSystemNotification({
    required String title,
    required String body,
    int? id,
  }) async {
    try {
      await _systemNotificationChannel.invokeMethod('showNotification', {
        'title': title,
        'body': body,
        'id': id ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
      });
      debugPrint('[SystemNotification] ✅ Dispatched native notification: $title');
    } catch (e) {
      debugPrint('[SystemNotification] ⚠️ Platform notification error: $e');
    }
  }

  /// Handles foreground notification display via an unobtrusive SnackBar
  void _handleForegroundMessage(RemoteMessage message) {
    final data = message.data;
    final rawId = data['disasterId'];
    final disasterId = rawId != null ? int.tryParse(rawId.toString()) ?? 0 : 0;

    final name = data['disasterName']?.toString() ??
        message.notification?.title ??
        'Disaster Alert';
    final severity = data['severity']?.toString() ?? 'High';
    final description = data['description']?.toString() ??
        message.notification?.body ??
        'Immediate precautions advised.';

    // Always trigger real Android system status bar / heads-up notification with sound & bell icon
    showSystemNotification(
      title: '🚨 HAND Disaster Alert: $name',
      body: 'Severity: $severity | $description',
      id: disasterId,
    );

    if (_isDuplicate('banner', disasterId)) {
      debugPrint('[FCM] 🔁 Suppressed duplicate foreground banner for disaster $disasterId');
      return;
    }

    final messenger = scaffoldMessengerKey.currentState;
    if (messenger == null) {
      debugPrint('[FCM] ⚠️ ScaffoldMessengerState not available for SnackBar');
      return;
    }

    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        backgroundColor: Colors.grey[900],
        content: Row(
          children: [
            Image.asset(
              'assets/images/alert_bell.png',
              width: 32,
              height: 32,
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.severityColor(severity),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                severity,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'VIEW',
          textColor: AppTheme.warning,
          onPressed: () {
            final ctx = navigatorKey.currentContext;
            if (ctx != null) {
              _openDisasterDetail(data, ctx);
            }
          },
        ),
      ),
    );
  }

  /// Opens the disaster detail bottom sheet safely
  void _openDisasterDetail(Map<String, dynamic> data, BuildContext context) {
    final rawId = data['disasterId'];
    final disasterId = rawId != null ? int.tryParse(rawId.toString()) ?? 0 : 0;

    if (_isDuplicate('detail', disasterId)) {
      debugPrint('[FCM] 🔁 Suppressed duplicate detail sheet for disaster $disasterId');
      return;
    }

    final disaster = _resolveDisaster(data, context);
    showDisasterDetailSheet(context, disaster);
  }

  /// Safely builds a DisasterModel from the incoming FCM payload data,
  /// preferring the rich record from DisasterProvider if available.
  DisasterModel _resolveDisaster(Map<String, dynamic> data, BuildContext? context) {
    final rawId = data['disasterId'];
    final disasterId = rawId != null ? int.tryParse(rawId.toString()) : null;

    if (context != null && disasterId != null && disasterId > 0) {
      try {
        final dp = Provider.of<DisasterProvider>(context, listen: false);
        final found = dp.disasters.firstWhere(
          (d) => d.id == disasterId,
          orElse: () => _buildFallbackModel(data, disasterId),
        );
        return found;
      } catch (_) {
        // Provider lookup fallback
      }
    }

    return _buildFallbackModel(data, disasterId ?? 0);
  }

  DisasterModel _buildFallbackModel(Map<String, dynamic> data, int id) {
    return DisasterModel(
      id: id,
      name: data['disasterName']?.toString() ?? 'Disaster Alert',
      type: data['disasterType']?.toString() ?? 'General',
      severity: data['severity']?.toString() ?? 'High',
      description: data['description']?.toString() ?? '',
      latitude: double.tryParse(data['latitude']?.toString() ?? '0.0') ?? 0.0,
      longitude: double.tryParse(data['longitude']?.toString() ?? '0.0') ?? 0.0,
      radiusKm: int.tryParse(data['radiusKm']?.toString() ?? '0') ?? 0,
      status: 'Active',
      createdAt: DateTime.now(),
    );
  }

  /// Gets the FCM token and registers it with the backend.
  /// Call this after a successful login.
  Future<void> registerTokenWithBackend() async {
    try {
      final token = await _messaging.getToken();
      if (token == null) {
        debugPrint('[FCM] ⚠️ Could not get FCM token');
        return;
      }

      final maskedToken = token.length > 12
          ? '${token.substring(0, 6)}...${token.substring(token.length - 6)}'
          : '***';
      debugPrint('[FCM] 📱 Device Token: $maskedToken');

      final prefs = await SharedPreferences.getInstance();
      final authToken = prefs.getString('auth_token');
      if (authToken == null) return;

      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/auth/fcm-token'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $authToken',
        },
        body: jsonEncode({'fcm_token': token}),
      );

      if (response.statusCode == 200) {
        debugPrint('[FCM] ✅ Token registered with backend');
      } else {
        debugPrint('[FCM] ⚠️ Token registration failed: ${response.statusCode}');
      }

      // Re-register on token refresh — ensure subscription is added only once
      _tokenRefreshSubscription ??=
          _messaging.onTokenRefresh.listen((newToken) async {
          final tok = prefs.getString('auth_token');
          if (tok == null) return;
          await http.post(
            Uri.parse('${AppConstants.baseUrl}/auth/fcm-token'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $tok',
            },
            body: jsonEncode({'fcm_token': newToken}),
          );
        });
    } catch (e) {
      debugPrint('[FCM] ❌ Error registering token: $e');
    }
  }
}
