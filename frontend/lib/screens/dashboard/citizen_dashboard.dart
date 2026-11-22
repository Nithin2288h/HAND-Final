import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../providers/auth_provider.dart';
import '../../providers/disaster_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/location_provider.dart';
import '../../core/theme.dart';
import '../../services/api_service.dart';
import '../../models/request_model.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/disaster_map_widget.dart';
import '../messaging_screen.dart';
import '../request_detail_screen.dart';

class CitizenDashboard extends StatefulWidget {
  const CitizenDashboard({super.key});

  @override
  State<CitizenDashboard> createState() => _CitizenDashboardState();
}

class _CitizenDashboardState extends State<CitizenDashboard>
    with TickerProviderStateMixin {
  // ─── State ─────────────────────────────────────────────────────────────────
  int _navIndex = 0;
  bool _loading = false;
  bool _weatherLoading = true;
  bool _resourcesLoading = true;
  bool _hospitalsLoading = true;
  bool _locationSharing = false;
  bool _sosActive = false;

  List<RequestModel> _myRequests = [];
  Map<String, dynamic>? _weatherData;
  List<Map<String, dynamic>> _safeZones = [];
  List<Map<String, dynamic>> _hospitals = [];
  LatLng? _userLocation;

  Timer? _locationTimer;
  late AnimationController _sosPulse;

  // ─── Lifecycle ─────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _sosPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);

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

    _fetchAll();
  }

  @override
  void dispose() {
    _sosPulse.dispose();
    _locationTimer?.cancel();
    super.dispose();
  }

  // ─── Data Fetching ─────────────────────────────────────────────────────────
  Future<void> _fetchAll() async {
    await Future.wait([
      _fetchMyRequests(),
      _fetchWeather(),
      _fetchSafeZones(),
      _fetchHospitals(),
    ]);
  }

  Future<void> _handleRefresh({bool showToast = false}) async {
    await Future.wait([
      _fetchAll(),
      context.read<DisasterProvider>().fetchDisasters(),
      context.read<NotificationProvider>().fetchNotifications(),
    ]);
    if (showToast && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Data refreshed'),
          duration: Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _fetchMyRequests() async {
    setState(() => _loading = true);
    try {
      final resp = await ApiService.get('/requests');
      _myRequests = (resp['requests'] as List)
          .map((r) => RequestModel.fromJson(r))
          .toList();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _fetchWeather() async {
    if (mounted) setState(() => _weatherLoading = true);
    try {
      final pos = await _getPosition();
      if (pos != null) {
        _userLocation = LatLng(pos.latitude, pos.longitude);
        final resp = await ApiService.get(
          '/weather?lat=${pos.latitude}&lon=${pos.longitude}',
        );
        if (resp['success'] == true) {
          _weatherData = Map<String, dynamic>.from(resp['weather'] as Map);
          if (resp['mock'] == true) _weatherData!['mock'] = true;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _weatherLoading = false);
  }

  Future<void> _fetchSafeZones() async {
    if (mounted) setState(() => _resourcesLoading = true);
    try {
      final resp = await ApiService.get('/safety/zones');
      _safeZones = List<Map<String, dynamic>>.from(resp['zones'] as List);
    } catch (_) {}
    if (mounted) setState(() => _resourcesLoading = false);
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
      try {
        return await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 5),
        );
      } catch (_) {
        return await Geolocator.getLastKnownPosition();
      }
    } catch (_) {
      return null;
    }
  }

  // ─── SOS ───────────────────────────────────────────────────────────────────
  void _showSOSDialog() {
    String alertType = 'General';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(Icons.sos_rounded, color: Colors.red, size: 28),
              SizedBox(width: 10),
              Text(
                'Confirm SOS',
                style: TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This will alert nearby NGOs and volunteers. Only use for real emergencies.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 16),
              const Text(
                'Emergency Type:',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: alertType,
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                items:
                    ['General', 'Medical', 'Rescue', 'Fire', 'Flood', 'Other']
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                onChanged: (v) => setLocal(() => alertType = v!),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                Navigator.pop(ctx);
                _triggerSOS(alertType);
              },
              icon: const Icon(Icons.sos_rounded, color: Colors.white),
              label: const Text(
                'SEND SOS',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _triggerSOS(String alertType) async {
    try {
      final pos = await _getPosition();
      if (pos == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('GPS unavailable. Enable location and try again.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      final resp = await ApiService.post('/emergency/sos', {
        'latitude': pos.latitude,
        'longitude': pos.longitude,
        'alert_type': alertType,
      });
      if (mounted) {
        setState(() => _sosActive = true);
        Future.delayed(
          const Duration(seconds: 15),
          () => setState(() => _sosActive = false),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(resp['message'] ?? 'SOS sent!'),
            backgroundColor: AppTheme.success,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    }
  }

  // ─── Location Sharing ──────────────────────────────────────────────────────
  void _toggleLocationSharing() {
    if (_locationSharing) {
      _locationTimer?.cancel();
      setState(() => _locationSharing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Live location sharing stopped.')),
      );
    } else {
      setState(() => _locationSharing = true);
      _sendLocation();
      _locationTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _sendLocation(),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sharing live location with rescue teams...'),
          backgroundColor: AppTheme.success,
        ),
      );
    }
  }

  Future<void> _sendLocation() async {
    try {
      final pos = await _getPosition();
      if (pos == null) return;
      await ApiService.post('/citizen/location', {
        'latitude': pos.latitude,
        'longitude': pos.longitude,
      });
    } catch (_) {}
  }

  // ─── Help Request Sheet ────────────────────────────────────────────────────
  void _showHelpRequestSheet() {
    String needType = 'Food', urgency = 'Medium';
    final descCtrl = TextEditingController();
    final peopleCtrl = TextEditingController(text: '1');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              const Text(
                'Submit Help Request',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                value: needType,
                decoration: const InputDecoration(
                  labelText: 'What do you need?',
                ),
                items:
                    [
                          'Food',
                          'Water',
                          'Medical',
                          'Shelter',
                          'Rescue',
                          'Clothing',
                          'SMS Request / Message',
                          'Other',
                        ]
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                onChanged: (v) => needType = v!,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: urgency,
                decoration: const InputDecoration(labelText: 'Urgency'),
                items: ['Low', 'Medium', 'High', 'Critical']
                    .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                    .toList(),
                onChanged: (v) => urgency = v!,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Describe your situation / SMS message',
                  hintText: 'Enter details or SMS text of needed aid...',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: peopleCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Number of people affected',
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () async {
                  LatLng? reqLocation = _userLocation;
                  if (reqLocation == null) {
                    final pos = await _getPosition();
                    if (pos != null) {
                      reqLocation = LatLng(pos.latitude, pos.longitude);
                    } else {
                      final lpLoc = context.read<LocationProvider>().currentLocation;
                      if (lpLoc != null) reqLocation = lpLoc;
                    }
                  }
                  if (reqLocation == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('GPS unavailable. Please enable device location.'),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }
                  try {
                    await ApiService.post('/requests', {
                      'need_type': needType,
                      'description': descCtrl.text.trim().isEmpty ? 'Citizen aid requested' : descCtrl.text.trim(),
                      'urgency': urgency,
                      'latitude': reqLocation.latitude,
                      'longitude': reqLocation.longitude,
                      'people_count': int.tryParse(peopleCtrl.text) ?? 1,
                    });
                    if (mounted) {
                      Navigator.pop(ctx);
                      _fetchMyRequests();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Help request submitted! Responders & NGOs notified.'),
                          backgroundColor: AppTheme.success,
                          duration: Duration(seconds: 4),
                        ),
                      );
                    }
                  } on ApiException catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(e.message),
                          backgroundColor: AppTheme.danger,
                        ),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.send_rounded),
                label: const Text('Submit Request'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── UI ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return AppShell(
      title: 'My Safety Hub',
      onRefresh: _handleRefresh,
      body: IndexedStack(
        index: _navIndex,
        children: [
          _buildHomeTab(),
          _buildMyRequestsTab(),
          _buildMapTab(),
          const MessagingScreen(),
        ],
      ),
      bottomNav: BottomNavigationBar(
        currentIndex: _navIndex,
        onTap: (i) => setState(() => _navIndex = i),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppTheme.primary,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.list_alt_rounded),
            label: 'My Requests',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.map_rounded),
            label: 'Safe Map',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat_rounded),
            label: 'Messages',
          ),
        ],
      ),
    );
  }

  // ── Home Tab ────────────────────────────────────────────────────────────────
  Widget _buildHomeTab() {
    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildWeatherCard(),
            const SizedBox(height: 12),
            _buildSOSButton(),
            const SizedBox(height: 12),
            _buildQuickActions(),
            const SizedBox(height: 16),
            _buildNearbyResources(),
            const SizedBox(height: 16),
            _buildNearbyHospitals(),
            const SizedBox(height: 16),
            _buildRecentAlerts(),
          ],
        ),
      ),
    );
  }

  Widget _buildWeatherCard() {
    if (_weatherLoading) {
      return Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: const SizedBox(
          height: 140,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    final w = _weatherData;
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            colors: [Color(0xFF1565C0), Color(0xFF1E88E5), Color(0xFF42A5F5)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.wb_sunny_rounded,
                  color: Colors.white70,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  w != null
                      ? 'Weather Near You • ${w['city'] ?? 'Your Location'}'
                      : 'Weather Near You',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                if (w?['mock'] == true)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Demo',
                      style: TextStyle(color: Colors.white70, fontSize: 10),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  w != null ? '${w['temp']}°C' : '--°C',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    height: 1,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        w?['condition'] ?? 'Unavailable',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        'Feels like ${w?['feels_like'] ?? '--'}°C',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _weatherStat(
                  Icons.water_drop_rounded,
                  '${w?['humidity'] ?? '--'}%',
                  'Humidity',
                ),
                _weatherStat(
                  Icons.air_rounded,
                  '${w?['wind_speed'] ?? '--'} km/h',
                  'Wind',
                ),
                _weatherStat(
                  Icons.visibility_rounded,
                  '${w?['visibility'] ?? '--'} km',
                  'Visibility',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _weatherStat(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, color: Colors.white70, size: 16),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        ),
      ],
    );
  }

  Widget _buildSOSButton() {
    return AnimatedBuilder(
      animation: _sosPulse,
      builder: (context, _) => GestureDetector(
        onTap: _showSOSDialog,
        child: Container(
          height: 100,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              colors: [Color(0xFFB71C1C), Color(0xFFD32F2F), Color(0xFFEF5350)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.red.withOpacity(
                  _sosActive ? 0.3 + _sosPulse.value * 0.3 : 0.25,
                ),
                blurRadius: _sosActive ? 24 : 12,
                spreadRadius: _sosActive ? 3 : 1,
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.sos_rounded,
                  color: Colors.white,
                  size: 32,
                ),
              ),
              const SizedBox(width: 16),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SOS EMERGENCY',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Text(
                    _sosActive
                        ? '✅ Alert Sent! Help is coming...'
                        : 'Tap to request immediate help',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.85),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Quick Actions',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _actionTile(
                icon: _locationSharing
                    ? Icons.location_off_rounded
                    : Icons.share_location_rounded,
                label: _locationSharing ? 'Stop\nSharing' : 'Share\nLocation',
                color: _locationSharing ? Colors.red : AppTheme.primary,
                onTap: _toggleLocationSharing,
                subtitle: _locationSharing
                    ? 'Broadcasting'
                    : 'Share with teams',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _actionTile(
                icon: Icons.phone_rounded,
                label: 'Emergency\nCall',
                color: Colors.orange,
                onTap: () => launchUrl(Uri.parse('tel:112')),
                subtitle: 'Dial 112',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _actionTile(
                icon: Icons.help_outline_rounded,
                label: 'Submit\nRequest',
                color: AppTheme.success,
                onTap: _showHelpRequestSheet,
                subtitle: 'Need supplies?',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    required String subtitle,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 9, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNearbyResources() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Nearby Help Centers', Icons.place_rounded),
        const SizedBox(height: 8),
        if (_resourcesLoading)
          const Center(child: CircularProgressIndicator())
        else if (_safeZones.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: Text('No help centers found nearby')),
            ),
          )
        else
          ..._safeZones.map(
            (z) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: _zoneColor(
                    z['type'] ?? '',
                  ).withOpacity(0.15),
                  child: Icon(
                    _zoneIcon(z['type'] ?? ''),
                    color: _zoneColor(z['type'] ?? ''),
                    size: 20,
                  ),
                ),
                title: Text(
                  z['name'] ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(z['type'] ?? ''),
                trailing: z['contact'] != null
                    ? IconButton(
                        icon: const Icon(
                          Icons.call_rounded,
                          color: AppTheme.success,
                        ),
                        onPressed: () =>
                            launchUrl(Uri.parse('tel:${z['contact']}')),
                      )
                    : null,
              ),
            ),
          ),
      ],
    );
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
        _sectionHeader('Nearby Hospitals (5 Nearest)', Icons.local_hospital_rounded),
        const SizedBox(height: 8),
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

  Widget _buildRecentAlerts() {
    final dp = context.watch<DisasterProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Active Disaster Alerts', Icons.warning_amber_rounded),
        const SizedBox(height: 8),
        if (dp.activeDisasters.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: Text('No active disasters at present')),
            ),
          )
        else
          ...dp.activeDisasters
              .take(3)
              .map(
                (d) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0x1FEF5350),
                      child: Icon(
                        Icons.warning_rounded,
                        color: Colors.red,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      '${d.type} • ${d.name}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${d.latitude.toStringAsFixed(3)}, ${d.longitude.toStringAsFixed(3)} • ${d.radiusKm} km radius',
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Active',
                        style: TextStyle(
                          color: Colors.red,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ],
    );
  }

  // ── My Requests Tab ─────────────────────────────────────────────────────────
  Widget _buildMyRequestsTab() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: _myRequests.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 100),
                Center(
                  child: Column(
                    children: [
                      Icon(Icons.inbox_rounded, size: 64, color: Colors.grey),
                      SizedBox(height: 12),
                      Text(
                        'No help requests yet',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: _myRequests.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _buildRequestCard(_myRequests[i]),
            ),
    );
  }

  Widget _buildRequestCard(RequestModel r) {
    final statusColor = r.status == 'Completed'
        ? AppTheme.success
        : r.status == 'In Progress'
        ? AppTheme.info
        : r.status == 'Assigned'
        ? AppTheme.accent
        : AppTheme.warning;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => RequestDetailScreen(request: r),
            ),
          );
        },
        leading: CircleAvatar(
          backgroundColor: statusColor.withOpacity(0.15),
          child: Icon(Icons.sos_rounded, color: statusColor, size: 20),
        ),
        title: Text(
          r.needType,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              r.description.isEmpty ? 'No description' : r.description,
              style: const TextStyle(fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                r.status,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        trailing: Text(
          '${r.peopleCount} people',
          style: const TextStyle(color: Colors.grey, fontSize: 11),
        ),
      ),
    );
  }

  // ── Map Tab ──────────────────────────────────────────────────────────────────
  Widget _buildMapTab() {
    final dp = context.watch<DisasterProvider>();
    final lp = context.watch<LocationProvider>();
    final citizenLoc = lp.currentLocation ?? _userLocation;

    final filteredUsers = dp.otherUsers.where((u) {
      final role = u['role'] as String?;
      if (role != 'volunteer') return true;
      if (citizenLoc == null) return false;
      final lat = u['latitude'] as double?;
      final lng = u['longitude'] as double?;
      if (lat == null || lng == null) return false;
      final dist = Geolocator.distanceBetween(
        citizenLoc.latitude,
        citizenLoc.longitude,
        lat,
        lng,
      );
      return dist <= 50000; // 50km in meters
    }).toList();

    return Stack(
      children: [
        DisasterMapWidget(
          disasters: dp.disasters,
          userLocation: citizenLoc,
          otherUsers: filteredUsers,
          safeZones: _safeZones,
          hospitals: _hospitals,
        ),
        Positioned(
          bottom: 16,
          left: 16,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _legendItem(Colors.red, 'Disaster Area'),
                  _legendItem(Colors.green, 'Safe Zone'),
                  _legendItem(Colors.blue, 'Hospital'),
                  _legendItem(Colors.orange, 'Food Center'),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _legendItem(Color color, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────
  Widget _sectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppTheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Color _zoneColor(String type) {
    if (type.contains('Hospital')) return Colors.blue;
    if (type.contains('Food')) return Colors.orange;
    if (type.contains('NGO')) return Colors.purple;
    return Colors.green;
  }

  IconData _zoneIcon(String type) {
    if (type.contains('Hospital')) return Icons.local_hospital_rounded;
    if (type.contains('Food')) return Icons.restaurant_rounded;
    if (type.contains('NGO')) return Icons.volunteer_activism_rounded;
    return Icons.shield_rounded;
  }
}
