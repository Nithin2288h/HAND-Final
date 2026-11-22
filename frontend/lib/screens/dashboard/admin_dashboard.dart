import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/disaster_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/location_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/disaster_map_widget.dart';
import '../../core/theme.dart';
import '../../services/api_service.dart';
import '../../services/prediction_api_service.dart';
import 'create_disaster_screen.dart';
import 'ai_prediction_screen.dart';
import '../messaging_screen.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int _navIndex = 0;
  bool _allocating = false;
  List<Map<String, dynamic>> _hospitals = [];
  bool _hospitalsLoading = true;
  bool _aiPredictLoading = false;
  Map<String, dynamic>? _aiRiskPredictions;
  String? _aiLocationName;

  @override
  void initState() {
    super.initState();
    _fetchHospitals();
    _runRealtimeAIPrediction();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      if (auth.user != null) {
        context.read<LocationProvider>().startTracking(auth.user!.id);
      }
      context.read<DisasterProvider>()
        ..fetchDisasters()
        ..fetchStats()
        ..listenToSocket();
      context.read<NotificationProvider>()
        ..fetchNotifications()
        ..listenToSocket();
    });
  }

  Future<void> _runAllocation() async {
    setState(() => _allocating = true);
    try {
      final res = await ApiService.post('/allocate', {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'Allocation complete'),
            backgroundColor: AppTheme.success,
          ),
        );
        context.read<DisasterProvider>().fetchStats();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: AppTheme.danger),
        );
      }
    }
    if (mounted) setState(() => _allocating = false);
  }

  Future<void> _handleRefresh({bool showToast = false}) async {
    await Future.wait([
      _fetchHospitals(),
      _runRealtimeAIPrediction(),
      context.read<DisasterProvider>().fetchDisasters(),
      context.read<DisasterProvider>().fetchStats(),
      context.read<NotificationProvider>().fetchNotifications(),
    ]);
    if (showToast && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Dashboard updated'),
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
      
      if ((lat == null || lon == null) && mounted) {
        final loc = context.read<LocationProvider>().currentLocation;
        lat = loc?.latitude;
        lon = loc?.longitude;
      }

      if ((lat == null || lon == null) && mounted) {
        final user = context.read<AuthProvider>().user;
        lat = user?.latitude;
        lon = user?.longitude;
      }
      
      lat ??= 18.5204; // Pune fallback
      lon ??= 73.8567;

      final resp = await ApiService.get(
        '/hospitals?lat=$lat&lon=$lon',
      );
      if (mounted) {
        _hospitals = List<Map<String, dynamic>>.from(resp['hospitals'] as List);
      }
    } catch (_) {}
    if (mounted) setState(() => _hospitalsLoading = false);
  }

  Future<void> _runRealtimeAIPrediction() async {
    if (mounted) setState(() => _aiPredictLoading = true);
    try {
      final pos = await _getPosition();
      double? lat = pos?.latitude;
      double? lon = pos?.longitude;
      
      if ((lat == null || lon == null) && mounted) {
        final loc = context.read<LocationProvider>().currentLocation;
        lat = loc?.latitude;
        lon = loc?.longitude;
      }

      if ((lat == null || lon == null) && mounted) {
        final user = context.read<AuthProvider>().user;
        lat = user?.latitude;
        lon = user?.longitude;
      }
      
      lat ??= 18.5204; // Pune fallback
      lon ??= 73.8567;

      // Fetch live weather parameters
      final weatherRes = await PredictionApiService.fetchWeather(lat, lon);
      if (weatherRes['success'] == true) {
        final weather = weatherRes['data'] as Map<String, dynamic>;
        _aiLocationName = weather['city']?.toString();
        if (_aiLocationName == null || _aiLocationName!.isEmpty) {
          _aiLocationName = weather['district']?.toString();
        }
        if (_aiLocationName == null || _aiLocationName!.isEmpty) {
          _aiLocationName = 'Current Location';
        }
        
        // Prepare inputs for prediction
        final Map<String, dynamic> inputs = {
          'latitude': lat,
          'longitude': lon,
          'temperature': weather['temperature'] ?? 25.0,
          'humidity': weather['humidity'] ?? 60.0,
          'rainfall': weather['rainfall'] ?? 0.0,
          'wind_speed': weather['wind_speed'] ?? 10.0,
          'pressure': weather['pressure'] ?? 1013.0,
          'season': weather['season'] ?? 'Monsoon',
          'month': weather['month'] ?? 6,
          'country': weather['country'] ?? 'India',
          'state': weather['state'] ?? '',
          'district': weather['district'] ?? '',
          'city': weather['city'] ?? ''
        };
        
        // Execute prediction
        final predictRes = await PredictionApiService.predictRisk(inputs);
        if (predictRes['success'] != false && mounted) {
          _aiRiskPredictions = predictRes;
        }
      }
    } catch (e) {
      debugPrint('Real-time AI Prediction error: $e');
    }
    if (mounted) {
      setState(() => _aiPredictLoading = false);
    }
  }

  Future<Position?> _getPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 5),
        ),
      );
    } catch (_) {
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dp = context.watch<DisasterProvider>();

    return AppShell(
      title: 'Admin Command Center',
      onRefresh: _handleRefresh,
      body: IndexedStack(
        index: _navIndex,
        children: [
          _buildOverview(dp),
          _buildMapTab(dp),
          _buildDisastersTab(dp),
          const MessagingScreen(),
        ],
      ),
      bottomNav: BottomNavigationBar(
        currentIndex: _navIndex,
        onTap: (i) => setState(() => _navIndex = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_rounded),
            label: 'Overview',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.map_rounded),
            label: 'Live Map',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.warning_amber_rounded),
            label: 'Disasters',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat_rounded),
            label: 'Messages',
          ),
        ],
      ),
      fab: _navIndex == 2
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CreateDisasterScreen()),
              ).then((_) => dp.fetchDisasters()),
              icon: const Icon(Icons.add),
              label: const Text('New Disaster'),
              backgroundColor: AppTheme.danger,
            )
          : null,
    );
  }

  Widget _buildOverview(DisasterProvider dp) {
    final stats = dp.stats;
    if (stats == null) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            Text(
              'Dashboard Overview',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            GridView(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 150,
              ),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _StatCard(
                  'Active Disasters',
                  '${stats['activeDisasters']}',
                  Icons.warning_amber_rounded,
                  AppTheme.danger,
                  onTap: () => _showActiveDisastersSheet(context, dp),
                ),
                _StatCard(
                  'Pending Requests',
                  '${stats['pendingRequests']}',
                  Icons.pending_actions_rounded,
                  AppTheme.warning,
                  onTap: () => _showPendingRequestsSheet(context),
                ),
                _StatCard(
                  'Resources Available',
                  '${stats['totalResources']}',
                  Icons.inventory_2_rounded,
                  AppTheme.success,
                  onTap: () => _showResourcesSheet(context),
                ),
                _StatCard(
                  'Total Volunteers',
                  '${stats['totalVolunteers']}',
                  Icons.group_rounded,
                  AppTheme.primary,
                  onTap: () => _showVolunteersSheet(context),
                ),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _allocating ? null : _runAllocation,
                icon: _allocating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.auto_fix_high_rounded),
                label: Text(
                  _allocating
                      ? 'Running Allocation...'
                      : 'Run Resource Allocation Engine',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            _buildAIRiskPanel(),
            Text(
              'Active Disasters',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            ...dp.activeDisasters
                .take(5)
                .map(
                  (d) => _DisasterListTile(
                    d,
                    onStatusToggle: () {
                      dp
                          .updateStatus(d.id, d.isActive ? 'Closed' : 'Active')
                          .then((_) => dp.fetchDisasters());
                    },
                  ),
                ),
            const SizedBox(height: 24),
            _buildNearbyHospitals(),
          ],
        ),
      ),
    );
  }

  Widget _buildMapTab(DisasterProvider dp) {
    final lp = context.watch<LocationProvider>();
    return dp.isLoading
        ? const Center(child: CircularProgressIndicator())
        : DisasterMapWidget(
            disasters: dp.disasters,
            userLocation: lp.currentLocation,
            otherUsers: dp.otherUsers,
            hospitals: _hospitals,
          );
  }

  Widget _buildDisastersTab(DisasterProvider dp) {
    return dp.isLoading
        ? const Center(child: CircularProgressIndicator())
        : dp.disasters.isEmpty
        ? Center(
            child: RefreshIndicator(
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 100),
                  Center(child: Text('No disasters found')),
                ],
              ),
            ),
          )
        : RefreshIndicator(
            onRefresh: _handleRefresh,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: dp.disasters.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _DisasterListTile(
                dp.disasters[i],
                onStatusToggle: () {
                  final d = dp.disasters[i];
                  dp
                      .updateStatus(d.id, d.isActive ? 'Closed' : 'Active')
                      .then((_) => dp.fetchDisasters());
                },
              ),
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
                        backgroundColor: Colors.blue.withValues(alpha: 0.12),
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
                                    color: Colors.green.withValues(alpha: 0.1),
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

  Widget _buildAIRiskPanel() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2A3A) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.blue.withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.psychology_rounded,
                  color: Colors.blue,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AI Disaster Risk Index',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.blue.shade900,
                      ),
                    ),
                    Text(
                      _aiLocationName != null ? 'Region: $_aiLocationName' : 'Detecting current region...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.blue),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AiPredictionScreen()),
                  ).then((_) => _runRealtimeAIPrediction());
                },
                tooltip: 'Open AI Prediction Center',
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_aiPredictLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    CircularProgressIndicator(strokeWidth: 3),
                    SizedBox(height: 12),
                    Text(
                      'Running multi-model risk projections...',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            )
          else if (_aiRiskPredictions == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    const Text('Unable to query risk models.', style: TextStyle(color: Colors.grey)),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: _runRealtimeAIPrediction,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Retry Projections'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            _buildRiskMetricsRow(),
        ],
      ),
    );
  }

  Widget _buildRiskMetricsRow() {
    final res = _aiRiskPredictions!;
    final probs = res['predictions'] as Map<String, dynamic>;
    final levels = res['risk_levels'] as Map<String, dynamic>;
    
    final disasterKeys = ['flood', 'cyclone', 'fire', 'landslide', 'drought'];

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: disasterKeys.map((key) {
        final int val = probs[key] ?? 0;
        final String risk = levels[key] ?? 'Low';
        Color color = val >= 70 
            ? AppTheme.danger 
            : (val >= 35 ? AppTheme.warning : AppTheme.success);
        
        return Expanded(
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  key.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Colors.grey,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: CircularProgressIndicator(
                      value: val / 100.0,
                      backgroundColor: Colors.grey.withValues(alpha: 0.1),
                      color: color,
                      strokeWidth: 3.5,
                    ),
                  ),
                  Text(
                    '$val%',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    risk,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  void _showActiveDisastersSheet(BuildContext context, DisasterProvider dp) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final active = dp.activeDisasters;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          expand: false,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF152232) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.grey[700] : Colors.grey[300],
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: AppTheme.danger),
                      const SizedBox(width: 8),
                      Text(
                        'Active Disasters',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: active.isEmpty
                        ? const Center(child: Text('No active disasters at the moment'))
                        : ListView.separated(
                            controller: scrollController,
                            itemCount: active.length,
                            separatorBuilder: (_, __) => const Divider(),
                            itemBuilder: (context, idx) {
                              final d = active[idx];
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: CircleAvatar(
                                  backgroundColor: AppTheme.severityColor(d.severity).withValues(alpha: 0.1),
                                  child: Icon(Icons.warning_rounded, color: AppTheme.severityColor(d.severity)),
                                ),
                                title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text('${d.type} • Severity: ${d.severity} • Radius: ${d.radiusKm}km'),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppTheme.danger.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'Active',
                                    style: TextStyle(color: AppTheme.danger, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showPendingRequestsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          expand: false,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF152232) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.all(16.0),
              child: FutureBuilder<Map<String, dynamic>>(
                future: ApiService.get('/requests?status=Pending'),
                builder: (context, snapshot) {
                  Widget content;
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    content = const Center(child: CircularProgressIndicator());
                  } else if (snapshot.hasError) {
                    content = Center(child: Text('Error loading requests: ${snapshot.error}'));
                  } else {
                    final list = (snapshot.data?['requests'] as List? ?? []);
                    if (list.isEmpty) {
                      content = const Center(child: Text('No pending help requests'));
                    } else {
                      content = ListView.separated(
                        controller: scrollController,
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const Divider(),
                        itemBuilder: (context, idx) {
                          final req = list[idx];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.warning.withValues(alpha: 0.1),
                              child: const Icon(Icons.help_center_rounded, color: AppTheme.warning),
                            ),
                            title: Text('Need: ${req['needType'] ?? req['need_type']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('People: ${req['peopleCount'] ?? req['people_count']} • Urgency: ${req['urgency']}\nDescription: ${req['description'] ?? 'None'}'),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppTheme.warning.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('Pending', style: TextStyle(color: AppTheme.warning, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          );
                        },
                      );
                    }
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 5,
                          decoration: BoxDecoration(
                            color: isDark ? Colors.grey[700] : Colors.grey[300],
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(Icons.pending_actions_rounded, color: AppTheme.warning),
                          const SizedBox(width: 8),
                          Text(
                            'Pending Help Requests',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(child: content),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  void _showResourcesSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          expand: false,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF152232) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.all(16.0),
              child: FutureBuilder<Map<String, dynamic>>(
                future: ApiService.get('/resources'),
                builder: (context, snapshot) {
                  Widget content;
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    content = const Center(child: CircularProgressIndicator());
                  } else if (snapshot.hasError) {
                    content = Center(child: Text('Error loading resources: ${snapshot.error}'));
                  } else {
                    final list = (snapshot.data?['resources'] as List? ?? [])
                        .where((r) => r['status'] == 'Available')
                        .toList();
                    if (list.isEmpty) {
                      content = const Center(child: Text('No available resources at NGO'));
                    } else {
                      content = ListView.separated(
                        controller: scrollController,
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const Divider(),
                        itemBuilder: (context, idx) {
                          final res = list[idx];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.success.withValues(alpha: 0.1),
                              child: const Icon(Icons.inventory_2_rounded, color: AppTheme.success),
                            ),
                            title: Text(res['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('Type: ${res['type']} • Quantity: ${res['quantity']} ${res['unit'] ?? ''}'),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppTheme.success.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(res['status'] ?? 'Available', style: const TextStyle(color: AppTheme.success, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          );
                        },
                      );
                    }
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 5,
                          decoration: BoxDecoration(
                            color: isDark ? Colors.grey[700] : Colors.grey[300],
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(Icons.inventory_2_rounded, color: AppTheme.success),
                          const SizedBox(width: 8),
                          Text(
                            'NGO Available Resources',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(child: content),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  void _showVolunteersSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          minChildSize: 0.4,
          expand: false,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF152232) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.all(16.0),
              child: FutureBuilder<Map<String, dynamic>>(
                future: ApiService.get('/volunteers'),
                builder: (context, snapshot) {
                  Widget content;
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    content = const Center(child: CircularProgressIndicator());
                  } else if (snapshot.hasError) {
                    content = Center(child: Text('Error loading volunteers: ${snapshot.error}'));
                  } else {
                    final list = (snapshot.data?['volunteers'] as List? ?? []);
                    if (list.isEmpty) {
                      content = const Center(child: Text('No volunteers registered'));
                    } else {
                      content = ListView.separated(
                        controller: scrollController,
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const Divider(),
                        itemBuilder: (context, idx) {
                          final vol = list[idx];
                          final isAvail = vol['isAvailable'] == 1 || vol['is_available'] == 1;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                              child: const Icon(Icons.group_rounded, color: AppTheme.primary),
                            ),
                            title: Text(vol['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('Email: ${vol['email']}\nPhone: ${vol['phone'] ?? 'N/A'} • Status: ${vol['eligibilityStatus'] ?? vol['eligibility_status'] ?? 'Eligible'}'),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: isAvail ? AppTheme.success.withValues(alpha: 0.15) : Colors.grey.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                isAvail ? 'Available' : 'Busy',
                                style: TextStyle(
                                  color: isAvail ? AppTheme.success : Colors.grey,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    }
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 5,
                          decoration: BoxDecoration(
                            color: isDark ? Colors.grey[700] : Colors.grey[300],
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(Icons.group_rounded, color: AppTheme.primary),
                          const SizedBox(width: 8),
                          Text(
                            'Registered Volunteers',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(child: content),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const _StatCard(this.label, this.value, this.icon, this.color, {this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E2A3A) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}

class _DisasterListTile extends StatelessWidget {
  final dynamic d;
  final VoidCallback onStatusToggle;
  const _DisasterListTile(this.d, {required this.onStatusToggle});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2A3A) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.severityColor(d.severity).withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppTheme.severityColor(d.severity).withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.warning_amber_rounded,
              color: AppTheme.severityColor(d.severity),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${d.type} • ${d.severity} • ${d.radiusKm} km radius',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: d.isActive,
            onChanged: (_) => onStatusToggle(),
            activeTrackColor: AppTheme.success,
          ),
        ],
      ),
    );
  }
}
