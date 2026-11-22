class RequestModel {
  final int id;
  final int citizenId;
  final int? disasterId;
  final String needType;
  final String description;
  final String urgency;
  final double latitude;
  final double longitude;
  final String status;
  final int peopleCount;
  final String? citizenName;
  final String? citizenPhone;
  final String? disasterName;
  final DateTime createdAt;

  RequestModel({
    required this.id,
    required this.citizenId,
    this.disasterId,
    required this.needType,
    required this.description,
    required this.urgency,
    required this.latitude,
    required this.longitude,
    required this.status,
    required this.peopleCount,
    this.citizenName,
    this.citizenPhone,
    this.disasterName,
    required this.createdAt,
  });

  factory RequestModel.fromJson(Map<String, dynamic> json) => RequestModel(
    id: json['id'] is int ? json['id'] : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
    citizenId: json['citizenId'] is int
        ? json['citizenId']
        : json['citizen_id'] is int
            ? json['citizen_id']
            : int.tryParse(json['citizen_id']?.toString() ?? json['citizenId']?.toString() ?? '0') ?? 0,
    disasterId: json['disasterId'] is int
        ? json['disasterId']
        : json['disaster_id'] is int
            ? json['disaster_id']
            : int.tryParse(json['disaster_id']?.toString() ?? json['disasterId']?.toString() ?? ''),
    needType: json['needType'] ?? json['need_type'] ?? 'Aid',
    description: json['description'] ?? '',
    urgency: json['urgency'] ?? 'Medium',
    latitude: double.parse(json['latitude']?.toString() ?? '0.0'),
    longitude: double.parse(json['longitude']?.toString() ?? '0.0'),
    status: json['status'] ?? 'Pending',
    peopleCount: json['peopleCount'] is int
        ? json['peopleCount']
        : json['people_count'] is int
            ? json['people_count']
            : int.tryParse(json['people_count']?.toString() ?? json['peopleCount']?.toString() ?? '1') ?? 1,
    citizenName: json['citizenName'] ?? json['citizen_name'] ?? 'Citizen',
    citizenPhone: json['citizenPhone'] ?? json['citizen_phone'],
    disasterName: json['disasterName'] ?? json['disaster_name'],
    createdAt:
        DateTime.tryParse(
          json['createdAt']?.toString().replaceAll(' ', 'T') ??
          json['created_at']?.toString().replaceAll(' ', 'T') ?? '',
        ) ??
        DateTime.now(),
  );
}
