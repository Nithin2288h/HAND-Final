import 'package:flutter/material.dart';
import '../core/theme.dart';

class RecentAlertsCard extends StatelessWidget {
  final List<Map<String, dynamic>> alerts;
  final VoidCallback? onViewAll;
  final ValueChanged<Map<String, dynamic>>? onAlertTap;
  final String? emptyMessage;

  const RecentAlertsCard({
    super.key,
    required this.alerts,
    this.onViewAll,
    this.onAlertTap,
    this.emptyMessage,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Recent Alerts',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                if (onViewAll != null)
                  TextButton(
                    onPressed: onViewAll,
                    child: const Text('View All'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (alerts.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Column(
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 36,
                        color: AppTheme.success.withOpacity(0.7),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        emptyMessage ?? 'No disaster is currently active',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...alerts.map((alert) => _buildAlertItem(alert)),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertItem(Map<String, dynamic> alert) {
    final bool isActive = alert['status'] == 'Active';
    return InkWell(
      onTap: onAlertTap != null ? () => onAlertTap!(alert) : null,
      child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: (isActive ? AppTheme.danger : Colors.grey).withOpacity(
                0.1,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.notifications_active_outlined,
              color: isActive ? AppTheme.danger : Colors.grey,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert['name'],
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  alert['date'],
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: (isActive ? AppTheme.danger : AppTheme.success)
                  .withOpacity(0.1),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              alert['status'],
              style: TextStyle(
                color: isActive ? AppTheme.danger : AppTheme.success,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    ),);
  }
}
