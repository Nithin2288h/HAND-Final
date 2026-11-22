import 'package:flutter/material.dart';
import '../core/theme.dart';

class SystemStatusCard extends StatelessWidget {
  final bool backendConnected;
  final bool locationActive;
  final bool alertEngineRunning;

  const SystemStatusCard({
    super.key,
    required this.backendConnected,
    required this.locationActive,
    required this.alertEngineRunning,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _buildStatusRow('Backend Service', backendConnected),
            const Divider(height: 16),
            _buildStatusRow('Location Tracking', locationActive),
            const Divider(height: 16),
            _buildStatusRow('Alert Engine', alertEngineRunning),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusRow(String label, bool isActive) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
        Row(
          children: [
            Text(
              isActive ? 'Active' : 'Disconnected',
              style: TextStyle(
                fontSize: 12,
                color: isActive ? AppTheme.success : AppTheme.danger,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isActive ? AppTheme.success : AppTheme.danger,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
