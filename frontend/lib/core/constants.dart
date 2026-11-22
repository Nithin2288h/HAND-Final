import 'package:flutter/foundation.dart' show kIsWeb;

/// App-wide constants
class AppConstants {
  // Live backend on Render (disabled for local desktop run):
  // static const String baseUrl = 'https://hand-pkfz.onrender.com/api';
  // static const String socketUrl = 'https://hand-pkfz.onrender.com';

  // For Chrome web, use localhost directly to avoid cross-network issues.
  // For physical mobile device, use hotspot IP 192.168.137.1.
  static String get baseUrl =>
      kIsWeb ? 'http://localhost:5000/api' : 'http://192.168.137.1:5000/api';

  static String get socketUrl =>
      kIsWeb ? 'http://localhost:5001' : 'http://192.168.137.1:5001';

  static const String tokenKey = 'auth_token';
  static const String userKey = 'user_data';
  static const String themeKey = 'theme_mode';
  static const String introSeenKey = 'has_seen_intro_animation';
}

/// Disaster severity colors
class SeverityColors {
  static const Map<String, String> colors = {
    'Low': '#FFD700',
    'Medium': '#FF8C00',
    'High': '#FF4500',
    'Critical': '#8B0000',
  };
}
