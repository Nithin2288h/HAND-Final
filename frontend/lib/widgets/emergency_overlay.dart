import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../main.dart' show navigatorKey;
import '../providers/auth_provider.dart';
import '../providers/emergency_provider.dart';
import '../screens/citizen_request_map_screen.dart';

class EmergencyOverlay extends StatelessWidget {
  const EmergencyOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final emergency = context.watch<EmergencyProvider>();
    final alert = emergency.activeAlert;

    if (alert == null) return const SizedBox.shrink();

    // Never show emergency alert overlay to any citizen or the requester
    if (auth.role == 'citizen' || (auth.user != null && alert.citizenId != null && auth.user!.id == alert.citizenId)) {
      return const SizedBox.shrink();
    }

    // Only display to responders (NGO, Volunteer, Admin)
    if (auth.role != 'ngo' && auth.role != 'volunteer' && auth.role != 'admin') {
      return const SizedBox.shrink();
    }

    return Material(
      color: Colors.black54,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withOpacity(0.5),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.warning_rounded,
                      color: Colors.red,
                      size: 64,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      '🚨 CRITICAL SOS ALERT 🚨',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Colors.red,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${alert.citizenName} is in immediate danger!',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          _detailRow(Icons.category, 'Type', alert.alertType),
                          const Divider(),
                          _detailRow(Icons.message, 'Message', alert.message.isEmpty ? 'No message' : alert.message),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => emergency.dismissAlert(),
                            child: const Text('Dismiss'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () {
                              final targetAlert = alert;
                              emergency.dismissAlert();
                              navigatorKey.currentState?.push(
                                MaterialPageRoute(
                                  builder: (ctx) => CitizenRequestMapScreen(alert: targetAlert),
                                ),
                              );
                            },
                            icon: const Icon(Icons.map_rounded),
                            label: const Text('View on Map'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.grey),
        const SizedBox(width: 8),
        Text('$label: ', style: const TextStyle(color: Colors.grey, fontSize: 13)),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
