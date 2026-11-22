class ResourceModel {
  final int id;
  final int ngoId;
  final String type;
  final String name;
  final int quantity;
  final String unit;
  final double? latitude;
  final double? longitude;
  final String status;
  final String? ngoName;
  final DateTime createdAt;

  ResourceModel({
    required this.id,
    required this.ngoId,
    required this.type,
    required this.name,
    required this.quantity,
    required this.unit,
    this.latitude,
    this.longitude,
    required this.status,
    this.ngoName,
    required this.createdAt,
  });

  factory ResourceModel.fromJson(Map<String, dynamic> json) => ResourceModel(
    id: json['id'],
    ngoId: json['ngo_id'],
    type: json['type'],
    name: json['name'],
    quantity: json['quantity'],
    unit: json['unit'] ?? 'units',
    latitude: json['latitude'] != null
        ? double.tryParse(json['latitude'].toString())
        : null,
    longitude: json['longitude'] != null
        ? double.tryParse(json['longitude'].toString())
        : null,
    status: json['status'],
    ngoName: json['ngo_name'],
    createdAt:
        DateTime.tryParse(
          json['created_at']?.toString().replaceAll(' ', 'T') ?? '',
        ) ??
        DateTime.now(),
  );
}
