import 'package:flutter/material.dart';
import '../models/disaster_model.dart';
import '../services/api_service.dart';
import '../services/socket_service.dart';

class DisasterProvider extends ChangeNotifier {
  List<DisasterModel> _disasters = [];
  Map<String, dynamic>? _stats;
  bool _isLoading = false;
  final Map<int, Map<String, dynamic>> _otherUsers =
      {}; // userId -> user info with location
  String? _error;

  List<DisasterModel> get disasters => _disasters;
  List<DisasterModel> get activeDisasters =>
      _disasters.where((d) => d.isActive).toList();
  List<Map<String, dynamic>> get otherUsers => _otherUsers.values.toList();
  Map<String, dynamic>? get stats => _stats;
  bool get isLoading => _isLoading;
  String? get error => _error;

  void listenToSocket() {
    SocketService.on('disaster_created', (data) {
      final disaster = DisasterModel.fromJson(data['disaster']);
      _disasters.insert(0, disaster);
      notifyListeners();
    });
    SocketService.on('disaster_updated', (data) {
      final updated = DisasterModel.fromJson(data['disaster']);
      final idx = _disasters.indexWhere((d) => d.id == updated.id);
      if (idx >= 0) _disasters[idx] = updated;
      notifyListeners();
    });
    SocketService.on('user_location_updated', (data) {
      final userId = data['userId'] as int;
      _otherUsers[userId] = data;
      notifyListeners();
    });
    SocketService.on('user_location_removed', (data) {
      final userId = data['userId'] as int;
      _otherUsers.remove(userId);
      notifyListeners();
    });
  }

  Future<void> fetchDisasters({String? status}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final query = status != null ? '?status=$status' : '';
      final response = await ApiService.get('/disasters$query');
      _disasters = (response['disasters'] as List)
          .map((d) => DisasterModel.fromJson(d))
          .toList();
    } on ApiException catch (e) {
      _error = e.message;
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<void> fetchStats() async {
    try {
      final response = await ApiService.get('/disasters/stats');
      _stats = response['stats'];
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> createDisaster(Map<String, dynamic> data) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await ApiService.post('/disasters', data);
      await fetchDisasters();
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateStatus(int id, String status) async {
    try {
      await ApiService.patch('/disasters/$id/status', {'status': status});
      return true;
    } catch (_) {
      return false;
    }
  }

  void stopListening() {
    SocketService.off('disaster_created');
    SocketService.off('disaster_updated');
    SocketService.off('user_location_updated');
    SocketService.off('user_location_removed');
  }
}
