import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants.dart';

class ApiService {
  static String? _token;
  static SharedPreferences? _prefs;
  static final http.Client _client = http.Client();
  static const Duration _timeout = Duration(seconds: 10);
  static void Function()? onUnauthorized;

  static Future<SharedPreferences> get _cachedPrefs async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  static Future<String?> getToken() async {
    if (_token != null) return _token;
    final prefs = await _cachedPrefs;
    _token = prefs.getString(AppConstants.tokenKey);
    return _token;
  }

  static void setToken(String token) async {
    _token = token;
    final prefs = await _cachedPrefs;
    await prefs.setString(AppConstants.tokenKey, token);
  }

  static void clearToken() async {
    _token = null;
    final prefs = await _cachedPrefs;
    await prefs.remove(AppConstants.tokenKey);
    await prefs.remove(AppConstants.userKey);
  }

  static Future<Map<String, String>> _headers({bool auth = true}) async {
    final headers = {'Content-Type': 'application/json'};
    if (auth) {
      final token = await getToken();
      if (token != null) headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static Future<Map<String, dynamic>> get(String path, {bool auth = true}) async {
    final response = await _client
        .get(
          Uri.parse('${AppConstants.baseUrl}$path'),
          headers: await _headers(auth: auth),
        )
        .timeout(_timeout);
    return _handle(response);
  }

  static Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    bool auth = true,
  }) async {
    final response = await _client
        .post(
          Uri.parse('${AppConstants.baseUrl}$path'),
          headers: await _headers(auth: auth),
          body: jsonEncode(body),
        )
        .timeout(_timeout);
    return _handle(response);
  }

  static Future<Map<String, dynamic>> put(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await _client
        .put(
          Uri.parse('${AppConstants.baseUrl}$path'),
          headers: await _headers(),
          body: jsonEncode(body),
        )
        .timeout(_timeout);
    return _handle(response);
  }

  static Future<Map<String, dynamic>> patch(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await _client
        .patch(
          Uri.parse('${AppConstants.baseUrl}$path'),
          headers: await _headers(),
          body: jsonEncode(body),
        )
        .timeout(_timeout);
    return _handle(response);
  }

  static Future<Map<String, dynamic>> delete(String path) async {
    final response = await _client
        .delete(
          Uri.parse('${AppConstants.baseUrl}$path'),
          headers: await _headers(),
        )
        .timeout(_timeout);
    return _handle(response);
  }

  static Map<String, dynamic> _handle(http.Response response) {
    try {
      // Detect HTML response (Render 503 / nginx error pages)
      final body = response.body.trim();
      if (body.startsWith('<') || body.isEmpty) {
        throw ApiException(
          'Server is unavailable (${response.statusCode}). '
          'It may be starting up — please wait 30 seconds and try again.',
          response.statusCode,
        );
      }
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return data;
      }
      if (response.statusCode == 401) {
        clearToken();
        if (onUnauthorized != null) {
          onUnauthorized!();
        }
      }
      throw ApiException(
        data['message'] ?? 'Request failed',
        response.statusCode,
      );
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('Network error: ${e.toString()}', 0);
    }
  }
}

class ApiException implements Exception {
  final String message;
  final int statusCode;
  ApiException(this.message, this.statusCode);

  @override
  String toString() => 'ApiException($statusCode): $message';
}
