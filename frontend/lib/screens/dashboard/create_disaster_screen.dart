import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/disaster_provider.dart';
import '../../core/theme.dart';

class CreateDisasterScreen extends StatefulWidget {
  const CreateDisasterScreen({super.key});

  @override
  State<CreateDisasterScreen> createState() => _CreateDisasterScreenState();
}

class _CreateDisasterScreenState extends State<CreateDisasterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _latCtrl = TextEditingController(text: '13.0827');
  final _lngCtrl = TextEditingController(text: '80.2707');
  final _radiusCtrl = TextEditingController(text: '100');

  String _type = 'Cyclone';
  String _severity = 'High';

  final List<String> _types = [
    'Flood',
    'Earthquake',
    'Cyclone',
    'Fire',
    'Tsunami',
    'Landslide',
    'Drought',
    'Other',
  ];
  final List<String> _severities = ['Low', 'Medium', 'High', 'Critical'];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _radiusCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final dp = context.read<DisasterProvider>();
    final success = await dp.createDisaster({
      'name': _nameCtrl.text.trim(),
      'type': _type,
      'severity': _severity,
      'description': _descCtrl.text.trim(),
      'latitude': double.parse(_latCtrl.text),
      'longitude': double.parse(_lngCtrl.text),
      'radius_km': int.parse(_radiusCtrl.text),
    });

    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Disaster created & geo-notifications sent!'),
          backgroundColor: AppTheme.success,
        ),
      );
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(dp.error ?? 'Failed to create disaster'),
          backgroundColor: AppTheme.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dp = context.watch<DisasterProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Create Disaster Event')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Warning Banner
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.danger.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.danger.withOpacity(0.3)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: AppTheme.danger),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Creating a disaster will automatically notify all users within the specified radius via real-time alert.',
                        style: TextStyle(color: AppTheme.danger, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Disaster Name',
                  prefixIcon: Icon(Icons.title_rounded),
                ),
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _type,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: _types
                          .map(
                            (t) => DropdownMenuItem(value: t, child: Text(t)),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _type = v!),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _severity,
                      decoration: const InputDecoration(labelText: 'Severity'),
                      items: _severities
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppTheme.severityColor(s),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(s),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _severity = v!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: _descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  prefixIcon: Icon(Icons.description_rounded),
                ),
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _latCtrl,
                      decoration: const InputDecoration(labelText: 'Latitude'),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _lngCtrl,
                      decoration: const InputDecoration(labelText: 'Longitude'),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              TextFormField(
                controller: _radiusCtrl,
                decoration: const InputDecoration(
                  labelText: 'Radius (km)',
                  prefixIcon: Icon(Icons.radar_rounded),
                  suffixText: 'km',
                ),
                keyboardType: TextInputType.number,
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 28),

              // Preset locations
              Text(
                'Quick Preset Locations:',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: Colors.grey),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: const Text('Chennai'),
                    onPressed: () {
                      _latCtrl.text = '13.0827';
                      _lngCtrl.text = '80.2707';
                    },
                  ),
                  ActionChip(
                    label: const Text('Mumbai'),
                    onPressed: () {
                      _latCtrl.text = '19.0760';
                      _lngCtrl.text = '72.8777';
                    },
                  ),
                  ActionChip(
                    label: const Text('Delhi'),
                    onPressed: () {
                      _latCtrl.text = '28.6139';
                      _lngCtrl.text = '77.2090';
                    },
                  ),
                  ActionChip(
                    label: const Text('Kolkata'),
                    onPressed: () {
                      _latCtrl.text = '22.5726';
                      _lngCtrl.text = '88.3639';
                    },
                  ),
                ],
              ),
              const SizedBox(height: 24),

              ElevatedButton.icon(
                onPressed: dp.isLoading ? null : _submit,
                icon: dp.isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.emergency_share_rounded),
                label: Text(
                  dp.isLoading
                      ? 'Creating & Notifying...'
                      : 'Create Disaster & Send Alerts',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.danger,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
