class DisasterModel {
  final int id;
  final String name;
  final String type;
  final String severity;
  final String description;
  final double latitude;
  final double longitude;
  final int radiusKm;
  final String status;
  final int? createdBy;
  final String? createdByName;
  final DateTime createdAt;

  DisasterModel({
    required this.id,
    required this.name,
    required this.type,
    required this.severity,
    required this.description,
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
    required this.status,
    this.createdBy,
    this.createdByName,
    required this.createdAt,
  });

  factory DisasterModel.fromJson(Map<String, dynamic> json) => DisasterModel(
    id: json['id'] is int
        ? json['id']
        : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
    name: json['name']?.toString() ?? 'Disaster Alert',
    type: json['type']?.toString() ?? 'Alert',
    severity: json['severity']?.toString() ?? 'Medium',
    description: json['description']?.toString() ?? '',
    latitude: double.tryParse(json['latitude']?.toString() ?? '0.0') ?? 0.0,
    longitude: double.tryParse(json['longitude']?.toString() ?? '0.0') ?? 0.0,
    radiusKm:
        (json['radius_km'] as num?)?.toInt() ??
        int.tryParse(json['radius_km']?.toString() ?? '50') ??
        50,
    status: json['status']?.toString() ?? 'Active',
    createdBy:
        (json['created_by'] as num?)?.toInt() ??
        int.tryParse(json['created_by']?.toString() ?? '0') ??
        0,
    createdByName: json['created_by_name']?.toString(),
    createdAt:
        DateTime.tryParse(
          json['created_at']?.toString().replaceAll(' ', 'T') ?? '',
        ) ??
        DateTime.now(),
  );

  bool get isActive => status.trim().toLowerCase() == 'active';
}
