import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/disaster_model.dart';

/// Displays a reusable modal bottom sheet with full disaster alert details.
void showDisasterDetailSheet(BuildContext context, DisasterModel disaster) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.severityColor(disaster.severity),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    disaster.severity,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Chip(
                  label: Text(disaster.status),
                  backgroundColor: disaster.isActive
                      ? Colors.green[50]
                      : Colors.grey[100],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              disaster.name,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              '${disaster.type}${disaster.radiusKm > 0 ? ' • Radius: ${disaster.radiusKm} km' : ''}',
              style: const TextStyle(color: Colors.grey),
            ),
            if (disaster.description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                disaster.description,
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(Icons.location_on, size: 16, color: Colors.grey),
                const SizedBox(width: 4),
                Text(
                  '${disaster.latitude.toStringAsFixed(4)}, ${disaster.longitude.toStringAsFixed(4)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: const Text('Dismiss'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

