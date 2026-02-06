// screens/emergency_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:latlong2/latlong.dart' as latlong;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:provider/provider.dart';
import 'dart:developer' as developer;

import '../services/auth_service.dart';
import '../services/navigation_service.dart';
import '../services/emergency_alert_service.dart';
import '../models/emergency_model.dart';

class EmergencyScreen extends StatefulWidget {
  final String? focusEmergencyId;
  final LatLng? focusLocation;

  const EmergencyScreen({
    super.key,
    this.focusEmergencyId,
    this.focusLocation,
  });

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> with TickerProviderStateMixin {
  final SupabaseClient _supabase = Supabase.instance.client;
  final MapController _mapController = MapController();
  final latlong.Distance _distanceCalc = const latlong.Distance();

  LatLng? _myPosition;
  List<Map<String, dynamic>> _nearbyEmergencies = [];
  StreamSubscription<Position>? _positionStream;
  StreamSubscription<List<Map<String, dynamic>>>? _emergenciesSubscription;
  Timer? _refreshTimer;

  bool _isLoading = true;
  bool _isLoadingRoute = false;
  Map<String, String> _respondingOfficers = {};
  Map<String, RouteModel?> _emergencyRoutes = {};
  Map<String, LatLng> _citizenLocations = {};

  // Track which emergency is selected for detail view
  String? _selectedEmergencyId;
  EmergencyModel? _selectedEmergency;

  @override
  void initState() {
    super.initState();
    _startLocationStream();
    _startEmergenciesListener();

    // Setup periodic refresh for real-time location updates
    _refreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) {
        _refreshEmergencyLocations();
      }
    });

    // If focusing on specific emergency, center map there
    if (widget.focusLocation != null) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _mapController.move(widget.focusLocation!, 17);
        // Find and select the emergency
        _selectEmergencyById(widget.focusEmergencyId);
      });
    }
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _emergenciesSubscription?.cancel();
    _refreshTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _selectEmergencyById(String? emergencyId) async {
    if (emergencyId == null) return;

    final emergency = _nearbyEmergencies.firstWhere(
          (e) => e['id'].toString() == emergencyId,
      orElse: () => {},
    );

    if (emergency.isNotEmpty) {
      await _showEmergencyDetails(emergency);
    }
  }

  Future<void> _startLocationStream() async {
    bool service = await Geolocator.isLocationServiceEnabled();
    if (!service) {
      setState(() => _isLoading = false);
      return;
    }

    LocationPermission p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.deniedForever) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      final position = await Geolocator.getCurrentPosition();
      if (mounted) {
        setState(() {
          _myPosition = LatLng(position.latitude, position.longitude);
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() => _isLoading = false);
    }

    const settings = LocationSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 10,
    );

    _positionStream = Geolocator.getPositionStream(locationSettings: settings)
        .listen((Position pos) {
      if (!mounted) return;
      setState(() => _myPosition = LatLng(pos.latitude, pos.longitude));

      // Recalculate routes when police moves
      _recalculateRoutes();
    });
  }

  void _startEmergenciesListener() {
    _emergenciesSubscription = _supabase
        .from('emergencies')
        .stream(primaryKey: ['id'])
        .eq('status', 'active')
        .listen((emergencies) {
      if (!mounted) return;
      _filterNearbyEmergencies(emergencies);
      _loadResponderInfo(emergencies);
    }, onError: (error) {
      developer.log('Emergencies subscription error: $error');
    });
  }

  void _filterNearbyEmergencies(List<Map<String, dynamic>> emergencies) {
    if (_myPosition == null) {
      setState(() => _nearbyEmergencies = []);
      return;
    }

    final nearby = emergencies.where((emergency) {
      final location = emergency['location'] as String?;
      if (location == null) return false;

      final coords = _parseCoordinates(location);
      if (coords == null) return false;

      final emergencyLatLng = LatLng(coords[1], coords[0]);
      final distance = _distanceCalc.as(LengthUnit.Meter, _myPosition!, emergencyLatLng);

      // Store latest location
      _citizenLocations[emergency['id'].toString()] = emergencyLatLng;

      return distance <= 500;
    }).toList();

    nearby.sort((a, b) {
      final coordsA = _parseCoordinates(a['location'] as String?);
      final coordsB = _parseCoordinates(b['location'] as String?);
      if (coordsA == null || coordsB == null) return 0;

      final distA = _distanceCalc.as(LengthUnit.Meter, _myPosition!, LatLng(coordsA[1], coordsA[0]));
      final distB = _distanceCalc.as(LengthUnit.Meter, _myPosition!, LatLng(coordsB[1], coordsB[0]));
      return distA.compareTo(distB);
    });

    setState(() => _nearbyEmergencies = nearby);

    // Calculate routes for nearby emergencies
    _calculateRoutesForEmergencies();
  }

  Future<void> _calculateRoutesForEmergencies() async {
    if (_myPosition == null) return;

    for (final emergency in _nearbyEmergencies) {
      final id = emergency['id'].toString();
      final location = _parseCoordinates(emergency['location'] as String?);

      if (location != null && !_emergencyRoutes.containsKey(id)) {
        final destination = LatLng(location[1], location[0]);
        final route = await NavigationService.getRoute(_myPosition!, destination);

        if (mounted) {
          setState(() {
            _emergencyRoutes[id] = route;
          });
        }
      }
    }
  }

  Future<void> _recalculateRoutes() async {
    if (_myPosition == null) return;

    // Clear old routes to recalculate
    _emergencyRoutes.clear();
    await _calculateRoutesForEmergencies();
  }

  Future<void> _refreshEmergencyLocations() async {
    if (_nearbyEmergencies.isEmpty || _myPosition == null) return;

    // Fetch latest locations for all tracked emergencies
    for (final emergency in _nearbyEmergencies) {
      final id = emergency['id'].toString();

      try {
        final response = await _supabase
            .from('emergencies')
            .select('location, updated_at')
            .eq('id', id)
            .single();

        final locationStr = response['location'] as String?;
        if (locationStr != null) {
          final coords = _parseCoordinates(locationStr);
          if (coords != null) {
            final newLocation = LatLng(coords[1], coords[0]);

            // Update if location changed significantly (>5m)
            final oldLocation = _citizenLocations[id];
            if (oldLocation != null) {
              final distance = _distanceCalc.as(LengthUnit.Meter, oldLocation, newLocation);
              if (distance > 5) {
                setState(() {
                  _citizenLocations[id] = newLocation;
                });

                // Recalculate route for this emergency
                final route = await NavigationService.getRoute(_myPosition!, newLocation);
                if (mounted) {
                  setState(() {
                    _emergencyRoutes[id] = route;
                  });
                }
              }
            } else {
              _citizenLocations[id] = newLocation;
            }
          }
        }
      } catch (e) {
        developer.log('Error refreshing location for $id: $e');
      }
    }
  }

  Future<void> _loadResponderInfo(List<Map<String, dynamic>> emergencies) async {
    final emergencyIds = emergencies.map((e) => e['id'].toString()).toList();
    if (emergencyIds.isEmpty) return;

    try {
      final responses = await _supabase
          .from('emergency_responses')
          .select('emergency_id, responder_id, police_users(full_name)')
          .inFilter('emergency_id', emergencyIds);

      final Map<String, String> responders = {};
      for (final response in responses) {
        final emergencyId = response['emergency_id'].toString();
        final officerName = response['police_users']?['full_name'] ?? 'Unknown Officer';
        responders[emergencyId] = officerName;
      }

      if (mounted) {
        setState(() => _respondingOfficers = responders);
      }
    } catch (e) {
      developer.log('Error loading responders: $e');
    }
  }

  List<double>? _parseCoordinates(String? location) {
    if (location == null || !location.startsWith('POINT(')) return null;
    final coordsStr = location.replaceAll('POINT(', '').replaceAll(')', '').trim();
    final coords = coordsStr.split(' ').map((s) => double.tryParse(s)).whereType<double>().toList();
    return coords.length == 2 ? coords : null;
  }

  Future<void> _respondToEmergency(String emergencyId) async {
    final userId = Provider.of<AuthService>(context, listen: false).currentUser?.uid;
    if (userId == null) return;

    try {
      // Check if already responded
      final existing = await _supabase
          .from('emergency_responses')
          .select()
          .eq('emergency_id', emergencyId)
          .eq('responder_id', userId)
          .maybeSingle();

      if (existing != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You are already responding to this emergency')),
        );
        return;
      }

      await _supabase.from('emergency_responses').insert({
        'emergency_id': emergencyId,
        'responder_id': userId,
        'responded_at': DateTime.now().toIso8601String(),
      });

      // Stop alarm if this was an alerted emergency
      await EmergencyAlertService().stopAlert();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('You are responding to this emergency'),
            backgroundColor: Colors.green,
          ),
        );

        // Refresh responder list
        _loadResponderInfo(_nearbyEmergencies);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to respond: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _navigateToCitizen(String emergencyId) async {
    final location = _citizenLocations[emergencyId];
    if (location == null) return;

    // Launch external navigation (Google Maps)
    final url = 'https://www.google.com/maps/dir/?api=1&destination=${location.latitude},${location.longitude}';
    // You can use url_launcher package to open this
    // For now, just center the map on the citizen
    _mapController.move(location, 18);

    // Stop alarm
    await EmergencyAlertService().stopAlert();
  }

  String _formatDistance(double meters) {
    if (meters < 100) return '${meters.round()}m';
    return '${(meters / 1000).toStringAsFixed(1)}km';
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    return '${diff.inHours}h ago';
  }

  Widget _buildMap() {
    if (_myPosition == null) {
      return Container(
        color: Colors.grey[900],
        child: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Colors.red),
              SizedBox(height: 16),
              Text('Getting your location...', style: TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      );
    }

    // Get all emergency points for markers
    final markers = <Marker>[];

    // Add police marker
    markers.add(
      Marker(
        width: 50,
        height: 50,
        point: _myPosition!,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.blue.withOpacity(0.3),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.blue, width: 2),
          ),
          child: const Icon(Icons.local_police, color: Colors.blue, size: 24),
        ),
      ),
    );

    // Add emergency markers
    for (final emergency in _nearbyEmergencies) {
      final id = emergency['id'].toString();
      final location = _citizenLocations[id];
      if (location == null) continue;

      final isResponder = _respondingOfficers.containsKey(id);
      final isSelected = _selectedEmergencyId == id;

      markers.add(
        Marker(
          width: isSelected ? 80 : 60,
          height: isSelected ? 80 : 60,
          point: location,
          child: GestureDetector(
            onTap: () => _showEmergencyDetails(emergency),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              decoration: BoxDecoration(
                color: isResponder
                    ? Colors.green.withOpacity(0.3)
                    : Colors.red.withOpacity(0.3),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isResponder ? Colors.green : Colors.red,
                  width: isSelected ? 4 : 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isResponder ? Colors.green : Colors.red).withOpacity(0.5),
                    blurRadius: isSelected ? 20 : 10,
                    spreadRadius: isSelected ? 5 : 2,
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  isResponder ? Icons.check_circle : Icons.warning,
                  color: isResponder ? Colors.green : Colors.red,
                  size: isSelected ? 32 : 28,
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Build polylines for routes
    final polylines = <Polyline>[];
    for (final entry in _emergencyRoutes.entries) {
      final route = entry.value;
      if (route != null) {
        polylines.add(
          Polyline(
            points: route.points,
            color: Colors.blue.withOpacity(0.7),
            strokeWidth: 4,
          ),
        );
      }
    }

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _myPosition!,
        initialZoom: 16,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
          subdomains: const ['a', 'b', 'c'],
          userAgentPackageName: 'com.justicelink.police',
          tileProvider: CancellableNetworkTileProvider(),
        ),

        // 500m radius circle
        CircleLayer(
          circles: [
            CircleMarker(
              point: _myPosition!,
              radius: 500,
              useRadiusInMeter: true,
              color: Colors.red.withOpacity(0.05),
              borderColor: Colors.red.withOpacity(0.3),
              borderStrokeWidth: 2,
            ),
          ],
        ),

        // Route polylines
        if (polylines.isNotEmpty)
          PolylineLayer(polylines: polylines),

        // Markers
        MarkerLayer(markers: markers),
      ],
    );
  }

  Future<void> _showEmergencyDetails(Map<String, dynamic> emergency) async {
    final coords = _parseCoordinates(emergency['location'] as String?);
    final distance = coords != null && _myPosition != null
        ? _distanceCalc.as(LengthUnit.Meter, _myPosition!, LatLng(coords[1], coords[0]))
        : null;

    final createdAt = DateTime.parse(emergency['created_at'] as String? ?? DateTime.now().toIso8601String());
    final emergencyId = emergency['id'].toString();
    final type = emergency['type'] as String? ?? 'General';
    final isResponder = _respondingOfficers.containsKey(emergencyId);
    final responderName = _respondingOfficers[emergencyId];
    final route = _emergencyRoutes[emergencyId];
    final currentLocation = _citizenLocations[emergencyId];

    setState(() {
      _selectedEmergencyId = emergencyId;
    });

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E1E),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border(top: BorderSide(color: Colors.red.withOpacity(0.5), width: 2)),
        ),
        padding: const EdgeInsets.all(20),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[700],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isResponder ? Colors.green.withOpacity(0.2) : Colors.red.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isResponder ? Icons.check_circle : Icons.emergency,
                      color: isResponder ? Colors.green : Colors.red,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          type.toUpperCase(),
                          style: TextStyle(
                            color: Colors.red[400],
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                        if (distance != null)
                          Text(
                            '${_formatDistance(distance)} away',
                            style: const TextStyle(color: Colors.white70, fontSize: 14),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Route info cards
              if (route != null)
                Row(
                  children: [
                    Expanded(
                      child: _buildInfoCard(Icons.route, route.distanceText, 'Distance'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildInfoCard(Icons.timer, route.durationText, 'ETA'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildInfoCard(Icons.access_time, _formatTime(createdAt), 'Reported'),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    if (distance != null)
                      Expanded(child: _buildInfoCard(Icons.location_on, '${distance.round()}m', 'Distance')),
                    Expanded(child: _buildInfoCard(Icons.access_time, _formatTime(createdAt), 'Reported')),
                  ],
                ),

              const SizedBox(height: 16),

              // Live location indicator
              if (currentLocation != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.blue.withOpacity(0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Colors.green,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'LIVE TRACKING ACTIVE',
                        style: TextStyle(
                          color: Colors.blue,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 16),

              // Responder info
              if (isResponder && responderName != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.green.withOpacity(0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle, color: Colors.green, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '$responderName is responding',
                          style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Coordinates
              if (coords != null)
                _buildDetailRow(Icons.gps_fixed, 'Coordinates', '${coords[1].toStringAsFixed(5)}, ${coords[0].toStringAsFixed(5)}'),

              const SizedBox(height: 20),

              // Action buttons
              Row(
                children: [
                  if (!isResponder)
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          _respondToEmergency(emergencyId);
                        },
                        icon: const Icon(Icons.directions_run),
                        label: const Text(
                          'RESPOND',
                          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    )
                  else
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.check_circle),
                        label: const Text(
                          'RESPONDING',
                          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _navigateToCitizen(emergencyId);
                      },
                      icon: const Icon(Icons.navigation),
                      label: const Text('NAVIGATE'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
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

  Widget _buildInfoCard(IconData icon, String value, String label) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[850],
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.blue, size: 20),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              color: Colors.grey[500],
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, color: Colors.grey[600], size: 20),
          const SizedBox(width: 12),
          Text(
            '$label: ',
            style: TextStyle(color: Colors.grey[500], fontSize: 14),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmergencyList() {
    if (_nearbyEmergencies.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle, size: 64, color: Colors.green[700]),
            const SizedBox(height: 16),
            const Text(
              'No emergencies within 500m',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Your patrol area is safe',
              style: TextStyle(color: Colors.grey[500], fontSize: 14),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _nearbyEmergencies.length,
      itemBuilder: (context, index) {
        final emergency = _nearbyEmergencies[index];
        final id = emergency['id'].toString();
        final location = _citizenLocations[id];
        final distance = location != null && _myPosition != null
            ? _distanceCalc.as(LengthUnit.Meter, _myPosition!, location)
            : null;
        final createdAt = DateTime.parse(emergency['created_at'] as String? ?? DateTime.now().toIso8601String());
        final type = emergency['type'] as String? ?? 'General';
        final isResponder = _respondingOfficers.containsKey(id);
        final responderName = _respondingOfficers[id];
        final route = _emergencyRoutes[id];
        final isSelected = _selectedEmergencyId == id;

        return Card(
          color: isSelected
              ? (isResponder ? Colors.green.withOpacity(0.2) : Colors.red.withOpacity(0.2))
              : (isResponder ? Colors.green.withOpacity(0.1) : Colors.red.withOpacity(0.1)),
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isSelected
                  ? (isResponder ? Colors.green : Colors.red)
                  : (isResponder ? Colors.green.withOpacity(0.3) : Colors.red.withOpacity(0.3)),
              width: isSelected ? 2 : 1,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: CircleAvatar(
              backgroundColor: isResponder ? Colors.green.withOpacity(0.2) : Colors.red.withOpacity(0.2),
              child: Icon(
                isResponder ? Icons.check_circle : Icons.warning,
                color: isResponder ? Colors.green : Colors.red,
              ),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    '$type Emergency',
                    style: TextStyle(
                      color: isResponder ? Colors.green[300] : Colors.red[300],
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (route != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      route.durationText,
                      style: const TextStyle(
                        color: Colors.blue,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  distance != null ? '${_formatDistance(distance)} away' : 'Distance unknown',
                  style: TextStyle(color: Colors.grey[400]),
                ),
                if (isResponder && responderName != null)
                  Text(
                    'Responding: $responderName',
                    style: const TextStyle(color: Colors.green, fontSize: 12),
                  ),
                if (route != null)
                  Text(
                    'Route: ${route.distanceText}',
                    style: TextStyle(color: Colors.grey[500], fontSize: 11),
                  ),
              ],
            ),
            trailing: Text(
              _formatTime(createdAt),
              style: TextStyle(color: Colors.grey[500], fontSize: 12),
            ),
            onTap: () => _showEmergencyDetails(emergency),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'EMERGENCY RESPONSE',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 1),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.red[900]!, Colors.black],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => _isLoading = true);
              _startLocationStream();
              _refreshEmergencyLocations();
            },
            tooltip: 'Refresh',
          ),
          IconButton(
            icon: const Icon(Icons.my_location),
            onPressed: () {
              if (_myPosition != null) {
                _mapController.move(_myPosition!, 16);
              }
            },
            tooltip: 'My location',
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.45,
            child: _buildMap(),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.grey[900],
              border: Border(
                bottom: BorderSide(color: Colors.grey[800]!),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.radar, color: Colors.red[400], size: 20),
                    const SizedBox(width: 8),
                    Text(
                      '500m Radius',
                      style: TextStyle(
                        color: Colors.red[400],
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: _nearbyEmergencies.isEmpty
                            ? Colors.green.withOpacity(0.2)
                            : Colors.red.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${_nearbyEmergencies.length} Active',
                        style: TextStyle(
                          color: _nearbyEmergencies.isEmpty ? Colors.green : Colors.red,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Live indicator
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: Colors.green,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.green.withOpacity(0.5),
                            blurRadius: 4,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Colors.red))
                : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _buildEmergencyList(),
            ),
          ),
        ],
      ),
    );
  }
}