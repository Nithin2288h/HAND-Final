import 'package:flutter/material.dart';
import '../core/theme.dart';

class SafetyStatusCard extends StatelessWidget {
  final String riskLevel;
  final int nearbyVolunteers;
  final int nearbyNGOs;
  final int activeAlerts;
  final String lastUpdated;
  final VoidCallback? onTap;
  final void Function(int initialIndex)? onStatTap;

  const SafetyStatusCard({
    super.key,
    required this.riskLevel,
    required this.nearbyVolunteers,
    required this.nearbyNGOs,
    required this.activeAlerts,
    required this.lastUpdated,
    this.onTap,
    this.onStatTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Safety Status',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _getRiskColor().withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _getRiskColor()),
                    ),
                    child: Text(
                      riskLevel,
                      style: TextStyle(
                        color: _getRiskColor(),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildStat(
                    'Volunteers',
                    nearbyVolunteers.toString(),
                    Icons.people_outline,
                    0,
                  ),
                  _buildStat(
                    'NGOs',
                    nearbyNGOs.toString(),
                    Icons.business_outlined,
                    1,
                  ),
                  _buildStat(
                    'Active Alerts',
                    activeAlerts.toString(),
                    Icons.warning_amber_rounded,
                    2,
                  ),
                ],
              ),
              const Divider(height: 28),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.access_time, size: 14, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text(
                        'Updated: $lastUpdated',
                        style: const TextStyle(color: Colors.grey, fontSize: 11),
                      ),
                    ],
                  ),
                  if (onTap != null || onStatTap != null)
                    Row(
                      children: [
                        Icon(Icons.touch_app_rounded, size: 14, color: AppTheme.primary),
                        const SizedBox(width: 4),
                        Text(
                          'Tap for Directory ›',
                          style: TextStyle(
                            color: AppTheme.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getRiskColor() {
    switch (riskLevel.toLowerCase()) {
      case 'low':
        return AppTheme.success;
      case 'medium':
        return AppTheme.warning;
      case 'high':
        return AppTheme.danger;
      case 'critical':
        return AppTheme.severityCritical;
      default:
        return AppTheme.info;
    }
  }

  Widget _buildStat(String label, String value, IconData icon, int index) {
    return InkWell(
      onTap: () {
        if (onStatTap != null) {
          onStatTap!(index);
        } else if (onTap != null) {
          onTap!();
        }
      },
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          children: [
            Icon(icon, color: AppTheme.primary, size: 24),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
