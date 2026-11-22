import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/request_model.dart';
import '../core/theme.dart';

class RequestDetailScreen extends StatelessWidget {
  final RequestModel request;

  const RequestDetailScreen({super.key, required this.request});

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Completed':
        return AppTheme.success;
      case 'In Progress':
        return AppTheme.info;
      case 'Assigned':
        return AppTheme.accent;
      default:
        return AppTheme.warning;
    }
  }

  Color _getUrgencyColor(String urgency) {
    switch (urgency.toLowerCase()) {
      case 'critical':
        return Colors.red.shade900;
      case 'high':
        return Colors.red.shade600;
      case 'medium':
        return Colors.orange.shade700;
      default:
        return Colors.green.shade700;
    }
  }

  IconData _getNeedIcon(String type) {
    switch (type.toLowerCase()) {
      case 'food':
        return Icons.restaurant_rounded;
      case 'water':
        return Icons.water_drop_rounded;
      case 'medical':
        return Icons.medical_services_rounded;
      case 'shelter':
        return Icons.home_rounded;
      case 'rescue':
        return Icons.sos_rounded;
      case 'clothing':
        return Icons.checkroom_rounded;
      default:
        return Icons.help_outline_rounded;
    }
  }

  Future<void> _openMap() async {
    Uri mapUri;
    if (Platform.isAndroid) {
      mapUri = Uri.parse('geo:0,0?q=${request.latitude},${request.longitude}');
    } else if (Platform.isIOS) {
      mapUri = Uri.parse('https://maps.apple.com/?q=${request.latitude},${request.longitude}');
    } else {
      mapUri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${request.latitude},${request.longitude}',
      );
    }

    try {
      final launched = await launchUrl(mapUri, mode: LaunchMode.externalApplication);
      if (!launched) {
        // Fallback to universal maps link
        final webUri = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=${request.latitude},${request.longitude}',
        );
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      try {
        final webUri = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=${request.latitude},${request.longitude}',
        );
        await launchUrl(webUri);
      } catch (err) {
        debugPrint('Error launching map URL: $err');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = _getStatusColor(request.status);
    final urgencyColor = _getUrgencyColor(request.urgency);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Request Details',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Card
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? [const Color(0xFF1E2A3A), const Color(0xFF15202B)]
                      : [Colors.blue.shade50, Colors.white],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark ? Colors.white10 : Colors.blue.shade100,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: statusColor.withOpacity(0.12),
                    child: Icon(
                      _getNeedIcon(request.needType),
                      color: statusColor,
                      size: 36,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    request.needType.toUpperCase(),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Request ID: #${request.id}',
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: statusColor.withOpacity(0.3)),
                        ),
                        child: Text(
                          request.status.toUpperCase(),
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: urgencyColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: urgencyColor.withOpacity(0.3)),
                        ),
                        child: Text(
                          '${request.urgency.toUpperCase()} URGENCY',
                          style: TextStyle(
                            color: urgencyColor,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Details Section
            Text(
              'Information',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.people_alt_rounded, color: Colors.blue),
                      title: const Text('People Affected'),
                      trailing: Text(
                        '${request.peopleCount} ${request.peopleCount == 1 ? "person" : "people"}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.calendar_today_rounded, color: Colors.blue),
                      title: const Text('Submitted On'),
                      trailing: Text(
                        DateFormat('dd MMM yyyy, hh:mm a').format(request.createdAt),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    if (request.disasterName != null) ...[
                      ListTile(
                        leading: const Icon(Icons.warning_amber_rounded, color: Colors.red),
                        title: const Text('Linked Disaster'),
                        trailing: Text(
                          request.disasterName!,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                    ],
                    ListTile(
                      leading: const Icon(Icons.location_on_rounded, color: Colors.blue),
                      title: const Text('GPS Coordinates'),
                      trailing: Text(
                        '${request.latitude.toStringAsFixed(4)}, ${request.longitude.toStringAsFixed(4)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Situation Description
            Text(
              'Situation Description',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  request.description.trim().isEmpty
                      ? 'No situational description provided by the citizen.'
                      : request.description,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Map Actions
            ElevatedButton.icon(
              onPressed: _openMap,
              icon: const Icon(Icons.map_rounded, color: Colors.white),
              label: const Text(
                'Open Request in Maps',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
