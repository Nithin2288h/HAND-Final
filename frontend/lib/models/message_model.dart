class MessageModel {
  final int id;
  final int senderId;
  final String senderName;
  final String senderRole;
  final String message;
  final String room;
  final DateTime createdAt;

  MessageModel({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.message,
    required this.room,
    required this.createdAt,
  });

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    final rawDate = json['created_at'] ?? json['createdAt'];
    DateTime parsedDate = DateTime.now();
    if (rawDate != null) {
      parsedDate = DateTime.tryParse(rawDate.toString()) ?? DateTime.now();
    }

    int parseId(dynamic val) {
      if (val == null) return 0;
      if (val is num) return val.toInt();
      return int.tryParse(val.toString().split('.').first) ?? 0;
    }

    return MessageModel(
      id: parseId(json['id']),
      senderId: parseId(json['sender_id'] ?? json['senderId']),
      senderName: json['sender_name']?.toString() ?? json['senderName']?.toString() ?? 'Unknown',
      senderRole: json['sender_role']?.toString() ?? json['senderRole']?.toString() ?? 'user',
      message: json['message']?.toString() ?? '',
      room: json['room']?.toString() ?? 'global',
      createdAt: parsedDate,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sender_id': senderId,
      'sender_name': senderName,
      'sender_role': senderRole,
      'message': message,
      'room': room,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
