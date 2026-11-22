class NotificationModel {
  final int id;
  final int userId;
  final int? disasterId;
  final String type;
  final String message;
  final bool readStatus;
  final String? disasterName;
  final String? disasterType;
  final String? severity;
  final DateTime createdAt;

  NotificationModel({
    required this.id,
    required this.userId,
    this.disasterId,
    required this.type,
    required this.message,
    required this.readStatus,
    this.disasterName,
    this.disasterType,
    this.severity,
    required this.createdAt,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) =>
      NotificationModel(
        id: json['id'],
        userId: json['user_id'],
        disasterId: json['disaster_id'],
        type: json['type'] ?? 'disaster_alert',
        message: json['message'],
        readStatus: json['read_status'] == 1 || json['read_status'] == true,
        disasterName: json['disaster_name'],
        disasterType: json['disaster_type'],
        severity: json['severity'],
        createdAt:
            DateTime.tryParse(
              json['created_at']?.toString().replaceAll(' ', 'T') ?? '',
            ) ??
            DateTime.now(),
      );
}
