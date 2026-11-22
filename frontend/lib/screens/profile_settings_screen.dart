import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../models/user_model.dart';
import '../core/theme.dart';

class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;

  late TextEditingController _nameCtrl;
  late TextEditingController _ageCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _emergencyCtrl;
  late TextEditingController _cityCtrl;
  late TextEditingController _medicalDescCtrl;

  late String _bloodGroup;
  late String _fitnessLevel;
  late bool _liftHeavy;
  late bool _firstAid;
  late bool _available;
  late bool _hasMedical;

  final List<String> _bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];
  final List<String> _fitnessLevels = ['Low', 'Medium', 'High'];

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().user!;
    _nameCtrl = TextEditingController(text: user.name);
    _ageCtrl = TextEditingController(text: user.age?.toString() ?? '');
    _phoneCtrl = TextEditingController(text: user.phone ?? '');
    _emergencyCtrl = TextEditingController(text: user.emergencyContact ?? '');
    _cityCtrl = TextEditingController(text: user.city ?? '');
    _medicalDescCtrl = TextEditingController(text: user.medicalDescription ?? '');
    _bloodGroup = user.bloodGroup ?? 'O+';
    _fitnessLevel = user.fitnessLevel ?? 'Medium';
    _liftHeavy = user.canLiftHeavy;
    _firstAid = user.isFirstAidTrained;
    _available = user.availableEmergency;
    _hasMedical = user.medicalConditions;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _phoneCtrl.dispose();
    _emergencyCtrl.dispose();
    _cityCtrl.dispose();
    _medicalDescCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      final data = {
        'name': _nameCtrl.text,
        'age': int.tryParse(_ageCtrl.text),
        'phone': _phoneCtrl.text,
        'emergency_contact': _emergencyCtrl.text,
        'city': _cityCtrl.text,
        'blood_group': _bloodGroup,
        'fitness_level': _fitnessLevel,
        'can_lift_heavy': _liftHeavy,
        'is_first_aid_trained': _firstAid,
        'available_emergency': _available,
        'medical_conditions': _hasMedical,
        'medical_description': _medicalDescCtrl.text,
      };

      final resp = await ApiService.patch('/volunteers/profile', data);

      if (mounted) {
        final auth = context.read<AuthProvider>();
        auth.setUser(UserModel.fromJson(resp['user']));

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile updated successfully'),
            backgroundColor: AppTheme.success,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: AppTheme.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile Settings'),
        actions: [
          if (!_loading)
            IconButton(icon: const Icon(Icons.check), onPressed: _save),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildSectionHeader('Basic Information'),
              _buildTextField(_nameCtrl, 'Full Name', Icons.person_outline),
              _buildTextField(
                _ageCtrl,
                'Age',
                Icons.cake_outlined,
                keyboardType: TextInputType.number,
              ),
              _buildTextField(
                _phoneCtrl,
                'Phone Number',
                Icons.phone_outlined,
                keyboardType: TextInputType.phone,
              ),
              _buildTextField(
                _emergencyCtrl,
                'Emergency Contact',
                Icons.contact_emergency_outlined,
              ),
              _buildTextField(
                _cityCtrl,
                'City / Location',
                Icons.location_on_outlined,
              ),

              const SizedBox(height: 20),
              _buildSectionHeader('Capability & Health'),

              const Text(
                'Blood Group',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _bloodGroup,
                decoration: InputDecoration(
                  prefixIcon: const Icon(
                    Icons.bloodtype_outlined,
                    color: Colors.red,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                items: _bloodGroups
                    .map((bg) => DropdownMenuItem(value: bg, child: Text(bg)))
                    .toList(),
                onChanged: (v) => setState(() => _bloodGroup = v!),
              ),

              const SizedBox(height: 16),
              const Text(
                'Fitness Level',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Row(
                children: _fitnessLevels
                    .map(
                      (level) => Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            label: Text(level),
                            selected: _fitnessLevel == level,
                            onSelected: (val) =>
                                setState(() => _fitnessLevel = level),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),

              const SizedBox(height: 16),
              _buildSwitchTile(
                'Can lift heavy items',
                _liftHeavy,
                (v) => setState(() => _liftHeavy = v),
              ),
              _buildSwitchTile(
                'First Aid Trained',
                _firstAid,
                (v) => setState(() => _firstAid = v),
              ),
              _buildSwitchTile(
                'Available in Emergency',
                _available,
                (v) => setState(() => _available = v),
              ),
              _buildSwitchTile(
                'Medical Conditions',
                _hasMedical,
                (v) => setState(() => _hasMedical = v),
              ),

              if (_hasMedical)
                _buildTextField(
                  _medicalDescCtrl,
                  'Describe conditions',
                  Icons.description_outlined,
                  maxLines: 2,
                ),

              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: _loading ? null : _save,
                child: _loading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Save Changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppTheme.primary,
          ),
        ),
        const Divider(),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildTextField(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: ctrl,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
        validator: (v) => v!.isEmpty ? 'Required' : null,
      ),
    );
  }

  Widget _buildSwitchTile(String title, bool value, Function(bool) onChanged) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontSize: 14)),
      value: value,
      onChanged: onChanged,
    );
  }
}
