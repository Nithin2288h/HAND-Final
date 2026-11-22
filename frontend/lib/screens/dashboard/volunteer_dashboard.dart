import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../providers/notification_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/location_provider.dart';
import '../../widgets/app_shell.dart';
import '../profile_settings_screen.dart';
import '../../widgets/disaster_map_widget.dart';
import '../../core/theme.dart';
import '../../services/api_service.dart';
import '../../providers/disaster_provider.dart';
import '../../models/disaster_model.dart';
import '../../widgets/volunteer_stats_card.dart';
import '../../widgets/task_card.dart';
import '../../widgets/weather_status_card.dart';
import '../../widgets/recent_alerts_card.dart';
import '../messaging_screen.dart';
import '../citizen_request_map_screen.dart';

class VolunteerDashboard extends StatefulWidget {
  const VolunteerDashboard({super.key});

  @override
  State<VolunteerDashboard> createState() => _VolunteerDashboardState();
}

class _VolunteerDashboardState extends State<VolunteerDashboard> {
  int _navIndex = 0;
  List<dynamic> _assignments = [];
  List<dynamic> _emergencyRequests = [];
  List<dynamic> _scoreboard = [];
  bool _loading = true;
  bool _isAvailable = true;
  List<Map<String, dynamic>> _hospitals = [];
  bool _hospitalsLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      if (auth.user != null) {
        context.read<LocationProvider>().startTracking(auth.user!.id);
      }
      context.read<DisasterProvider>()
        ..fetchDisasters()
        ..listenToSocket();
      context.read<NotificationProvider>()
        ..fetchNotifications()
        ..listenToSocket();
    });
  }

  Future<void> _fetchData() async {
    setState(() => _loading = true);
    try {
      final resp = await ApiService.get('/volunteers/assignments');
      _assignments = resp['assignments'] as List;

      final erResp = await ApiService.get('/volunteers/emergency-requests');
      _emergencyRequests = erResp['requests'] as List;

      try {
        final sbResp = await ApiService.get('/volunteers/scoreboard');
        _scoreboard = sbResp['scoreboard'] as List;
      } catch (e) {
        debugPrint('Error fetching scoreboard: $e');
      }

      final me = context.read<AuthProvider>().user;
      if (me != null) _isAvailable = me.isAvailable;
    } catch (_) {}
    setState(() => _loading = false);
    _fetchHospitals();
  }

  Future<void> _handleRefresh({bool showToast = false}) async {
    await Future.wait([
      _fetchData(),
      _fetchHospitals(),
      context.read<DisasterProvider>().fetchDisasters(),
      context.read<NotificationProvider>().fetchNotifications(),
    ]);
    if (showToast && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tasks updated'),
          duration: Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _fetchHospitals() async {
    if (mounted) setState(() => _hospitalsLoading = true);
    try {
      final pos = await _getPosition();
      double? lat = pos?.latitude;
      double? lon = pos?.longitude;

      if (lat == null || lon == null) {
        final loc = context.read<LocationProvider>().currentLocation;
        lat = loc?.latitude;
        lon = loc?.longitude;
      }

      if (lat == null || lon == null) {
        final user = context.read<AuthProvider>().user;
        lat = user?.latitude;
        lon = user?.longitude;
      }

      if (lat == null || lon == null) {
        lat = 18.5204; // Pune fallback
        lon = 73.8567;
      }

      final resp = await ApiService.get('/hospitals?lat=$lat&lon=$lon');
      _hospitals = List<Map<String, dynamic>>.from(resp['hospitals'] as List);
    } catch (_) {}
    if (mounted) setState(() => _hospitalsLoading = false);
  }

  Future<Position?> _getPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever)
        return null;
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 5),
      ).catchError((_) async {
        return await Geolocator.getLastKnownPosition();
      });
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      title: 'Volunteer Hub',
      onRefresh: _handleRefresh,
      body: IndexedStack(
        index: _navIndex,
        children: [_buildTaskList(), _buildMap(), const MessagingScreen()],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProfileSettingsScreen()),
          ),
        ),
      ],
      bottomNav: BottomNavigationBar(
        currentIndex: _navIndex,
        onTap: (i) => setState(() => _navIndex = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.task_alt_rounded),
            label: 'My Tasks',
          ),
          BottomNavigationBarItem(icon: Icon(Icons.map_rounded), label: 'Map'),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat_rounded),
            label: 'Messages',
          ),
        ],
      ),
    );
  }

  Widget _buildTaskList() {
    final showWeather =
        context.read<AuthProvider>().user?.eligibilityStatus != 'Ineligible';
    final dp = context.watch<DisasterProvider>();
    final lp = context.watch<LocationProvider>();
    final volLoc = lp.currentLocation;

    final myId = context.watch<AuthProvider>().user?.id;
    final myInfo = _scoreboard.firstWhere(
      (v) => v['id'] == myId,
      orElse: () => null,
    );
    final tasksCompleted = myInfo != null
        ? (myInfo['tasksCompleted'] as num).toInt()
        : 0;

    final activeAlerts = dp.activeDisasters.map((d) {
      String distanceStr = '';
      if (volLoc != null) {
        final dist = Geolocator.distanceBetween(
          volLoc.latitude,
          volLoc.longitude,
          d.latitude,
          d.longitude,
        );
        distanceStr = '${(dist / 1000).toStringAsFixed(1)} km away • ';
      }
      return {
        'id': d.id,
        'name': d.name,
        'date': '$distanceStr${d.severity}',
        'status': d.status,
        'disaster': d,
      };
    }).toList();

    final pendingSOS = _emergencyRequests
        .where((r) => r['volunteer_status'] == 'Pending')
        .toList();
    final acceptedSOS = _emergencyRequests
        .where((r) => r['volunteer_status'] == 'Accepted')
        .toList();
    final rejectedSOS = _emergencyRequests
        .where((r) => r['volunteer_status'] == 'Rejected')
        .toList();
    final activeAssignments = _assignments
        .where((a) => a['status'] != 'Completed' && a['status'] != 'Cancelled')
        .toList();

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showWeather) ...[
              const WeatherStatusCard(
                temp: 29.0,
                condition: 'Clear Skies',
                humidity: 40,
                windSpeed: 8.5,
              ),
              const SizedBox(height: 16),
            ],
            _buildProfileCard(),
            const SizedBox(height: 16),
            _buildEligibilityStatusCard(),
            const SizedBox(height: 16),
            _buildAvailabilityToggle(),
            const SizedBox(height: 16),
            VolunteerStatsCard(
              tasksCompleted: tasksCompleted,
              peopleHelped: tasksCompleted * 2 + 1,
              hoursVolunteered: tasksCompleted * 1.5,
            ),
            const SizedBox(height: 16),
            if (context.read<AuthProvider>().user?.eligibilityStatus !=
                'Ineligible') ...[
              _buildSectionHeader(
                'Nearby Disaster Alerts',
                Icons.warning_amber_rounded,
              ),
              const SizedBox(height: 12),
              RecentAlertsCard(
                alerts: activeAlerts,
                onViewAll: () {
                  setState(() {
                    _navIndex = 1;
                  });
                },
                onAlertTap: (alert) {
                  final d = alert['disaster'] as DisasterModel;
                  _showDisasterDetails(d);
                },
              ),
              const SizedBox(height: 24),
              // 🚨 Emergency SOS Requests (Pending)
              _buildSectionHeader(
                '🚨 Emergency SOS Requests',
                Icons.campaign_rounded,
              ),
              const SizedBox(height: 12),
              if (pendingSOS.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: Text('No pending emergency SOS alerts'),
                    ),
                  ),
                )
              else
                ...pendingSOS.map((req) {
                  double distance = 1.5;
                  if (volLoc != null) {
                    distance =
                        Geolocator.distanceBetween(
                          volLoc.latitude,
                          volLoc.longitude,
                          req['latitude'] as double,
                          req['longitude'] as double,
                        ) /
                        1000;
                  }
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Colors.red.withOpacity(0.1),
                        child: const Icon(
                          Icons.campaign_rounded,
                          color: Colors.red,
                        ),
                      ),
                      title: Text(
                        '🚨 SOS: ${req['alert_type']}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${req['citizen_name'] ?? 'Citizen'} • ${distance.toStringAsFixed(1)} km away',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.map_rounded, color: Colors.blue),
                            tooltip: 'View Citizen on Map',
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CitizenRequestMapScreen(requestData: req),
                                ),
                              );
                            },
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                      onTap: () => _showSOSRequestDetails(req),
                    ),
                  );
                }),

              const SizedBox(height: 24),

              // Assigned Tasks (Accepted SOS + standard tasks)
              _buildSectionHeader('Assigned Tasks', Icons.assignment_outlined),
              const SizedBox(height: 12),
              if (acceptedSOS.isEmpty && activeAssignments.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: Text('No active assignments')),
                  ),
                ),
              ...acceptedSOS.map((req) {
                final double? reqLat = req['latitude'] != null
                    ? double.tryParse(req['latitude'].toString())
                    : null;
                final double? reqLon = req['longitude'] != null
                    ? double.tryParse(req['longitude'].toString())
                    : null;
                double distance = 1.5;
                if (volLoc != null && reqLat != null && reqLon != null) {
                  distance =
                      Geolocator.distanceBetween(
                        volLoc.latitude,
                        volLoc.longitude,
                        reqLat,
                        reqLon,
                      ) /
                      1000;
                }
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: Colors.green.shade300, width: 1.5),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header Row with Title, Distance, Location and Info Button
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: Colors.green.shade100,
                              child: const Icon(
                                Icons.campaign_rounded,
                                color: Colors.green,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Active SOS: ${req['alert_type']}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: Colors.green,
                                    ),
                                  ),
                                  Text(
                                    '${distance.toStringAsFixed(1)} km away',
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Compact Location Button
                            ElevatedButton.icon(
                              onPressed: () {
                                if (reqLat != null && reqLon != null) {
                                  _openLocationInMaps(reqLat, reqLon);
                                }
                              },
                              icon: const Icon(
                                Icons.map,
                                size: 12,
                                color: Colors.white,
                              ),
                              label: const Text(
                                'Location',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primary,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              constraints: const BoxConstraints(),
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.info_outline,
                                size: 20,
                                color: AppTheme.primary,
                              ),
                              onPressed: () => _showSOSRequestDetails(req),
                            ),
                          ],
                        ),
                        const Divider(height: 16),
                        // Citizen Name & Phone Row
                        Row(
                          children: [
                            const Icon(
                              Icons.person,
                              size: 16,
                              color: Colors.grey,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${req['citizen_name'] ?? 'Citizen'} ${req['citizen_phone'] != null ? "(${req['citizen_phone']})" : ""}',
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        // GPS Coordinates Row
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on,
                              size: 16,
                              color: Colors.grey,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'GPS: ${reqLat?.toStringAsFixed(6) ?? '?'}, ${reqLon?.toStringAsFixed(6) ?? '?'}',
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        if (req['ngo_name'] != null) ...[
                          const SizedBox(height: 6),
                          // NGO Row
                          Row(
                            children: [
                              const Icon(
                                Icons.business,
                                size: 16,
                                color: Colors.grey,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'NGO: ${req['ngo_name']} (${req['ngo_phone'] ?? 'N/A'})',
                                  style: const TextStyle(fontSize: 12),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),

              // Then render standard tasks
              ...activeAssignments.map((a) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TaskCard(
                    title: '${a['need_type']} Request',
                    location: 'Area ${a['id']}',
                    distance: 1.5,
                    priority: a['urgency'] ?? 'Medium',
                    status: a['status'],
                    onStart: () async {
                      await ApiService.patch(
                        '/volunteers/assignments/${a['id']}/status',
                        {'status': 'In Progress'},
                      );
                      _fetchData();
                    },
                    onComplete: () async {
                      await ApiService.patch(
                        '/volunteers/assignments/${a['id']}/status',
                        {'status': 'Completed'},
                      );
                      _fetchData();
                    },
                  ),
                );
              }),

              const SizedBox(height: 24),

              // Rejected Requests Section
              _buildSectionHeader('Rejected Requests', Icons.cancel_outlined),
              const SizedBox(height: 12),
              if (rejectedSOS.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: Text('No rejected SOS requests')),
                  ),
                )
              else
                ...rejectedSOS.map((req) {
                  double distance = 1.5;
                  if (volLoc != null) {
                    distance =
                        Geolocator.distanceBetween(
                          volLoc.latitude,
                          volLoc.longitude,
                          req['latitude'] as double,
                          req['longitude'] as double,
                        ) /
                        1000;
                  }
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Colors.grey.withOpacity(0.1),
                        child: const Icon(
                          Icons.cancel_outlined,
                          color: Colors.grey,
                        ),
                      ),
                      title: Text(
                        '🚨 SOS: ${req['alert_type']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                        ),
                      ),
                      subtitle: Text(
                        '${req['citizen_name'] ?? 'Citizen'} • ${distance.toStringAsFixed(1)} km away',
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Colors.grey,
                      ),
                      onTap: () => _showSOSRequestDetails(req),
                    ),
                  );
                }),
              const SizedBox(height: 24),
              _buildNearbyHospitals(),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildSectionHeader(
                    'Volunteer Leaderboard',
                    Icons.leaderboard_outlined,
                  ),
                  TextButton.icon(
                    onPressed: _showPrizesDetails,
                    icon: const Icon(
                      Icons.emoji_events_rounded,
                      color: Colors.amber,
                      size: 20,
                    ),
                    label: const Text(
                      'Prize',
                      style: TextStyle(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildLeaderboard(),
            ] else ...[
              const SizedBox(height: 32),
              Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.lock_person_rounded,
                      size: 64,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Dashboard Features Locked',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Your account is currently restricted from viewing emergency tasks and live maps due to eligibility criteria.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileCard() {
    final user = context.watch<AuthProvider>().user;
    if (user == null) return const SizedBox.shrink();

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor: AppTheme.primary.withOpacity(0.1),
                  child: Text(
                    user.name.isNotEmpty ? user.name[0].toUpperCase() : 'V',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Volunteer • ${user.age ?? "Age N/A"} years old',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Level 2',
                    style: TextStyle(
                      color: AppTheme.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 32),
            _buildProfileInfoItem(
              Icons.location_on_rounded,
              'Location',
              user.city ?? 'Not provided',
            ),
            const SizedBox(height: 12),
            _buildProfileInfoItem(
              Icons.phone_rounded,
              'Phone',
              user.phone ?? 'Not provided',
            ),
            const SizedBox(height: 12),
            _buildProfileInfoItem(
              Icons.contact_emergency_rounded,
              'Emergency Contact',
              user.emergencyContact ?? 'Not provided',
            ),
            const SizedBox(height: 12),
            _buildProfileInfoItem(
              Icons.bloodtype_rounded,
              'Blood Group',
              user.bloodGroup ?? 'Not provided',
              iconColor: Colors.red.shade700,
            ),
            const SizedBox(height: 12),
            _buildProfileInfoItem(
              Icons.fitness_center_rounded,
              'Fitness Level',
              user.fitnessLevel ?? 'Not provided',
            ),
            const Divider(height: 32),
            const Text(
              'Capabilities & Skills',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (user.isFirstAidTrained)
                  _buildCapabilityBadge(
                    'First Aid Trained',
                    Icons.medical_services_rounded,
                    Colors.green,
                  ),
                if (user.canLiftHeavy)
                  _buildCapabilityBadge(
                    'Heavy Lifting',
                    Icons.fitness_center_rounded,
                    Colors.blue,
                  ),
                if (user.availableEmergency)
                  _buildCapabilityBadge(
                    'Emergency Ready',
                    Icons.bolt_rounded,
                    Colors.amber,
                  ),
                if (!user.isFirstAidTrained &&
                    !user.canLiftHeavy &&
                    !user.availableEmergency)
                  const Text(
                    'No capability tags set. Update in settings.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
            if (user.medicalConditions) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.red.withOpacity(0.3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.red,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Medical Information',
                            style: TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            user.medicalDescription?.trim().isEmpty ?? true
                                ? 'Has medical conditions (no details provided).'
                                : user.medicalDescription!,
                            style: TextStyle(
                              color: Colors.red.shade700,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProfileInfoItem(
    IconData icon,
    String label,
    String value, {
    Color? iconColor,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: iconColor ?? Colors.grey),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: const TextStyle(color: Colors.grey, fontSize: 13),
        ),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ],
    );
  }

  Widget _buildCapabilityBadge(String label, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEligibilityStatusCard() {
    final user = context.watch<AuthProvider>().user;
    if (user == null) return const SizedBox.shrink();

    final status = user.eligibilityStatus ?? 'Pending';
    Color statusColor = Colors.grey;
    IconData statusIcon = Icons.help_outline;
    String statusTitle = 'Eligibility Pending';
    String statusDesc = 'Complete your profile to see eligibility.';

    if (status == 'Eligible') {
      statusColor = AppTheme.success;
      statusIcon = Icons.verified_user_rounded;
      statusTitle = 'Field Operations Eligible';
      statusDesc = 'Eligible for high-risk disaster response field operations.';
    } else if (status == 'Limited Capability') {
      statusColor = Colors.orange;
      statusIcon = Icons.info_outline;
      statusTitle = 'Limited Capability Volunteer';
      statusDesc = 'Registered but restricted from heavy-duty field tasks.';
    } else if (status == 'Ineligible') {
      statusColor = AppTheme.danger;
      statusIcon = Icons.warning_amber_rounded;
      statusTitle = 'Not Eligible';
      statusDesc = 'Not eligible for field operations due to age criteria.';
    }

    return Card(
      elevation: 3,
      shadowColor: statusColor.withOpacity(0.2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: statusColor.withOpacity(0.3), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(statusIcon, color: statusColor, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        statusTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                      Text(
                        statusDesc,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _StatItem('Age', '${user.age ?? "?"}'),
                _StatItem('Fitness', user.fitnessLevel ?? 'N/A'),
                _StatItem('First Aid', user.isFirstAidTrained ? 'Yes' : 'No'),
              ],
            ),
            if (status == 'Ineligible' || status == 'Limited Capability')
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.lightbulb_outline,
                        size: 16,
                        color: Colors.orange,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          status == 'Ineligible'
                              ? 'You can still help with donations and community awareness.'
                              : 'Recommended for resource management or logistical support.',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.orange,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _StatItem(String label, String value) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ],
    );
  }

  Widget _buildAvailabilityToggle() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: _isAvailable
            ? AppTheme.success.withOpacity(0.1)
            : Colors.grey.withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _isAvailable ? AppTheme.success : Colors.grey,
        ),
      ),
      child: Row(
        children: [
          Icon(
            _isAvailable ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: _isAvailable ? AppTheme.success : Colors.grey,
          ),
          const SizedBox(width: 10),
          Text(
            _isAvailable ? 'Available for Emergency' : 'Currently Unavailable',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: _isAvailable ? AppTheme.success : Colors.grey,
            ),
          ),
          const Spacer(),
          Switch.adaptive(
            value: _isAvailable,
            onChanged: (v) async {
              await ApiService.patch('/volunteers/availability', {
                'is_available': v,
              });
              setState(() => _isAvailable = v);
            },
            activeColor: AppTheme.success,
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppTheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildLeaderboard() {
    if (_scoreboard.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: Text('No leaderboard data available')),
        ),
      );
    }

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _scoreboard.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final v = _scoreboard[i];
          final rank = i + 1;
          final isMe = v['id'] == context.read<AuthProvider>().user?.id;

          Color avatarBgColor;
          if (rank == 1) {
            avatarBgColor = Colors.amber.shade600;
          } else if (rank == 2) {
            avatarBgColor = Colors.grey.shade400;
          } else if (rank == 3) {
            avatarBgColor = Colors.orange.shade300;
          } else {
            avatarBgColor = Colors.blue.shade50;
          }

          Color textColor = isMe ? AppTheme.primary : Colors.black;

          return ListTile(
            leading: CircleAvatar(
              backgroundColor: avatarBgColor,
              child: Text(
                '$rank',
                style: TextStyle(
                  color: rank <= 3 ? Colors.white : Colors.blue.shade800,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              v['name'] ?? 'Volunteer',
              style: TextStyle(
                fontWeight: isMe ? FontWeight.bold : FontWeight.w600,
                color: textColor,
              ),
            ),
            subtitle: Row(
              children: [
                Icon(
                  Icons.star_rounded,
                  color: Colors.amber.shade700,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  '${v['rating'] ?? 3.5}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                if (v['isAvailable'] == true) ...[
                  const SizedBox(width: 8),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Colors.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Available',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.green.shade700,
                    ),
                  ),
                ],
              ],
            ),
            trailing: Text(
              '${v['tasksCompleted']} tasks',
              style: TextStyle(
                color: isMe ? AppTheme.primary : Colors.grey.shade700,
                fontWeight: FontWeight.bold,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMap() {
    final auth = context.read<AuthProvider>();
    if (auth.user?.eligibilityStatus == 'Ineligible') {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Map access is disabled for ineligible volunteers.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 16),
          ),
        ),
      );
    }
    final dp = context.watch<DisasterProvider>();
    final lp = context.watch<LocationProvider>();
    return DisasterMapWidget(
      disasters: dp.disasters,
      userLocation: lp.currentLocation,
      otherUsers: dp.otherUsers,
      hospitals: _hospitals,
    );
  }

  void _showDisasterDetails(DisasterModel d) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Container(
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
                    color: AppTheme.severityColor(d.severity),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    d.severity,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Chip(
                  label: Text(d.status),
                  backgroundColor: d.isActive
                      ? Colors.green[50]
                      : Colors.grey[100],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              d.name,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            Text(
              '${d.type} • Radius: ${d.radiusKm} km',
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Text(d.description),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.location_on, size: 14, color: Colors.grey),
                Text(
                  ' ${d.latitude.toStringAsFixed(4)}, ${d.longitude.toStringAsFixed(4)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showSOSRequestDetails(Map<String, dynamic> req) {
    final status = req['volunteer_status'];
    final lp = context.read<LocationProvider>();
    final volLoc = lp.currentLocation;
    double? dist;
    if (volLoc != null) {
      dist =
          Geolocator.distanceBetween(
            volLoc.latitude,
            volLoc.longitude,
            req['latitude'] as double,
            req['longitude'] as double,
          ) /
          1000;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 24,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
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
                          color: AppTheme.danger,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          '🚨 CRITICAL SOS',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Chip(
                        label: Text(status),
                        backgroundColor: status == 'Accepted'
                            ? Colors.green[50]
                            : (status == 'Rejected'
                                  ? Colors.red[50]
                                  : Colors.amber[50]),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'SOS Request #${req['id']}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Citizen: ${req['citizen_name'] ?? 'Anonymous'}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (req['citizen_phone'] != null)
                    Text(
                      'Phone: ${req['citizen_phone']}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    'Message/Details:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    req['message'] != null &&
                            req['message'].toString().isNotEmpty
                        ? req['message']
                        : 'No detailed message provided.',
                    style: const TextStyle(fontSize: 15),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on,
                        size: 16,
                        color: Colors.grey,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Citizen Location: ${req['latitude']?.toStringAsFixed(4)}, ${req['longitude']?.toStringAsFixed(4)}${dist != null ? " (${dist.toStringAsFixed(1)} km away)" : ""}',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CitizenRequestMapScreen(requestData: req),
                          ),
                        );
                      },
                      icon: const Icon(Icons.map_rounded, size: 18),
                      label: const Text('View Citizen on Map', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),

                  if (status == 'Accepted' && req['ngo_name'] != null) ...[
                    const Divider(height: 24),
                    const Text(
                      'Nearest NGO Responder details:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Name: ${req['ngo_name']}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (req['ngo_phone'] != null)
                      Text(
                        'Phone: ${req['ngo_phone']}',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.business,
                          size: 16,
                          color: Colors.grey,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'NGO Location: ${req['ngo_latitude']?.toStringAsFixed(4)}, ${req['ngo_longitude']?.toStringAsFixed(4)}',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  if (status == 'Pending') ...[
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              Navigator.pop(context);
                              await _rejectSOSRequest(req['id']);
                            },
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.red),
                              foregroundColor: Colors.red,
                            ),
                            child: const Text('Reject'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              Navigator.pop(context);
                              await _acceptSOSRequest(req['id']);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.success,
                            ),
                            child: const Text('Accept'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (status == 'Accepted') ...[
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              Navigator.pop(context);
                              await _cancelSOSRequest(req['id']);
                            },
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.red),
                              foregroundColor: Colors.red,
                            ),
                            child: const Text('Task Not Completed'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              Navigator.pop(context);
                              await _completeSOSRequest(req['id']);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.success,
                            ),
                            child: const Text('Task Completed'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openLocationInMaps(double lat, double lon) async {
    Uri mapUri;
    if (kIsWeb) {
      mapUri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lon',
      );
    } else if (Platform.isAndroid) {
      mapUri = Uri.parse('geo:0,0?q=$lat,$lon');
    } else if (Platform.isIOS) {
      mapUri = Uri.parse('https://maps.apple.com/?q=$lat,$lon');
    } else {
      mapUri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lon',
      );
    }

    try {
      final launched = await launchUrl(
        mapUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        final webUri = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=$lat,$lon',
        );
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      try {
        final webUri = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=$lat,$lon',
        );
        await launchUrl(webUri);
      } catch (err) {
        debugPrint('Error launching map URL: $err');
      }
    }
  }

  Future<void> _acceptSOSRequest(dynamic id) async {
    try {
      final resp = await ApiService.post(
        '/volunteers/emergency-requests/$id/accept',
        {},
      );
      if (resp['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('SOS Request Accepted successfully!')),
          );
        }
        _fetchData();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to accept: $e')));
      }
    }
  }

  Future<void> _rejectSOSRequest(dynamic id) async {
    try {
      final resp = await ApiService.post(
        '/volunteers/emergency-requests/$id/reject',
        {},
      );
      if (resp['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('SOS Request Rejected.')),
          );
        }
        _fetchData();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to reject: $e')));
      }
    }
  }

  void _showPrizesDetails() {
    final myId = context.read<AuthProvider>().user?.id;
    final myInfo = _scoreboard.firstWhere(
      (v) => v['id'] == myId,
      orElse: () => null,
    );

    final int tasksCompleted = myInfo != null
        ? (myInfo['tasksCompleted'] as num).toInt()
        : 0;
    final double rating = myInfo != null
        ? (myInfo['rating'] as num).toDouble()
        : 3.5;

    // Define milestones
    final milestones = [
      {
        'title': 'First Responder',
        'desc': 'Complete at least 1 emergency task',
        'target': 1,
        'icon': Icons.flash_on_rounded,
        'color': Colors.amber,
      },
      {
        'title': 'Rising Star',
        'desc': 'Achieve a rating of 4.0 or higher',
        'targetRating': 4.0,
        'icon': Icons.star_rounded,
        'color': Colors.orange,
      },
      {
        'title': 'Bronze Savior',
        'desc': 'Complete 3 emergency tasks',
        'target': 3,
        'icon': Icons.emoji_events_rounded,
        'color': Colors.brown.shade400,
      },
      {
        'title': 'Silver Lifesaver',
        'desc': 'Complete 5 emergency tasks',
        'target': 5,
        'icon': Icons.emoji_events_rounded,
        'color': Colors.grey.shade400,
      },
      {
        'title': 'Golden Guardian',
        'desc': 'Complete 8 or more tasks with rating > 4.5',
        'target': 8,
        'targetRating': 4.5,
        'icon': Icons.emoji_events_rounded,
        'color': Colors.amber.shade700,
      },
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.emoji_events_rounded,
                    color: Colors.amber,
                    size: 28,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Volunteer Rewards',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Stats Box with Gradient
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 20,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppTheme.primary.withOpacity(0.08),
                      AppTheme.primary.withOpacity(0.03),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.primary.withOpacity(0.15)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        const Text(
                          'COMPLETED TASKS',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '$tasksCompleted',
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      height: 40,
                      width: 1,
                      color: Colors.grey.shade300,
                    ),
                    Column(
                      children: [
                        const Text(
                          'YOUR RATING',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              '$rating',
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primary,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.star_rounded,
                              color: Colors.amber,
                              size: 24,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Milestones Section Title
              const Text(
                'Milestones & Badges',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),

              // Milestones List
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: milestones.length,
                  itemBuilder: (context, index) {
                    final m = milestones[index];
                    final targetTasks = m['target'] as int?;
                    final targetR = m['targetRating'] as double?;

                    bool isUnlocked = true;
                    if (targetTasks != null && tasksCompleted < targetTasks) {
                      isUnlocked = false;
                    }
                    if (targetR != null && rating < targetR) {
                      isUnlocked = false;
                    }

                    final Color iconColor = isUnlocked
                        ? (m['color'] as Color)
                        : Colors.grey.shade400;
                    final Color titleColor = isUnlocked
                        ? Colors.black
                        : Colors.grey.shade500;
                    final Color descColor = isUnlocked
                        ? Colors.grey.shade600
                        : Colors.grey.shade400;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isUnlocked
                            ? Colors.amber.withOpacity(0.04)
                            : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isUnlocked
                              ? Colors.amber.withOpacity(0.3)
                              : Colors.grey.shade200,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isUnlocked
                                  ? (m['color'] as Color).withOpacity(0.1)
                                  : Colors.grey.shade200,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              m['icon'] as IconData,
                              color: iconColor,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m['title'] as String,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: titleColor,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  m['desc'] as String,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: descColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isUnlocked)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.green.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'Unlocked',
                                style: TextStyle(
                                  color: Colors.green,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          else
                            const Text(
                              'Locked',
                              style: TextStyle(
                                color: Colors.grey,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),

              // Close Button
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: AppTheme.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Great, thanks!',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _completeSOSRequest(dynamic id) async {
    try {
      final resp = await ApiService.post(
        '/volunteers/emergency-requests/$id/complete',
        {},
      );
      if (resp['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('SOS Request marked as Completed!')),
          );
        }
        _fetchData();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to complete: $e')));
      }
    }
  }

  Future<void> _cancelSOSRequest(dynamic id) async {
    try {
      final resp = await ApiService.post(
        '/volunteers/emergency-requests/$id/cancel',
        {},
      );
      if (resp['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Task cancelled. Alert returned to pending pool.'),
            ),
          );
        }
        _fetchData();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to cancel: $e')));
      }
    }
  }

  Future<void> _openGoogleMaps(dynamic h) async {
    final double? lat = h['lat'] != null ? double.tryParse(h['lat'].toString()) : null;
    final double? lon = h['lon'] != null ? double.tryParse(h['lon'].toString()) : null;
    final String name = h['name']?.toString() ?? 'Hospital';
    if (lat == null || lon == null) return;

    final String encoded = Uri.encodeComponent('$name, $lat,$lon');
    final Uri geoUri = Uri.parse('geo:$lat,$lon?q=$lat,$lon($encoded)');
    final Uri webUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lon');

    try {
      if (await canLaunchUrl(geoUri)) {
        await launchUrl(geoUri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _buildNearbyHospitals() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('Nearby Hospitals (5 Nearest)', Icons.local_hospital_rounded),
        const SizedBox(height: 12),
        if (_hospitalsLoading)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
        else if (_hospitals.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: Text('No hospitals found nearby')),
            ),
          )
        else
          ..._hospitals.take(5).map(
            (h) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: InkWell(
                onTap: () => _openGoogleMaps(h),
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: Colors.blue.withOpacity(0.12),
                        child: const Icon(
                          Icons.local_hospital_rounded,
                          color: Colors.blue,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              h['name'] ?? 'Hospital',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              h['address'] ?? 'Emergency Healthcare',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${(h['distance'] as num?)?.toStringAsFixed(1) ?? '?'} km',
                                    style: const TextStyle(
                                      color: Colors.green,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    '• Maps',
                                    style: TextStyle(fontSize: 11, color: Colors.blue, fontWeight: FontWeight.w500),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.directions_rounded, color: Colors.blue, size: 22),
                        tooltip: 'Open in Google Maps',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                        onPressed: () => _openGoogleMaps(h),
                      ),
                      if (h['phone'] != null && h['phone'] != 'N/A' && h['phone'].toString().isNotEmpty)
                        IconButton(
                          icon: const Icon(
                            Icons.call_rounded,
                            color: AppTheme.success,
                            size: 20,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          onPressed: () => launchUrl(Uri.parse('tel:${h['phone']}')),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
