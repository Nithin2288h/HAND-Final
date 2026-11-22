import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../services/socket_service.dart';

class LocationProvider extends ChangeNotifier {
  LatLng? _currentLocation;
  StreamSubscription<Position>? _positionStream;
  bool _isTracking = false;
  String? _error;

  LatLng? get currentLocation => _currentLocation;
  bool get isTracking => _isTracking;
  String? get error => _error;

  /// Start tracking location and sending updates to socket
  Future<void> startTracking(int userId) async {
    if (_isTracking) return;

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _error = 'Location services are disabled.';
        notifyListeners();
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _error = 'Location permissions are denied.';
          notifyListeners();
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _error = 'Location permissions are permanently denied.';
        notifyListeners();
        return;
      }

      _isTracking = true;
      _error = null;
      notifyListeners();

      // Get initial position
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      );
      _updateLocation(userId, position);

      // Listen for updates
      _positionStream =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 10, // Update every 10 meters
            ),
          ).listen((Position position) {
            _updateLocation(userId, position);
          });
    } catch (e) {
      _error = e.toString();
      _isTracking = false;
      notifyListeners();
    }
  }

  void _updateLocation(int userId, Position pos) {
    _currentLocation = LatLng(pos.latitude, pos.longitude);
    notifyListeners();

    // Emit to socket
    SocketService.emit('location_update', {
      'userId': userId,
      'latitude': pos.latitude,
      'longitude': pos.longitude,
    });
  }

  void stopTracking() {
    _positionStream?.cancel();
    _positionStream = null;
    _isTracking = false;
    notifyListeners();
  }

  @override
  void dispose() {
    stopTracking();
    super.dispose();
  }
}
