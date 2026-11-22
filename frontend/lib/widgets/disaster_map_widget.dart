import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/disaster_model.dart';
import '../core/theme.dart';

class DisasterMapWidget extends StatefulWidget {
  final List<DisasterModel> disasters;
  final LatLng? userLocation;
  final List<Map<String, dynamic>> otherUsers;
  final List<Map<String, dynamic>> safeZones;
  final List<Map<String, dynamic>> hospitals;

  const DisasterMapWidget({
    super.key,
    required this.disasters,
    this.userLocation,
    this.otherUsers = const [],
    this.safeZones = const [],
    this.hospitals = const [],
  });

  @override
  State<DisasterMapWidget> createState() => _DisasterMapWidgetState();
}

class _DisasterMapWidgetState extends State<DisasterMapWidget> {
  final MapController _mapController = MapController();
  bool _followUser = true;

  @override
  void didUpdateWidget(DisasterMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If auto-follow is on and location changed, move camera
    if (_followUser &&
        widget.userLocation != null &&
        widget.userLocation != oldWidget.userLocation) {
      _mapController.move(widget.userLocation!, _mapController.camera.zoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    final center = widget.userLocation ?? const LatLng(13.0827, 80.2707);

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: center,
            initialZoom: 12.0,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all,
            ),
            onPositionChanged: (pos, hasGesture) {
              if (hasGesture && _followUser) {
                setState(() => _followUser = false);
              }
            },
          ),
          children: [
            // Base tile layer
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.reliefsync.reliefsync_pro',
            ),

            // Disaster zone circles
            CircleLayer(
              circles: widget.disasters
                  .where((d) => d.isActive)
                  .map(
                    (d) => CircleMarker(
                      point: LatLng(d.latitude, d.longitude),
                      radius: (d.radiusKm * 1000).toDouble(),
                      useRadiusInMeter: true,
                      color: AppTheme.severityColor(
                        d.severity,
                      ).withOpacity(0.15),
                      borderColor: AppTheme.severityColor(d.severity),
                      borderStrokeWidth: 2.5,
                    ),
                  )
                  .toList(),
            ),

            // Markers layer
            MarkerLayer(
              markers: [
                // User's own location (Blue Pulse)
                if (widget.userLocation != null)
                  Marker(
                    point: widget.userLocation!,
                    width: 44,
                    height: 44,
                    child: _UserLocationMarker(),
                  ),

                // Other users (Responders/Citizens)
                ...widget.otherUsers.map((u) {
                  final lat = u['latitude'] as double;
                  final lng = u['longitude'] as double;
                  final role = u['role'] as String;
                  final isResponder = role == 'ngo' || role == 'volunteer';

                  return Marker(
                    point: LatLng(lat, lng),
                    width: 36,
                    height: 36,
                    child: Container(
                      decoration: BoxDecoration(
                        color: isResponder ? AppTheme.accent : Colors.orange,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 4),
                        ],
                      ),
                      child: Icon(
                        isResponder
                            ? (role == 'ngo'
                                  ? Icons.business
                                  : Icons.volunteer_activism)
                            : Icons.person_pin_circle,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  );
                }),

                // Disaster markers
                ...widget.disasters.where((d) => d.isActive).map(
                  (d) => Marker(
                    point: LatLng(d.latitude, d.longitude),
                    width: 50,
                    height: 65,
                    child: GestureDetector(
                      onTap: () => _showDisasterInfo(context, d),
                      child: Column(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: AppTheme.severityColor(d.severity),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: AppTheme.severityColor(
                                    d.severity,
                                  ).withOpacity(0.5),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: Icon(
                              _disasterIcon(d.type),
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          CustomPaint(
                            painter: _TrianglePainter(
                              AppTheme.severityColor(d.severity),
                            ),
                            size: const Size(12, 8),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Safe Zone / Resource markers
                ...widget.safeZones.map((z) {
                  final lat = z['latitude'] as double?;
                  final lng = z['longitude'] as double?;
                  if (lat == null || lng == null)
                    return const Marker(
                      point: LatLng(0, 0),
                      child: SizedBox.shrink(),
                    );
                  final type = z['type'] as String? ?? '';
                  final Color markerColor = type.contains('Hospital')
                      ? Colors.blue
                      : type.contains('Food')
                      ? Colors.orange
                      : Colors.green;
                  final IconData markerIcon = type.contains('Hospital')
                      ? Icons.local_hospital_rounded
                      : type.contains('Food')
                      ? Icons.restaurant_rounded
                      : Icons.shield_rounded;
                  return Marker(
                    point: LatLng(lat, lng),
                    width: 36,
                    height: 36,
                    child: Tooltip(
                      message: z['name'] ?? '',
                      child: Container(
                        decoration: BoxDecoration(
                          color: markerColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 4),
                          ],
                        ),
                        child: Icon(markerIcon, color: Colors.white, size: 18),
                      ),
                    ),
                  );
                }),

                // Nearby Hospital Markers
                ...widget.hospitals.map((h) {
                  final lat = (h['lat'] as num?)?.toDouble();
                  final lng = (h['lon'] as num?)?.toDouble();
                  if (lat == null || lng == null) {
                    return const Marker(
                      point: LatLng(0, 0),
                      child: SizedBox.shrink(),
                    );
                  }
                  return Marker(
                    point: LatLng(lat, lng),
                    width: 12,
                    height: 12,
                    child: Tooltip(
                      message: '${h['name'] ?? 'Hospital'}\n${h['address'] ?? ''}',
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.blue.shade700,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 2),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),

            // Map attribution
            const RichAttributionWidget(
              attributions: [
                TextSourceAttribution('OpenStreetMap contributors'),
              ],
            ),
          ],
        ),

        // FAB to Recenter / Follow
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton(
            mini: true,
            backgroundColor: _followUser ? AppTheme.primary : Colors.white,
            onPressed: () {
              if (widget.userLocation != null) {
                _mapController.move(widget.userLocation!, 15.0);
                setState(() => _followUser = true);
              }
            },
            child: Icon(
              Icons.my_location,
              color: _followUser ? Colors.white : AppTheme.primary,
            ),
          ),
        ),
      ],
    );
  }

  void _showDisasterInfo(BuildContext context, DisasterModel d) {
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

  IconData _disasterIcon(String type) {
    switch (type) {
      case 'Flood':
        return Icons.water;
      case 'Earthquake':
        return Icons.waves;
      case 'Cyclone':
        return Icons.cyclone;
      case 'Fire':
        return Icons.local_fire_department;
      case 'Tsunami':
        return Icons.tsunami;
      default:
        return Icons.warning_amber;
    }
  }
}

class _TrianglePainter extends CustomPainter {
  final Color color;
  _TrianglePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = ui.Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_) => false;
}

class _UserLocationMarker extends StatefulWidget {
  @override
  State<_UserLocationMarker> createState() => _UserLocationMarkerState();
}

class _UserLocationMarkerState extends State<_UserLocationMarker>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 44 * _controller.value,
              height: 44 * _controller.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.purpleAccent.withOpacity(1 - _controller.value),
              ),
            ),
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: Colors.purpleAccent,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.purpleAccent.withOpacity(0.4),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
