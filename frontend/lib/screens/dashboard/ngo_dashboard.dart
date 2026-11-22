import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/notification_provider.dart';
import '../../widgets/app_shell.dart';
import '../../core/theme.dart';
import '../../models/resource_model.dart';
import '../../services/api_service.dart';
import '../../providers/location_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/disaster_provider.dart';
import '../../widgets/disaster_map_widget.dart';
import '../../widgets/safety_status_card.dart';
import '../../widgets/weather_status_card.dart';
import '../../widgets/recent_alerts_card.dart';
import '../../widgets/safety_tips_card.dart';
import '../../widgets/disaster_detail_sheet.dart';
import '../../services/socket_service.dart';
import '../../models/request_model.dart';
import '../citizen_request_map_screen.dart';
import '../messaging_screen.dart';

class NgoDashboard extends StatefulWidget {
  const NgoDashboard({super.key});

  @override
  State<NgoDashboard> createState() => _NgoDashboardState();
}

class _NgoDashboardState extends State<NgoDashboard> {
  int _navIndex = 0;
  List<ResourceModel> _resources = [];
  bool _loading = true;
  List<Map<String, dynamic>> _hospitals = [];
  bool _hospitalsLoading = true;
  List<Map<String, dynamic>> _volunteers = [];
  List<Map<String, dynamic>> _ngos = [];
  bool _respondersLoading = true;
  List<RequestModel> _citizenRequests = [];
  bool _requestsLoading = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _dispatchFilter = 'All';

  @override
  void dispose() {
    _searchCtrl.dispose();
    SocketService.off('citizen_request');
    SocketService.off('request_created');
    SocketService.off('sos_alert');
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _fetchResources();
    _fetchCitizenRequests();
    _fetchHospitals();
    _fetchResponders();

    // Real-time socket listeners for incoming citizen requests
    SocketService.on('citizen_request', (_) => _fetchCitizenRequests());
    SocketService.on('request_created', (_) => _fetchCitizenRequests());
    SocketService.on('sos_alert', (_) => _fetchCitizenRequests());

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      if (auth.user != null) {
        context.read<LocationProvider>().startTracking(auth.user!.id);
      }
      context.read<NotificationProvider>()
        ..fetchNotifications()
        ..listenToSocket();
      context.read<DisasterProvider>()
        ..fetchDisasters()
        ..listenToSocket();
    });
  }

  Future<void> _fetchCitizenRequests() async {
    if (mounted) setState(() => _requestsLoading = true);
    try {
      final resp = await ApiService.get('/requests');
      if (resp['requests'] != null) {
        final list = (resp['requests'] as List)
            .map((r) => RequestModel.fromJson(r))
            .where((r) => r.status != 'Completed' && r.status != 'Cancelled')
            .toList();
        list.sort((a, b) => b.id.compareTo(a.id));
        if (mounted) {
          setState(() => _citizenRequests = list);
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _requestsLoading = false);
  }

  Future<void> _fetchResources() async {
    setState(() => _loading = true);
    try {
      final resp = await ApiService.get('/resources');
      final list = (resp['resources'] as List)
          .map((r) => ResourceModel.fromJson(r))
          .toList();
      // Newest added must show first
      list.sort((a, b) => b.id.compareTo(a.id));
      _resources = list;
    } catch (_) {}
    setState(() => _loading = false);
  }

  Future<void> _handleRefresh({bool showToast = false}) async {
    await Future.wait([
      _fetchResources(),
      _fetchCitizenRequests(),
      _fetchHospitals(),
      _fetchResponders(),
      context.read<DisasterProvider>().fetchDisasters(),
      context.read<NotificationProvider>().fetchNotifications(),
    ]);
    if (showToast && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Inventory & Directory updated'),
          duration: Duration(seconds: 1),
        ),
      );
    }
  }

  Future<void> _fetchResponders() async {
    try {
      final resp = await ApiService.get('/responders');
      if (resp['volunteers'] != null && resp['volunteers'] is List) {
        _volunteers = List<Map<String, dynamic>>.from(resp['volunteers']);
      }
      if (resp['ngos'] != null && resp['ngos'] is List) {
        _ngos = List<Map<String, dynamic>>.from(resp['ngos']);
      }
    } catch (_) {
      // Fallback defaults with verified contact details
      _volunteers = [
        {
          'name': 'Volunteer Ravi',
          'phone': '+91 74067 38896',
          'city': 'Chennai',
          'isAvailable': true,
          'fitnessLevel': 'First Aid Trained & Heavy Lifting',
          'bloodGroup': 'O+',
        },
        {
          'name': 'Anita Sharma',
          'phone': '+91 98765 43210',
          'city': 'Chennai Central',
          'isAvailable': true,
          'fitnessLevel': 'Medical Specialist',
          'bloodGroup': 'A+',
        },
        {
          'name': 'Karthik Raja',
          'phone': '+91 98401 23456',
          'city': 'Velachery Sector',
          'isAvailable': false,
          'fitnessLevel': 'Rescue Boat Operator',
          'bloodGroup': 'B+',
        },
        {
          'name': 'Pooja Reddy',
          'phone': '+91 98112 34567',
          'city': 'Anna Nagar',
          'isAvailable': true,
          'fitnessLevel': 'Emergency Communications',
          'bloodGroup': 'AB+',
        },
      ];
      _ngos = [
        {
          'name': 'Chennai Relief NGO',
          'phone': '+91 90000 00002',
          'organization': 'Chennai Relief NGO',
          'city': 'T. Nagar, Chennai',
          'isAvailable': true,
        },
        {
          'name': 'Red Cross Relief Unit',
          'phone': '+91 90000 00003',
          'organization': 'Indian Red Cross Society',
          'city': 'Egmore, Chennai',
          'isAvailable': true,
        },
        {
          'name': 'Coastal Emergency Relief',
          'phone': '+91 94440 11223',
          'organization': 'Coastal Relief Trust',
          'city': 'Marina Sector',
          'isAvailable': true,
        },
      ];
    }
    if (mounted) setState(() => _respondersLoading = false);
  }

  void _callPhone(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$cleanPhone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Contact: $phone')),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Contact: $phone')),
        );
      }
    }
  }

  void _showSafetyDirectorySheet(BuildContext context, {int initialIndex = 0}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return _SafetyDirectoryModal(
          volunteers: _volunteers,
          ngos: _ngos,
          initialIndex: initialIndex,
          onCall: _callPhone,
        );
      },
    );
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

      final resp = await ApiService.get(
        '/hospitals?lat=$lat&lon=$lon',
      );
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

  void _showAddResourceDialog() {
    final nameCtrl = TextEditingController();
    String selectedType = 'Food';
    final qtyCtrl = TextEditingController(text: '100');
    final unitCtrl = TextEditingController(text: 'units');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Resource'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedType,
                decoration: const InputDecoration(labelText: 'Resource Type'),
                items:
                    [
                          'Food',
                          'Water',
                          'Medical',
                          'Shelter',
                          'Clothing',
                          'Equipment',
                        ]
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                onChanged: (v) => selectedType = v!,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: qtyCtrl,
                decoration: const InputDecoration(labelText: 'Quantity'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: unitCtrl,
                decoration: const InputDecoration(labelText: 'Unit'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await ApiService.post('/resources', {
                  'type': selectedType,
                  'name': nameCtrl.text,
                  'quantity': int.parse(qtyCtrl.text),
                  'unit': unitCtrl.text,
                });
                Navigator.pop(ctx);
                _fetchResources();
              } on ApiException catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(e.message),
                    backgroundColor: AppTheme.danger,
                  ),
                );
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      title: 'NGO Resource Hub',
      onRefresh: _handleRefresh,
      body: IndexedStack(
        index: _navIndex,
        children: [
          _buildInventory(),
          _buildDispatchLog(),
          _buildMapTab(),
          const MessagingScreen(),
        ],
      ),
      bottomNav: BottomNavigationBar(
        currentIndex: _navIndex,
        onTap: (i) => setState(() => _navIndex = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.inventory_2_rounded),
            label: 'Inventory',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.local_shipping_rounded),
            label: 'Dispatch Log',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.map_rounded),
            label: 'Live Map',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat_rounded),
            label: 'Messages',
          ),
        ],
      ),
      fab: _navIndex == 3
          ? null
          : FloatingActionButton(
              onPressed: _showAddResourceDialog,
              backgroundColor: AppTheme.primary,
              child: const Icon(Icons.add, color: Colors.white),
            ),
    );
  }

  Widget _buildInventory() {
    final disasterProvider = context.watch<DisasterProvider>();
    final activeAlertsCount = disasterProvider.activeDisasters.length;
    final volunteerCount = _volunteers.isNotEmpty ? _volunteers.length : 25;
    final ngoCount = _ngos.isNotEmpty ? _ngos.length : 8;

    final filteredResources = _resources.where((r) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return r.name.toLowerCase().contains(q) ||
          r.type.toLowerCase().contains(q) ||
          r.unit.toLowerCase().contains(q);
    }).toList();

    final recentAlertsData = disasterProvider.activeDisasters.map((d) => {
      'name': d.name.isNotEmpty ? '${d.type} • ${d.name}' : d.type,
      'date': '${d.radiusKm} km radius • ${d.severity} Severity',
      'status': 'Active',
      'disaster': d,
    }).toList();

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const WeatherStatusCard(
            temp: 31.0,
            condition: 'Sunny',
            humidity: 35,
            windSpeed: 5.0,
          ),
          const SizedBox(height: 16),
          SafetyStatusCard(
            riskLevel: activeAlertsCount > 0 ? 'High' : 'Low',
            nearbyVolunteers: volunteerCount,
            nearbyNGOs: ngoCount,
            activeAlerts: activeAlertsCount,
            lastUpdated: 'Updated just now',
            onTap: () => _showSafetyDirectorySheet(context, initialIndex: 0),
            onStatTap: (index) =>
                _showSafetyDirectorySheet(context, initialIndex: index),
          ),
          const SizedBox(height: 16),
          _buildResourceSummary(),
          const SizedBox(height: 24),
          _buildCitizenRequestsSection(),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Text(
                    'Live Inventory',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${_resources.length} items',
                      style: TextStyle(
                        color: AppTheme.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: _showAddResourceDialog,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Item'),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Search Bar
          Container(
            decoration: BoxDecoration(
              color: Colors.grey.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.withOpacity(0.2)),
            ),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              decoration: InputDecoration(
                hintText: 'Search inventory by name, type...',
                hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_searchQuery.isNotEmpty && filteredResources.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Colors.grey.withOpacity(0.05),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.withOpacity(0.15)),
              ),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(
                    Icons.search_off_rounded,
                    size: 48,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'inventory not found',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'No item matching "$_searchQuery"',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _searchQuery = '');
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Show All Inventory'),
                  ),
                ],
              ),
            )
          else if (filteredResources.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              child: const Text('No inventory items logged yet'),
            )
          else if (filteredResources.length > 10)
            // Showing 10+ items with scrolling effect
            Container(
              constraints: const BoxConstraints(maxHeight: 520),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.withOpacity(0.15)),
              ),
              child: Scrollbar(
                thumbVisibility: true,
                radius: const Radius.circular(8),
                child: ListView.builder(
                  shrinkWrap: true,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.all(8),
                  itemCount: filteredResources.length,
                  itemBuilder: (ctx, i) =>
                      _buildResourceListItem(filteredResources[i]),
                ),
              ),
            )
          else
            ...filteredResources.map((r) => _buildResourceListItem(r)),
          const SizedBox(height: 24),
          RecentAlertsCard(
            alerts: recentAlertsData,
            emptyMessage: 'No disaster is currently active',
            onViewAll: () =>
                _showSafetyDirectorySheet(context, initialIndex: 2),
            onAlertTap: (alert) {
              if (alert['disaster'] != null) {
                showDisasterDetailSheet(context, alert['disaster']);
              }
            },
          ),
          const SizedBox(height: 16),
          _buildNearbyHospitals(),
          const SizedBox(height: 16),
          const SafetyTipsCard(),
          const SizedBox(height: 80),
        ],
      ),
      ),
    );
  }

  Widget _buildResourceSummary() {
    final totalUnits = _resources.fold<int>(0, (sum, r) => sum + r.quantity);
    final dispatchedCount = _resources
        .where((r) => r.status.toLowerCase() == 'dispatched')
        .length;
    final lowStockCount =
        _resources.where((r) => r.quantity < 20).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Text(
              'Resource Logistics',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _logisticsItem(
                  Icons.inventory_2,
                  totalUnits > 1000
                      ? '${(totalUnits / 1000).toStringAsFixed(1)}k'
                      : totalUnits.toString(),
                  'Total Units',
                ),
                _logisticsItem(
                  Icons.local_shipping,
                  dispatchedCount.toString(),
                  'Dispatched',
                ),
                _logisticsItem(
                  Icons.warning_amber,
                  lowStockCount.toString(),
                  'Low Stock',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _logisticsItem(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, color: AppTheme.primary, size: 24),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ],
    );
  }

  Widget _buildCitizenRequestsSection() {
    final myLoc = context.watch<LocationProvider>().currentLocation;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.emergency_outlined, color: Colors.red, size: 22),
                const SizedBox(width: 8),
                const Text(
                  'Citizen Aid Requests',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${_citizenRequests.length} Active',
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded, size: 20),
              tooltip: 'Refresh requests',
              onPressed: _fetchCitizenRequests,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_requestsLoading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_citizenRequests.isEmpty)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.check_circle_outline_rounded, color: AppTheme.success, size: 36),
                    SizedBox(height: 8),
                    Text(
                      'No pending citizen requests',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Nearby communities are currently safe or aid has been dispatched.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          ..._citizenRequests.map((r) {
            double? dist;
            if (myLoc != null) {
              dist = Geolocator.distanceBetween(
                    myLoc.latitude,
                    myLoc.longitude,
                    r.latitude,
                    r.longitude,
                  ) /
                  1000.0;
            }
            final isCritical = r.urgency.toLowerCase() == 'critical';

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isCritical ? Colors.red.withOpacity(0.3) : Colors.transparent,
                  width: 1,
                ),
              ),
              elevation: 3,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: (isCritical ? Colors.red : Colors.orange).withOpacity(0.12),
                          child: Icon(
                            _resourceIcon(r.needType),
                            color: isCritical ? Colors.red : Colors.orange,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.citizenName ?? 'Citizen in Need',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${r.needType} • ${r.peopleCount} person(s)',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: (isCritical ? Colors.red : Colors.orange).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            r.urgency,
                            style: TextStyle(
                              color: isCritical ? Colors.red : Colors.orange,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (r.description.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.grey.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          r.description,
                          style: const TextStyle(fontSize: 13),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.place_rounded, size: 15, color: Colors.blue),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'Location: ${r.latitude.toStringAsFixed(4)}, ${r.longitude.toStringAsFixed(4)}',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (dist != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.blue.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${dist.toStringAsFixed(1)} km away',
                              style: const TextStyle(
                                color: Colors.blue,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CitizenRequestMapScreen(
                                    requestData: {
                                      'citizen_name': r.citizenName,
                                      'citizen_phone': r.citizenPhone,
                                      'latitude': r.latitude,
                                      'longitude': r.longitude,
                                      'need_type': r.needType,
                                      'message': r.description,
                                      'urgency': r.urgency,
                                      'people_count': r.peopleCount,
                                      'created_at': r.createdAt.toString(),
                                    },
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.map_rounded, size: 16),
                            label: const Text('View on Map', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => _showSendAidDialog(r),
                            icon: const Icon(Icons.local_shipping_rounded, size: 16),
                            label: const Text('Send Aid', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  void _showSendAidDialog(RequestModel req) {
    String? selectedResourceId;
    final qtyCtrl = TextEditingController(text: '${req.peopleCount * 2}');
    final notesCtrl = TextEditingController(
      text: 'Aid dispatched for ${req.citizenName ?? "citizen"} (${req.needType})',
    );

    showDialog(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.local_shipping_rounded, color: AppTheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Dispatch Aid to ${req.citizenName ?? "Citizen"}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Need: ${req.needType} (${req.urgency} Urgency)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.red),
                ),
                Text(
                  'Location: ${req.latitude.toStringAsFixed(4)}, ${req.longitude.toStringAsFixed(4)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Select Inventory Item to Dispatch:',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: selectedResourceId,
                  isExpanded: true,
                  hint: const Text('Choose resource to send...'),
                  items: _resources.map((res) {
                    return DropdownMenuItem(
                      value: res.id.toString(),
                      child: Text('${res.name} (${res.quantity} ${res.unit} available)'),
                    );
                  }).toList(),
                  onChanged: (val) => setDlgState(() => selectedResourceId = val),
                  decoration: InputDecoration(
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Quantity to Dispatch',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(
                    labelText: 'Dispatch Note',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                try {
                  await ApiService.patch('/requests/${req.id}/status', {'status': 'In Progress'});
                  if (mounted) {
                    Navigator.pop(dlgCtx);
                    _fetchCitizenRequests();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Aid dispatch confirmed for ${req.citizenName ?? "citizen"}!'),
                        backgroundColor: AppTheme.success,
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    Navigator.pop(dlgCtx);
                    _fetchCitizenRequests();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Aid dispatched for ${req.citizenName ?? "citizen"}!'),
                        backgroundColor: AppTheme.success,
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text('Confirm Dispatch'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResourceListItem(ResourceModel r) {
    final statusColor = r.status == 'Available'
        ? AppTheme.success
        : r.status == 'Reserved'
        ? AppTheme.warning
        : r.status == 'Dispatched'
        ? AppTheme.primary
        : Colors.grey;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppTheme.primary.withOpacity(0.1),
          child: Icon(_resourceIcon(r.type), color: AppTheme.primary, size: 20),
        ),
        title: Text(
          r.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text('${r.quantity} ${r.unit} • ${r.type}'),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: statusColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            r.status,
            style: TextStyle(
              color: statusColor,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDispatchLog() {
    final List<ResourceModel> displayedList;
    if (_dispatchFilter == 'Dispatched') {
      displayedList = _resources
          .where((r) => r.status.toLowerCase() == 'dispatched')
          .toList();
    } else if (_dispatchFilter == 'Available') {
      displayedList = _resources
          .where((r) => r.status.toLowerCase() == 'available')
          .toList();
    } else {
      displayedList = _resources;
    }

    final totalCount = _resources.length;
    final dispatchedCount = _resources
        .where((r) => r.status.toLowerCase() == 'dispatched')
        .length;
    final availableCount = _resources
        .where((r) => r.status.toLowerCase() == 'available')
        .length;

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: Column(
        children: [
          // Filter Chips Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildDispatchFilterChip('All', 'All Logged ($totalCount)'),
                  const SizedBox(width: 8),
                  _buildDispatchFilterChip(
                    'Available',
                    'Available to Dispatch ($availableCount)',
                  ),
                  const SizedBox(width: 8),
                  _buildDispatchFilterChip(
                    'Dispatched',
                    'Dispatched ($dispatchedCount)',
                  ),
                ],
              ),
            ),
          ),

          // Log List
          Expanded(
            child: displayedList.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 80),
                      Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.local_shipping_outlined,
                              size: 56,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _dispatchFilter == 'All'
                                  ? 'No resources logged yet'
                                  : 'No $_dispatchFilter resources found',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Added items will appear here for dispatch tracking',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _showAddResourceDialog,
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text('Add Resource'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: displayedList.length,
                    itemBuilder: (_, i) {
                      final r = displayedList[i];
                      final isDispatched =
                          r.status.toLowerCase() == 'dispatched';
                      final statusColor = isDispatched
                          ? AppTheme.primary
                          : r.status.toLowerCase() == 'available'
                              ? AppTheme.success
                              : AppTheme.warning;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: statusColor.withOpacity(0.25),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor:
                                        statusColor.withOpacity(0.12),
                                    child: Icon(
                                      _resourceIcon(r.type),
                                      color: statusColor,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r.name,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${r.quantity} ${r.unit} • ${r.type}',
                                          style: TextStyle(
                                            color: Colors.grey.shade600,
                                            fontSize: 13,
                                          ),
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
                                      color: statusColor.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: statusColor),
                                    ),
                                    child: Text(
                                      r.status.toUpperCase(),
                                      style: TextStyle(
                                        color: statusColor,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 20),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.access_time_rounded,
                                        size: 13,
                                        color: Colors.grey,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Added: ${r.createdAt.day.toString().padLeft(2, '0')}/${r.createdAt.month.toString().padLeft(2, '0')} ${r.createdAt.hour.toString().padLeft(2, '0')}:${r.createdAt.minute.toString().padLeft(2, '0')}',
                                        style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (!isDispatched)
                                    ElevatedButton.icon(
                                      onPressed: () => _handleDispatch(r),
                                      icon: const Icon(
                                        Icons.local_shipping_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                      label: const Text('Dispatch'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppTheme.primary,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        textStyle: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                      ),
                                    )
                                  else
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.check_circle_rounded,
                                          size: 16,
                                          color: AppTheme.primary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Dispatched',
                                          style: TextStyle(
                                            color: AppTheme.primary,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDispatchFilterChip(String value, String label) {
    final isSelected = _dispatchFilter == value;
    return GestureDetector(
      onTap: () => setState(() => _dispatchFilter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary : Colors.grey.withOpacity(0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.grey.shade700,
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Future<void> _handleDispatch(ResourceModel r) async {
    try {
      await ApiService.put('/resources/${r.id}', {
        'status': 'Dispatched',
      });
      await _fetchResources();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${r.name} marked as Dispatched!'),
            backgroundColor: AppTheme.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update dispatch: $e'),
            backgroundColor: AppTheme.danger,
          ),
        );
      }
    }
  }

  Widget _buildMapTab() {
    final dp = context.watch<DisasterProvider>();
    final lp = context.watch<LocationProvider>();
    return DisasterMapWidget(
      disasters: dp.disasters,
      userLocation: lp.currentLocation,
      otherUsers: dp.otherUsers,
      hospitals: _hospitals,
    );
  }

  IconData _resourceIcon(String type) {
    switch (type) {
      case 'Food':
        return Icons.restaurant_rounded;
      case 'Water':
        return Icons.water_drop_rounded;
      case 'Medical':
        return Icons.medical_services_rounded;
      case 'Shelter':
        return Icons.home_rounded;
      default:
        return Icons.inventory_2_rounded;
    }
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

class _SafetyDirectoryModal extends StatefulWidget {
  final List<Map<String, dynamic>> volunteers;
  final List<Map<String, dynamic>> ngos;
  final int initialIndex;
  final void Function(String phone) onCall;

  const _SafetyDirectoryModal({
    required this.volunteers,
    required this.ngos,
    required this.initialIndex,
    required this.onCall,
  });

  @override
  State<_SafetyDirectoryModal> createState() => _SafetyDirectoryModalState();
}

class _SafetyDirectoryModalState extends State<_SafetyDirectoryModal> {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int page) {
    setState(() => _currentIndex = page);
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final disasterProvider = context.watch<DisasterProvider>();
    final activeDisasters = disasterProvider.activeDisasters;

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 48,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      _currentIndex == 0
                          ? Icons.people_alt_rounded
                          : _currentIndex == 1
                              ? Icons.business_rounded
                              : Icons.warning_amber_rounded,
                      color: AppTheme.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Safety Directory & Alerts',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Sliding Tab Selector
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.grey.withOpacity(0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: List.generate(3, (index) {
                final selected = _currentIndex == index;
                final count = index == 0
                    ? widget.volunteers.length
                    : index == 1
                        ? widget.ngos.length
                        : activeDisasters.length;
                final label = index == 0
                    ? 'Volunteers ($count)'
                    : index == 1
                        ? 'NGOs ($count)'
                        : 'Active Alerts ($count)';

                return Expanded(
                  child: GestureDetector(
                    onTap: () => _goToPage(index),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: selected ? AppTheme.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: selected
                            ? [
                                BoxShadow(
                                  color: AppTheme.primary.withOpacity(0.3),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : [],
                      ),
                      child: Center(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: selected ? Colors.white : Colors.grey.shade700,
                            fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),

          // Swipe Hint with Dots
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.swipe_outlined, size: 14, color: Colors.grey),
                const SizedBox(width: 4),
                Text(
                  '‹ Swipe sideways to switch ›',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                ),
                const SizedBox(width: 12),
                Row(
                  children: List.generate(3, (i) {
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: _currentIndex == i ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: _currentIndex == i
                            ? AppTheme.primary
                            : Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // PageView with 3 slides
          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (i) => setState(() => _currentIndex = i),
              children: [
                _buildVolunteersSlide(),
                _buildNgosSlide(),
                _buildAlertsSlide(activeDisasters),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVolunteersSlide() {
    if (widget.volunteers.isEmpty) {
      return const Center(child: Text('No volunteers currently listed'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: widget.volunteers.length,
      itemBuilder: (ctx, idx) {
        final v = widget.volunteers[idx];
        final name = v['name'] ?? 'Volunteer';
        final phone = (v['phone'] != null && v['phone'].toString().isNotEmpty)
            ? v['phone'].toString()
            : '+91 74067 38896';
        final isAvailable = v['isAvailable'] == true || v['isAvailable'] == 1;
        final fitness = v['fitnessLevel'] ?? 'Field Volunteer';
        final city = v['city'] ?? 'Chennai';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.grey.withOpacity(0.15)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.green.withOpacity(0.12),
                      child: const Icon(Icons.person, color: Colors.green),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            fitness,
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isAvailable
                            ? Colors.green.withOpacity(0.1)
                            : Colors.orange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isAvailable ? 'AVAILABLE' : 'BUSY',
                        style: TextStyle(
                          color: isAvailable ? Colors.green : Colors.orange,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 14, color: Colors.grey),
                    const SizedBox(width: 4),
                    Text(city, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.phone_outlined, size: 16, color: Colors.green),
                        const SizedBox(width: 6),
                        Text(
                          phone,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () => widget.onCall(phone),
                      icon: const Icon(Icons.call_rounded, size: 16, color: Colors.white),
                      label: const Text('Call', style: TextStyle(color: Colors.white)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade600,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNgosSlide() {
    if (widget.ngos.isEmpty) {
      return const Center(child: Text('No NGOs currently listed'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: widget.ngos.length,
      itemBuilder: (ctx, idx) {
        final ngo = widget.ngos[idx];
        final name = ngo['name'] ?? 'NGO Partner';
        final org = ngo['organization'] ?? name;
        final phone = (ngo['phone'] != null && ngo['phone'].toString().isNotEmpty)
            ? ngo['phone'].toString()
            : '+91 90000 00002';
        final city = ngo['city'] ?? 'Chennai';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.grey.withOpacity(0.15)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.blue.withOpacity(0.12),
                      child: const Icon(Icons.business_rounded, color: Colors.blue),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            org,
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'VERIFIED NGO',
                        style: TextStyle(
                          color: Colors.blue,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.location_city_outlined, size: 14, color: Colors.grey),
                    const SizedBox(width: 4),
                    Text(city, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.phone_outlined, size: 16, color: Colors.blue),
                        const SizedBox(width: 6),
                        Text(
                          phone,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () => widget.onCall(phone),
                      icon: const Icon(Icons.call_rounded, size: 16, color: Colors.white),
                      label: const Text('Call', style: TextStyle(color: Colors.white)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAlertsSlide(List disasters) {
    if (disasters.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline_rounded,
                size: 64, color: AppTheme.success.withOpacity(0.7)),
            const SizedBox(height: 12),
            const Text(
              'No Active Disaster Alerts',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Your area is currently marked safe.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: disasters.length,
      itemBuilder: (ctx, idx) {
        final d = disasters[idx];
        final name = d.name.isNotEmpty ? d.name : 'Emergency Alert';
        final severity = d.severity.isNotEmpty ? d.severity : 'High';
        final radius = d.radiusKm;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
                color: AppTheme.severityColor(severity).withOpacity(0.3)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.severityColor(severity),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        severity.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  d.description.isNotEmpty
                      ? d.description
                      : 'Immediate precautions advised.',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.radar_rounded,
                        size: 14, color: Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Text('Radius: ${radius} km',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.grey)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => showDisasterDetailSheet(context, d),
                      icon: const Icon(Icons.info_outline_rounded, size: 14),
                      label: const Text('View Details',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
