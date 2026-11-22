import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/notification_provider.dart';
import '../core/theme.dart';
import 'package:intl/intl.dart';

class NotificationPanel extends StatelessWidget {
  final VoidCallback onClose;
  const NotificationPanel({super.key, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final notifProvider = context.watch<NotificationProvider>();

    return Material(
      elevation: 12,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 320,
        constraints: const BoxConstraints(maxHeight: 480),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E2A3A) : Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 0),
              child: Row(children: [
                Image.asset('assets/images/alert_bell.png', width: 22, height: 22),
                const SizedBox(width: 8),
                Text('Notifications',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const Spacer(),
                TextButton(
                    onPressed: notifProvider.markAllRead,
                    child: const Text('Mark all read',
                        style: TextStyle(fontSize: 12))),
                IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: onClose),
              ]),
            ),
            const Divider(height: 12),
            Flexible(
              child: notifProvider.notifications.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.notifications_off_outlined,
                            size: 48, color: Colors.grey),
                        SizedBox(height: 8),
                        Text('No notifications',
                            style: TextStyle(color: Colors.grey)),
                      ]),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: notifProvider.notifications.length,
                      itemBuilder: (_, i) {
                        final n = notifProvider.notifications[i];
                        return InkWell(
                          onTap: () => notifProvider.markRead(n.id),
                          child: Container(
                            color: n.readStatus
                                ? null
                                : (isDark
                                    ? Colors.blue.withOpacity(0.1)
                                    : Colors.blue.withOpacity(0.05)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                            child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2, right: 10),
                                    child: Image.asset(
                                      'assets/images/alert_bell.png',
                                      width: 24,
                                      height: 24,
                                    ),
                                  ),
                                  Container(
                                    width: 6,
                                    height: 6,
                                    margin: const EdgeInsets.only(
                                        top: 8, right: 8),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: n.readStatus
                                          ? Colors.transparent
                                          : AppTheme.primary,
                                    ),
                                  ),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text(n.message,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                    fontWeight: n.readStatus
                                                        ? FontWeight.normal
                                                        : FontWeight.w600)),
                                        const SizedBox(height: 4),
                                        Text(
                                            DateFormat('MMM d, h:mm a')
                                                .format(n.createdAt),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(color: Colors.grey)),
                                      ])),
                                ]),
                          ),
                        );
                      }),
            ),
          ],
        ),
      ),
    );
  }
}
