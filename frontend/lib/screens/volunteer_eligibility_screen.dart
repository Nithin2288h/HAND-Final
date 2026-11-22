import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../models/user_model.dart';
import '../core/theme.dart';
import 'dashboard/volunteer_dashboard.dart';

class VolunteerEligibilityScreen extends StatefulWidget {
  const VolunteerEligibilityScreen({super.key});

  @override
  State<VolunteerEligibilityScreen> createState() =>
      _VolunteerEligibilityScreenState();
}

class _VolunteerEligibilityScreenState
    extends State<VolunteerEligibilityScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;

  late TextEditingController _nameCtrl;
  late TextEditingController _ageCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _emergencyCtrl;
  late TextEditingController _cityCtrl;
  late TextEditingController _medicalDescCtrl;

  String _bloodGroup = 'O+';
  String _fitnessLevel = 'Medium';
  bool _liftHeavy = false;
  bool _firstAid = false;
  bool _available = true;
  bool _hasMedical = false;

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
    final user = context.read<AuthProvider>().user;
    _nameCtrl = TextEditingController(text: user?.name ?? '');
    _ageCtrl = TextEditingController(text: user?.age?.toString() ?? '');
    _phoneCtrl = TextEditingController(text: user?.phone ?? '');
    _emergencyCtrl = TextEditingController(text: user?.emergencyContact ?? '');
    _cityCtrl = TextEditingController(text: user?.city ?? '');
    _medicalDescCtrl = TextEditingController(text: user?.medicalDescription ?? '');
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

  Future<void> _submit() async {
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
        final newUser = UserModel.fromJson(resp['user']);
        auth.setUser(newUser);

        final String status = resp['status']?.toString() ?? newUser.eligibilityStatus ?? 'Eligible';
        final String message = resp['message']?.toString() ?? 'Volunteer profile updated';

        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: Text(
              status == 'Ineligible' ? 'Notice' : 'Registration Complete',
            ),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context); // Close dialog
                  // Refresh user data is usually done by fetching profile again
                  // We'll redirect to dashboard (or keep blocked if ineligible)
                  if (status == 'Ineligible') {
                    // Stay on screen or logout?
                    // The prompt says "Disable dashboard access".
                    // For now, let's just go to dashboard and let the dashboard handle the block.
                  }
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                      builder: (_) => const VolunteerDashboard(),
                    ),
                    (route) => false,
                  );
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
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
        title: const Text('Eligibility Verification'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Volunteer Capability Test',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Please complete this form to verify your eligibility for disaster response field operations.',
                style: TextStyle(color: Colors.grey),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),

              _buildSectionHeader('Personal Details'),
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

              const SizedBox(height: 24),
              _buildSectionHeader('Health & Physical Info'),

              const Text(
                'Blood Group',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _bloodGroup,
                decoration: InputDecoration(
                  prefixIcon: const Icon(
                    Icons.bloodtype_outlined,
                    color: Colors.red,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                items: _bloodGroups
                    .map((bg) => DropdownMenuItem(value: bg, child: Text(bg)))
                    .toList(),
                onChanged: (v) => setState(() => _bloodGroup = v!),
              ),

              const SizedBox(height: 20),
              const Text(
                'Physical Fitness Level',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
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
                            selectedColor: AppTheme.primary.withOpacity(0.2),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),

              const SizedBox(height: 24),
              _buildSectionHeader('Capability Questions'),

              _buildSwitchTile(
                'Can you lift heavy items?',
                _liftHeavy,
                (v) => setState(() => _liftHeavy = v),
              ),
              _buildSwitchTile(
                'Are you trained in first aid?',
                _firstAid,
                (v) => setState(() => _firstAid = v),
              ),
              _buildSwitchTile(
                'Available during emergencies?',
                _available,
                (v) => setState(() => _available = v),
              ),
              _buildSwitchTile(
                'Do you have medical conditions?',
                _hasMedical,
                (v) => setState(() => _hasMedical = v),
              ),

              if (_hasMedical)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _buildTextField(
                    _medicalDescCtrl,
                    'Describe your medical conditions',
                    Icons.description_outlined,
                    maxLines: 2,
                  ),
                ),

              const SizedBox(height: 40),
              ElevatedButton(
                onPressed: _loading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _loading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Verify Eligibility',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
              const SizedBox(height: 48),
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
          title.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
            letterSpacing: 1.2,
          ),
        ),
        const Divider(height: 16),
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
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: ctrl,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        validator: (v) => v == null || v.isEmpty ? 'Field required' : null,
      ),
    );
  }

  Widget _buildSwitchTile(String title, bool value, Function(bool) onChanged) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontSize: 14)),
      value: value,
      onChanged: onChanged,
      activeColor: AppTheme.primary,
    );
  }
}
