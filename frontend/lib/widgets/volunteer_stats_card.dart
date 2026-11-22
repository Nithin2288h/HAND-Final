import 'package:flutter/material.dart';
import '../core/theme.dart';

class VolunteerStatsCard extends StatelessWidget {
  final int tasksCompleted;
  final int peopleHelped;
  final double hoursVolunteered;

  const VolunteerStatsCard({
    super.key,
    required this.tasksCompleted,
    required this.peopleHelped,
    required this.hoursVolunteered,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Performance Summary',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem(
                  'Tasks',
                  tasksCompleted.toString(),
                  Icons.assignment_turned_in_outlined,
                ),
                _buildStatItem(
                  'Helped',
                  peopleHelped.toString(),
                  Icons.people_outline,
                ),
                _buildStatItem(
                  'Hours',
                  hoursVolunteered.toStringAsFixed(1),
                  Icons.timer_outlined,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, String value, IconData icon) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppTheme.primary.withOpacity(0.08),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: AppTheme.primary, size: 24),
        ),
        const SizedBox(height: 12),
        Text(
          value,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
      ],
    );
  }
}
