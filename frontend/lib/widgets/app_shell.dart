import 'dart:async';
import 'package:flutter/material.dart';
import 'package:badges/badges.dart' as badges;
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/disaster_provider.dart';
import '../core/theme.dart';
import '../screens/login_screen.dart';
import '../screens/messaging_screen.dart';
import '../services/fcm_service.dart';
import 'notification_panel.dart';

class AppShell extends StatefulWidget {
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? fab;
  final BottomNavigationBar? bottomNav;
  final int? currentNavIndex;
  final Future<void> Function()? onRefresh;

  const AppShell({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.fab,
    this.bottomNav,
    this.currentNavIndex,
    this.onRefresh,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  bool _showNotifications = false;
  NotificationProvider? _notificationProvider;
  int _lastUnreadCount = 0;
  bool _initialized = false;
  Timer? _autoReloadTimer;

  @override
  void initState() {
    super.initState();
    // Auto-reload the active project dashboard every 1 minute without manual refresh
    _autoReloadTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        context.read<DisasterProvider>().fetchDisasters();
        context.read<DisasterProvider>().fetchStats();
        context.read<NotificationProvider>().fetchNotifications();
        if (widget.onRefresh != null) {
          widget.onRefresh!();
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final newProvider = Provider.of<NotificationProvider>(context);
    if (_notificationProvider != newProvider) {
      _notificationProvider?.removeListener(_onNotificationChanged);
      _notificationProvider = newProvider;
      _notificationProvider?.addListener(_onNotificationChanged);
    }
  }

  @override
  void dispose() {
    _autoReloadTimer?.cancel();
    _notificationProvider?.removeListener(_onNotificationChanged);
    super.dispose();
  }

  void _onNotificationChanged() {
    final count = _notificationProvider?.unreadCount ?? 0;
    if (!_initialized) {
      _lastUnreadCount = count;
      _initialized = true;
      return;
    }
    if (count > _lastUnreadCount) {
      final list = _notificationProvider?.notifications;
      if (list != null && list.isNotEmpty) {
        final lastNotif = list.first;
        _showNotificationSnackBar(lastNotif.message);
        FcmService.showSystemNotification(
          title: '🚨 HAND Disaster Alert',
          body: lastNotif.message,
          id: lastNotif.id,
        );
      }
    }
    _lastUnreadCount = count;
  }

  void _showNotificationSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Image.asset('assets/images/alert_bell.png', width: 26, height: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: AppTheme.danger,
        duration: const Duration(seconds: 8),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'VIEW',
          textColor: Colors.white,
          onPressed: () {
            setState(() => _showNotifications = true);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final themeProvider = context.watch<ThemeProvider>();
    final notifProvider = context.watch<NotificationProvider>();
    final authProvider = context.watch<AuthProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/images/logo.png',
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.title,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        actions: [
          ...?widget.actions,
          // Notification Bell
          badges.Badge(
            showBadge: notifProvider.unreadCount > 0,
            badgeContent: Text(
              '${notifProvider.unreadCount}',
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
            badgeStyle: const badges.BadgeStyle(badgeColor: Colors.red),
            child: IconButton(
              icon: Image.asset('assets/images/alert_bell.png', width: 22, height: 22),
              onPressed: () =>
                  setState(() => _showNotifications = !_showNotifications),
            ),
          ),
          // Theme Toggle
          IconButton(
            icon: Icon(
              themeProvider.isDark
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
            onPressed: () => themeProvider.toggle(),
          ),
          // Logout
          PopupMenuButton<String>(
            icon: CircleAvatar(
              radius: 16,
              backgroundColor: AppTheme.primary,
              child: Text(
                authProvider.user?.name[0].toUpperCase() ?? 'U',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      authProvider.user?.name ?? '',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      authProvider.user?.role.toUpperCase() ?? '',
                      style: const TextStyle(color: Colors.grey, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 18),
                    SizedBox(width: 8),
                    Text('Logout'),
                  ],
                ),
              ),
            ],
            onSelected: (v) async {
              if (v == 'logout') {
                await authProvider.logout();
                if (mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (_) => false,
                  );
                }
              }
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          widget.body,
          if (_showNotifications)
            Positioned(
              top: 0,
              right: 8,
              child: NotificationPanel(
                onClose: () => setState(() => _showNotifications = false),
              ),
            ),
        ],
      ),
      floatingActionButton: widget.fab,
      bottomNavigationBar: widget.bottomNav != null
          ? SafeArea(child: widget.bottomNav!)
          : null,
    );
  }
}
