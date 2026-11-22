import 'package:flutter/material.dart';
import '../services/socket_service.dart';
import 'package:latlong2/latlong.dart';

class EmergencyAlert {
  final int requestId;
  final int? citizenId;
  final String citizenName;
  final String? citizenPhone;
  final LatLng location;
  final String alertType;
  final String message;
  final DateTime timestamp;
  final String? urgency;
  final int? peopleCount;
  final String type; // 'SOS_ALERT' or 'AID_REQUEST'

  EmergencyAlert({
    required this.requestId,
    this.citizenId,
    required this.citizenName,
    this.citizenPhone,
    required this.location,
    required this.alertType,
    required this.message,
    required this.timestamp,
    this.urgency,
    this.peopleCount,
    this.type = 'SOS_ALERT',
  });

  factory EmergencyAlert.fromJson(Map<String, dynamic> json) {
    return EmergencyAlert(
      requestId: json['requestId'] is int
          ? json['requestId']
          : int.tryParse(json['requestId']?.toString() ?? '0') ?? 0,
      citizenId: json['citizenId'] is int
          ? json['citizenId']
          : int.tryParse(json['citizenId']?.toString() ?? json['citizen_id']?.toString() ?? ''),
      citizenName: json['citizenName'] ?? json['citizen_name'] ?? 'Citizen',
      citizenPhone: json['citizenPhone'] ?? json['citizen_phone'],
      location: LatLng(
        double.tryParse(json['latitude']?.toString() ?? '0') ?? 0.0,
        double.tryParse(json['longitude']?.toString() ?? '0') ?? 0.0,
      ),
      alertType: json['alert_type'] ?? json['alertType'] ?? json['need_type'] ?? 'Emergency',
      message: json['message'] ?? json['description'] ?? '',
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
      urgency: json['urgency'],
      peopleCount: json['people_count'] is int
          ? json['people_count']
          : int.tryParse(json['people_count']?.toString() ?? '1'),
      type: json['type'] ?? 'SOS_ALERT',
    );
  }
}

class EmergencyProvider extends ChangeNotifier {
  EmergencyAlert? _activeAlert;
  final List<EmergencyAlert> _history = [];
  int? _currentUserId;
  String? _currentUserRole;

  EmergencyAlert? get activeAlert => _activeAlert;
  List<EmergencyAlert> get history => _history;

  void updateUserContext({int? userId, String? role}) {
    _currentUserId = userId;
    _currentUserRole = role;
  }

  void listenToSosAlerts() {
    void handleIncoming(dynamic data) {
      if (data == null) return;
      try {
        final Map<String, dynamic> map = data is Map<String, dynamic>
            ? data
            : Map<String, dynamic>.from(data as Map);
        final alert = EmergencyAlert.fromJson(map);

        // Strictly ignore alerts if the current user is a citizen
        if (_currentUserRole == 'citizen') {
          debugPrint('[EmergencyProvider] Ignored alert: user is citizen');
          return;
        }

        // Strictly ignore alert if the current user is the requester themselves
        if (_currentUserId != null && alert.citizenId != null && _currentUserId == alert.citizenId) {
          debugPrint('[EmergencyProvider] Ignored alert: user is the sender');
          return;
        }

        _activeAlert = alert;
        _history.removeWhere((h) => h.requestId == alert.requestId);
        _history.insert(0, alert);
        notifyListeners();

        // Auto-clear alert popup after 3 minutes if not dismissed
        Future.delayed(const Duration(minutes: 3), () {
          if (_activeAlert == alert) {
            _activeAlert = null;
            notifyListeners();
          }
        });
      } catch (e) {
        debugPrint('[EmergencyProvider] Error parsing alert: $e');
      }
    }

    SocketService.on('sos_alert', handleIncoming);
    SocketService.on('citizen_request', handleIncoming);
    SocketService.on('request_created', (data) {
      if (data is Map && data['request'] != null) {
        handleIncoming(data['request']);
      }
    });
  }

  void setActiveAlert(EmergencyAlert alert) {
    _activeAlert = alert;
    notifyListeners();
  }

  void dismissAlert() {
    _activeAlert = null;
    notifyListeners();
  }

  void stopListening() {
    SocketService.off('sos_alert');
    SocketService.off('citizen_request');
    SocketService.off('request_created');
  }
}
