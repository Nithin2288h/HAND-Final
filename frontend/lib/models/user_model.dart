class UserModel {
  final int id;
  final String name;
  final String email;
  final String role;
  final double? latitude;
  final double? longitude;
  final String? phone;
  final String? organization;
  final bool isAvailable;
  final int? age;
  final String? eligibilityStatus;
  final String? emergencyContact;
  final String? city;
  final String? bloodGroup;
  final String? fitnessLevel;
  final bool canLiftHeavy;
  final bool isFirstAidTrained;
  final bool availableEmergency;
  final bool medicalConditions;
  final String? medicalDescription;
  final bool hasCompletedTest;
  final DateTime createdAt;

  UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.latitude,
    this.longitude,
    this.phone,
    this.organization,
    this.isAvailable = true,
    this.age,
    this.eligibilityStatus,
    this.emergencyContact,
    this.city,
    this.bloodGroup,
    this.fitnessLevel,
    this.canLiftHeavy = false,
    this.isFirstAidTrained = false,
    this.availableEmergency = false,
    this.medicalConditions = false,
    this.medicalDescription,
    this.hasCompletedTest = false,
    required this.createdAt,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) => UserModel(
    id: json['id'] is int ? json['id'] : (int.tryParse(json['id']?.toString() ?? '') ?? 0),
    name: json['name']?.toString() ?? '',
    email: json['email']?.toString() ?? '',
    role: json['role']?.toString() ?? 'citizen',
    latitude: json['latitude'] != null
        ? double.tryParse(json['latitude'].toString())
        : null,
    longitude: json['longitude'] != null
        ? double.tryParse(json['longitude'].toString())
        : null,
    phone: json['phone']?.toString(),
    organization: json['organization']?.toString(),
    isAvailable: json['is_available'] == 1 || json['is_available'] == true,
    age: json['age'] is int ? json['age'] : (int.tryParse(json['age']?.toString() ?? '')),
    eligibilityStatus: json['eligibility_status']?.toString(),
    emergencyContact: json['emergency_contact']?.toString(),
    city: json['city']?.toString(),
    bloodGroup: json['blood_group']?.toString(),
    fitnessLevel: json['fitness_level']?.toString(),
    canLiftHeavy: json['can_lift_heavy'] == 1 || json['can_lift_heavy'] == true,
    isFirstAidTrained:
        json['is_first_aid_trained'] == 1 ||
        json['is_first_aid_trained'] == true,
    availableEmergency:
        json['available_emergency'] == 1 || json['available_emergency'] == true,
    medicalConditions:
        json['medical_conditions'] == 1 || json['medical_conditions'] == true,
    medicalDescription: json['medical_description']?.toString(),
    hasCompletedTest:
        json['has_completed_test'] == 1 || json['has_completed_test'] == true,
    createdAt:
        DateTime.tryParse(
          json['created_at']?.toString().replaceAll(' ', 'T') ?? '',
        ) ??
        DateTime.now(),
  );

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'role': role,
      'latitude': latitude,
      'longitude': longitude,
      'phone': phone,
      'organization': organization,
      'is_available': isAvailable,
      'age': age,
      'eligibility_status': eligibilityStatus,
      'emergency_contact': emergencyContact,
      'city': city,
      'blood_group': bloodGroup,
      'fitness_level': fitnessLevel,
      'can_lift_heavy': canLiftHeavy,
      'is_first_aid_trained': isFirstAidTrained,
      'available_emergency': availableEmergency,
      'medical_conditions': medicalConditions,
      'medical_description': medicalDescription,
      'has_completed_test': hasCompletedTest,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
