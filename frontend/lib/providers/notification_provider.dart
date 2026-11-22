import 'package:flutter/material.dart';
import '../models/notification_model.dart';
import '../services/api_service.dart';
import '../services/socket_service.dart';
import '../services/fcm_service.dart';

class NotificationProvider extends ChangeNotifier {
  List<NotificationModel> _notifications = [];
  int _unreadCount = 0;
  bool _isLoading = false;

  List<NotificationModel> get notifications => _notifications;
  int get unreadCount => _unreadCount;
  bool get isLoading => _isLoading;

  void listenToSocket() {
    SocketService.on('notification', (data) {
      final notif = NotificationModel.fromJson(data['notification']);
      _notifications.insert(0, notif);
      _unreadCount++;
      notifyListeners();
      FcmService.showSystemNotification(
        title: '🚨 HAND Disaster Alert',
        body: notif.message,
        id: notif.id,
      );
    });
    SocketService.on('disaster_alert_broadcast', (_) {
      fetchNotifications();
    });
  }

  Future<void> fetchNotifications() async {
    _isLoading = true;
    notifyListeners();
    try {
      final response = await ApiService.get('/notifications');
      _notifications = (response['notifications'] as List)
          .map((n) => NotificationModel.fromJson(n))
          .toList();
      _unreadCount = response['unreadCount'] ?? 0;
    } catch (_) {}
    _isLoading = false;
    notifyListeners();
  }

  Future<void> markRead(int id) async {
    try {
      await ApiService.patch('/notifications/$id/read', {});
      final idx = _notifications.indexWhere((n) => n.id == id);
      if (idx >= 0 && !_notifications[idx].readStatus) {
        _notifications[idx] = NotificationModel.fromJson({
          'id': _notifications[idx].id,
          'user_id': _notifications[idx].userId,
          'disaster_id': _notifications[idx].disasterId,
          'type': _notifications[idx].type,
          'message': _notifications[idx].message,
          'read_status': true,
          'disaster_name': _notifications[idx].disasterName,
          'disaster_type': _notifications[idx].disasterType,
          'severity': _notifications[idx].severity,
          'created_at': _notifications[idx].createdAt.toIso8601String(),
        });
        if (_unreadCount > 0) _unreadCount--;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> markAllRead() async {
    try {
      await ApiService.patch('/notifications/read-all', {});
      _notifications = _notifications
          .map(
            (n) => NotificationModel.fromJson({
              'id': n.id,
              'user_id': n.userId,
              'disaster_id': n.disasterId,
              'type': n.type,
              'message': n.message,
              'read_status': true,
              'disaster_name': n.disasterName,
              'disaster_type': n.disasterType,
              'severity': n.severity,
              'created_at': n.createdAt.toIso8601String(),
            }),
          )
          .toList();
      _unreadCount = 0;
      notifyListeners();
    } catch (_) {}
  }

  void stopListening() {
    SocketService.off('notification');
    SocketService.off('disaster_alert_broadcast');
  }
}
