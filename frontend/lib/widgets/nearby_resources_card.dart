import 'package:flutter/material.dart';
import '../core/theme.dart';

class NearbyResourcesCard extends StatelessWidget {
  final List<Map<String, dynamic>> resources;

  const NearbyResourcesCard({super.key, required this.resources});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nearby Help Resources',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            if (resources.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('No resources found nearby')),
              )
            else
              ...resources.map((res) => _buildResourceItem(res)),
          ],
        ),
      ),
    );
  }

  Widget _buildResourceItem(Map<String, dynamic> res) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppTheme.primary.withOpacity(0.1),
            child: Icon(
              res['type'] == 'NGO' ? Icons.business : Icons.person,
              color: AppTheme.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  res['name'],
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  '${res['helpType']} • ${res['distance']} km away',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {},
            icon: const Icon(
              Icons.call_outlined,
              color: AppTheme.success,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}
