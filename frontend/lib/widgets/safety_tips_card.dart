import 'package:flutter/material.dart';
import '../core/theme.dart';

class SafetyTipsCard extends StatefulWidget {
  const SafetyTipsCard({super.key});

  @override
  State<SafetyTipsCard> createState() => _SafetyTipsCardState();
}

class _SafetyTipsCardState extends State<SafetyTipsCard> {
  final List<Map<String, String>> _tips = [
    {
      'title': 'Emergency Kit',
      'desc': 'Keep water, flashlight, and medicines ready.',
    },
    {
      'title': 'Stay Informed',
      'desc': 'Follow official radio or app alerts for updates.',
    },
    {
      'title': 'Family Plan',
      'desc': 'Discuss evacuation routes with your family.',
    },
  ];

  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppTheme.accent.withOpacity(0.05),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.lightbulb_outline, color: AppTheme.accent),
                const SizedBox(width: 8),
                const Text(
                  'Safety Tip',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.accent,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.chevron_right, color: AppTheme.accent),
                  onPressed: () {
                    setState(() {
                      _currentIndex = (_currentIndex + 1) % _tips.length;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _tips[_currentIndex]['title']!,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              _tips[_currentIndex]['desc']!,
              style: const TextStyle(color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
