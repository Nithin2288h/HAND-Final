import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import '../core/theme.dart';
import '../providers/emergency_provider.dart';

class CitizenRequestMapScreen extends StatefulWidget {
  final EmergencyAlert? alert;
  final Map<String, dynamic>? requestData;

  const CitizenRequestMapScreen({
    super.key,
    this.alert,
    this.requestData,
  });

  @override
  State<CitizenRequestMapScreen> createState() => _CitizenRequestMapScreenState();
}

class _CitizenRequestMapScreenState extends State<CitizenRequestMapScreen> with SingleTickerProviderStateMixin {
  final MapController _mapController = MapController();
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  Position? _myPosition;
  double? _distanceKm;

  late String _citizenName;
  String? _citizenPhone;
  late LatLng _targetLocation;
  late String _needType;
  late String _description;
  late String _urgency;
  int _peopleCount = 1;
  String? _timestamp;

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.85, end: 1.25).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _parseRequestDetails();
    _fetchMyPosition();
  }

  void _parseRequestDetails() {
    if (widget.alert != null) {
      final a = widget.alert!;
      _citizenName = a.citizenName;
      _citizenPhone = a.citizenPhone;
      _targetLocation = a.location;
      _needType = a.alertType;
      _description = a.message.isNotEmpty ? a.message : 'Immediate aid requested';
      _urgency = a.urgency ?? 'Critical';
      _peopleCount = a.peopleCount ?? 1;
      _timestamp = a.timestamp.toString();
    } else if (widget.requestData != null) {
      final r = widget.requestData!;
      _citizenName = r['citizen_name'] ?? r['citizenName'] ?? 'Citizen';
      _citizenPhone = r['citizen_phone'] ?? r['citizenPhone'];
      final lat = double.tryParse(r['latitude']?.toString() ?? '0') ?? 13.0827;
      final lon = double.tryParse(r['longitude']?.toString() ?? '0') ?? 80.2707;
      _targetLocation = LatLng(lat, lon);
      _needType = r['alert_type'] ?? r['need_type'] ?? r['needType'] ?? 'General Aid';
      _description = r['message'] ?? r['description'] ?? 'Immediate assistance requested';
      _urgency = r['urgency'] ?? 'High';
      _peopleCount = r['people_count'] is int ? r['people_count'] : int.tryParse(r['people_count']?.toString() ?? '1') ?? 1;
      _timestamp = r['created_at']?.toString() ?? r['timestamp']?.toString();
    } else {
      _citizenName = 'Citizen';
      _targetLocation = const LatLng(13.0827, 80.2707);
      _needType = 'Emergency Aid';
      _description = 'Assistance requested';
      _urgency = 'Critical';
    }
  }

  Future<void> _fetchMyPosition() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 4),
      );
      if (mounted) {
        setState(() {
          _myPosition = pos;
          _distanceKm = Geolocator.distanceBetween(
            pos.latitude,
            pos.longitude,
            _targetLocation.latitude,
            _targetLocation.longitude,
          ) / 1000.0;
        });
      }
    } catch (_) {}
  }

  Future<void> _openGoogleMaps() async {
    final lat = _targetLocation.latitude;
    final lon = _targetLocation.longitude;
    final encoded = Uri.encodeComponent('$_citizenName Aid Request, $lat,$lon');
    final geoUri = Uri.parse('geo:$lat,$lon?q=$lat,$lon($encoded)');
    final webUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lon');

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

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // 1. Interactive Map
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _targetLocation,
              initialZoom: 15.0,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.reliefsync.reliefsync_pro',
              ),

              // Target radius glow
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: _targetLocation,
                    radius: 300,
                    useRadiusInMeter: true,
                    color: Colors.red.withOpacity(0.18),
                    borderColor: Colors.red.withOpacity(0.8),
                    borderStrokeWidth: 2,
                  ),
                ],
              ),

              // Markers Layer
              MarkerLayer(
                markers: [
                  // Citizen location marker (Animated Pulse)
                  Marker(
                    point: _targetLocation,
                    width: 72,
                    height: 72,
                    child: AnimatedBuilder(
                      animation: _pulseAnimation,
                      builder: (ctx, child) {
                        return Transform.scale(
                          scale: _pulseAnimation.value,
                          child: child,
                        );
                      },
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.red.withOpacity(0.3),
                            ),
                          ),
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.red.shade700,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black38,
                                  blurRadius: 8,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.person_pin_circle_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Responding user marker (if location known)
                  if (_myPosition != null)
                    Marker(
                      point: LatLng(_myPosition!.latitude, _myPosition!.longitude),
                      width: 40,
                      height: 40,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.blue.shade600,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 6),
                          ],
                        ),
                        child: const Icon(
                          Icons.navigation_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),

          // 2. Top Header Bar
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 16,
            right: 16,
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.white,
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.black87),
                    tooltip: 'Back to Dashboard',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.95),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 2)),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.emergency_rounded, color: Colors.red, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$_citizenName\'s Requested Location',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black87),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  backgroundColor: Colors.white,
                  child: IconButton(
                    icon: const Icon(Icons.my_location_rounded, color: Colors.blue),
                    tooltip: 'Center on Citizen',
                    onPressed: () => _mapController.move(_targetLocation, 16.0),
                  ),
                ),
              ],
            ),
          ),

          // 3. Floating Bottom Card with Details and Dismiss Button
          Positioned(
            bottom: 20,
            left: 16,
            right: 16,
            child: Card(
              elevation: 8,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Citizen Info Header
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: Colors.red.withOpacity(0.12),
                          child: const Icon(Icons.person_pin_rounded, color: Colors.red, size: 26),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _citizenName,
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (_citizenPhone != null && _citizenPhone!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    _citizenPhone!,
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (_citizenPhone != null && _citizenPhone!.isNotEmpty)
                          Material(
                            color: AppTheme.success,
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: IconButton(
                              icon: const Icon(Icons.call_rounded, color: Colors.white, size: 20),
                              tooltip: 'Call $_citizenName',
                              padding: const EdgeInsets.all(10),
                              constraints: const BoxConstraints(),
                              onPressed: () => launchUrl(Uri.parse('tel:$_citizenPhone')),
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 10),

                    // Badges in Wrap — Never overflows!
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.red.withOpacity(0.3)),
                          ),
                          child: Text(
                            _needType,
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.orange.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.orange.withOpacity(0.3)),
                          ),
                          child: Text(
                            '$_urgency Urgency',
                            style: const TextStyle(
                              color: Colors.orange,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.blue.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.blue.withOpacity(0.3)),
                          ),
                          child: Text(
                            '$_peopleCount person(s)',
                            style: const TextStyle(
                              color: Colors.blue,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const Divider(height: 24),

                    // Request Message
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.message_rounded, size: 15, color: Colors.grey),
                              SizedBox(width: 6),
                              Text('Citizen Message / Request Details:', style: TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w600)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _description,
                            style: const TextStyle(fontSize: 13, height: 1.3),
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Coordinates & Distance row
                    Row(
                      children: [
                        const Icon(Icons.place_rounded, size: 16, color: Colors.blue),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'GPS: ${_targetLocation.latitude.toStringAsFixed(4)}, ${_targetLocation.longitude.toStringAsFixed(4)}${_timestamp != null ? " • $_timestamp" : ""}',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_distanceKm != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.blue.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${_distanceKm!.toStringAsFixed(1)} km away',
                              style: const TextStyle(fontSize: 11, color: Colors.blue, fontWeight: FontWeight.bold),
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // Action Buttons Row: Call, Directions & Dismiss
                    Row(
                      children: [
                        if (_citizenPhone != null && _citizenPhone!.isNotEmpty) ...[
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.success,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => launchUrl(Uri.parse('tel:$_citizenPhone')),
                              icon: const Icon(Icons.call_rounded, size: 18),
                              label: const Text('Call', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _openGoogleMaps,
                            icon: const Icon(Icons.directions_rounded, size: 18),
                            label: const Text('Maps Nav', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blueGrey.shade800,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded, size: 18),
                            label: const Text(
                              'Dismiss',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
