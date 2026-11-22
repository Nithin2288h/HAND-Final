import 'package:flutter/material.dart';
import '../models/message_model.dart';
import '../services/api_service.dart';
import '../services/socket_service.dart';

class ChatProvider extends ChangeNotifier {
  List<MessageModel> _messages = [];
  bool _isLoading = false;
  String _currentRoom = 'global';

  List<MessageModel> get messages => _messages;
  bool get isLoading => _isLoading;
  String get currentRoom => _currentRoom;

  void listenToMessages({String room = 'global'}) {
    _currentRoom = room;
    // Unregister any previous listener before adding a new one
    SocketService.off('new_message');

    SocketService.on('new_message', (data) {
      if (data == null) return;
      try {
        final Map<String, dynamic> map = data is Map<String, dynamic>
            ? data
            : Map<String, dynamic>.from(data as Map);

        final msgRoom = map['room']?.toString() ?? 'global';
        if (msgRoom == _currentRoom) {
          final message = MessageModel.fromJson(map);
          _addOrUpdateMessage(message);
        }
      } catch (e) {
        debugPrint('[ChatProvider] Error handling new_message event: $e');
      }
    });
  }

  void _addOrUpdateMessage(MessageModel message) {
    int existingIndex = -1;

    // 1. Primary deduplication by unique ID (if valid)
    if (message.id > 0) {
      existingIndex = _messages.indexWhere((m) => m.id == message.id);
    }

    // 2. Secondary deduplication by (senderId + message text + close timestamp window)
    if (existingIndex < 0) {
      existingIndex = _messages.indexWhere((m) =>
          m.senderId == message.senderId &&
          m.message == message.message &&
          (m.id == message.id ||
              m.createdAt.difference(message.createdAt).inSeconds.abs() <= 5));
    }

    if (existingIndex >= 0) {
      // Already present in list — update to ensure latest data without duplicating
      _messages[existingIndex] = message;
    } else {
      _messages.add(message);
      _messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
    notifyListeners();
  }

  Future<void> fetchMessages({String room = 'global'}) async {
    _currentRoom = room;
    _isLoading = true;
    notifyListeners();

    try {
      final response = await ApiService.get('/messages?room=$room');
      if (response['success'] == true && response['messages'] != null) {
        final list = (response['messages'] as List)
            .map((m) => MessageModel.fromJson(
                m is Map<String, dynamic> ? m : Map<String, dynamic>.from(m as Map)))
            .toList();

        // Deduplicate fetched list by ID and composite key
        final List<MessageModel> deduplicated = [];
        for (var m in list) {
          final alreadyExists = deduplicated.any((existing) =>
              (m.id > 0 && existing.id == m.id) ||
              (existing.senderId == m.senderId &&
                  existing.message == m.message &&
                  existing.createdAt.difference(m.createdAt).inSeconds.abs() <= 2));
          if (!alreadyExists) {
            deduplicated.add(m);
          }
        }
        deduplicated.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        _messages = deduplicated;
      }
    } catch (e) {
      debugPrint('[ChatProvider] Fetch messages error: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> sendMessage(String text, {String room = 'global'}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    try {
      final response = await ApiService.post('/messages', {
        'message': trimmed,
        'room': room,
      });

      if (response['success'] == true && response['message'] != null) {
        final Map<String, dynamic> msgMap = response['message'] is Map<String, dynamic>
            ? response['message']
            : Map<String, dynamic>.from(response['message'] as Map);
        final message = MessageModel.fromJson(msgMap);
        // Immediately add confirmed message to local list for instant UI update
        _addOrUpdateMessage(message);
        return true;
      }
    } catch (e) {
      debugPrint('[ChatProvider] Send message error: $e');
    }
    return false;
  }

  void stopListening() {
    SocketService.off('new_message');
  }

  void clearMessages() {
    _messages = [];
    notifyListeners();
  }
}
