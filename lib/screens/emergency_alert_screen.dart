import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:latlong2/latlong.dart' as latlong;
import 'package:provider/provider.dart';
import '../models/emergency_model.dart';
import '../services/emergency_alert_service.dart';
import '../services/navigation_service.dart';
import '../services/auth_service.dart';
import 'main_screen.dart';
import '../services/audio_service.dart';

/// 🚨 FULL-SCREEN EMERGENCY ALERT
/// Shows when citizen triggers SOS within 500m
/// Features: Loud alarm, strong vibration, real-time map, routing
class EmergencyAlertScreen extends StatefulWidget {
  final EmergencyModel emergency;
  final VoidCallback? onDismiss;

  const EmergencyAlertScreen({
    super.key,
    required this.emergency,
    this.onDismiss,
  });

  @override
  State<EmergencyAlertScreen> createState() => _EmergencyAlertScreenState();
}

class _EmergencyAlertScreenState extends State<EmergencyAlertScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {

  final MapController _mapController = MapController();
  final latlong.Distance _distanceCalc = const latlong.Distance();

  LatLng? _policeLocation;
  LatLng? _citizenLocation;
  RouteModel? _route;
  List<ResponderModel> _responders = [];

  bool _isLoadingRoute = true;
  bool _hasResponded = false;
  Timer? _locationUpdateTimer;
  StreamSubscription? _positionStream;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _citizenLocation = widget.emergency.location;

    // Initialize pulse animation for urgency
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _initializeTracking();
  }

  Future<void> _initializeTracking() async {
    await _getPoliceLocation();
    await _loadRoute();
    await _loadResponders();
    _startLocationTracking();
  }

  Future<void> _getPoliceLocation() async {
    // Get current police location
    // This would integrate with your location service
    setState(() {
      // For now, use a placeholder until GPS locks
      _policeLocation = LatLng(
        _citizenLocation!.latitude + 0.001,
        _citizenLocation!.longitude + 0.001,
      );
    });
  }

  Future<void> _loadRoute() async {
    if (_policeLocation == null || _citizenLocation == null) return;

    final route = await NavigationService.getRoute(_policeLocation!, _citizenLocation!);

    setState(() {
      _route = route;
      _isLoadingRoute = false;
    });

    // Fit map to show both points
    if (route != null) {
      _fitMapToRoute();
    }
  }

  void _fitMapToRoute() {
    if (_route == null) return;

    final bounds = LatLngBounds.fromPoints([
      _policeLocation!,
      _citizenLocation!,
      ..._route!.points,
    ]);

    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(100),
      ),
    );
  }

  Future<void> _loadResponders() async {
    // Load who else is responding
    setState(() {
      _responders = widget.emergency.responders;
    });
  }

  void _startLocationTracking() {
    // Update citizen location in real-time from service
    EmergencyAlertService().onLocationUpdate = (id, newLocation) {
      if (id == widget.emergency.id && mounted) {
        setState(() {
          _citizenLocation = newLocation;
        });
        _loadRoute(); // Recalculate route
      }
    };
  }

  Future<void> _respondToEmergency() async {
    await EmergencyAlertService().respondToEmergency(widget.emergency.id);
    await EmergencyAlertService().stopAlert();

    setState(() {
      _hasResponded = true;
    });

    // Call onDismiss callback
    widget.onDismiss?.call();

    // Add current user to responders list
    final authService = Provider.of<AuthService>(context, listen: false);
    final myName = authService.currentUser?.fullName ?? 'You';

    setState(() {
      _responders.add(ResponderModel(
        id: 'temp',
        emergencyId: widget.emergency.id,
        responderId: authService.currentUser?.uid ?? '',
        responderName: myName,
        respondedAt: DateTime.now(),
        isCurrentUser: true,
      ));
    });
  }

  Future<void> _viewOnMap() async {
    // Stop alarm and navigate to Emergency tab with this emergency focused
    await EmergencyAlertService().stopAlert();
    widget.onDismiss?.call();

    if (!mounted) return;

    // Navigate to MainScreen with emergency tab selected and focused
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (context) => MainScreen(
          initialEmergencyId: widget.emergency.id,
          initialEmergencyLocation: _citizenLocation,
        ),
      ),
          (route) => false,
    );
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async { // ADD 'async' HERE
    if (state == AppLifecycleState.resumed) {
      // App came to foreground, ensure alarm is still playing if needed
      if (!_hasResponded) {
        await AudioService().playEmergencyAlarm();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulseController.dispose();
    _locationUpdateTimer?.cancel();
    _positionStream?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final distance = _policeLocation != null && _citizenLocation != null
        ? _distanceCalc.as(latlong.LengthUnit.Meter, _policeLocation!, _citizenLocation!)
        : 0.0;

    return WillPopScope(
      onWillPop: () async => false, // Prevent back button
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // Map showing route
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _citizenLocation ?? const LatLng(0, 0),
                initialZoom: 16,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                  subdomains: const ['a', 'b', 'c'],
                  userAgentPackageName: 'com.justicelink.police',
                ),

                // Route polyline
                if (_route != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _route!.points,
                        color: Colors.blue,
                        strokeWidth: 5,
                      ),
                    ],
                  ),

                // 500m radius circle around citizen
                if (_citizenLocation != null)
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: _citizenLocation!,
                        radius: 500,
                        useRadiusInMeter: true,
                        color: Colors.red.withOpacity(0.1),
                        borderColor: Colors.red.withOpacity(0.5),
                        borderStrokeWidth: 2,
                      ),
                    ],
                  ),

                // Police marker
                if (_policeLocation != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        width: 50,
                        height: 50,
                        point: _policeLocation!,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.blue.withOpacity(0.3),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.blue, width: 3),
                          ),
                          child: const Icon(Icons.local_police, color: Colors.blue),
                        ),
                      ),
                    ],
                  ),

                // Citizen marker with pulse
                if (_citizenLocation != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        width: 80,
                        height: 80,
                        point: _citizenLocation!,
                        child: AnimatedBuilder(
                          animation: _pulseAnimation,
                          builder: (context, child) {
                            return Transform.scale(
                              scale: _pulseAnimation.value,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.red.withOpacity(0.3),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.red, width: 3),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.red.withOpacity(0.5),
                                      blurRadius: 20 * _pulseAnimation.value,
                                      spreadRadius: 5 * _pulseAnimation.value,
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.warning,
                                  color: Colors.red,
                                  size: 32,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
              ],
            ),

            // Top alert banner
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 50, 20, 20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.red[900]!, Colors.red[700]!],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withOpacity(0.5),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.warning, color: Colors.white, size: 32),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'EMERGENCY WITHIN 500M',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1,
                                  ),
                                ),
                                Text(
                                  '${distance.round()} meters away • ${_route?.durationText ?? 'Calculating...'}',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.9),
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Bottom action panel
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.9),
                  border: Border(
                    top: BorderSide(color: Colors.red.withOpacity(0.5), width: 2),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Route info
                      if (_route != null)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.grey[900],
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildInfoItem(Icons.route, _route!.distanceText, 'Distance'),
                              _buildInfoItem(Icons.timer, _route!.durationText, 'ETA'),
                              _buildInfoItem(Icons.people, '${_responders.length}', 'Responders'),
                            ],
                          ),
                        ),

                      const SizedBox(height: 16),

                      // Responding officers
                      if (_responders.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          child: Wrap(
                            spacing: 8,
                            children: _responders.map((r) {
                              return Chip(
                                avatar: Icon(
                                  Icons.local_police,
                                  color: r.isCurrentUser ? Colors.green : Colors.blue,
                                  size: 16,
                                ),
                                label: Text(
                                  r.isCurrentUser ? 'You' : r.responderName,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                backgroundColor: r.isCurrentUser
                                    ? Colors.green.withOpacity(0.2)
                                    : Colors.blue.withOpacity(0.2),
                              );
                            }).toList(),
                          ),
                        ),

                      // Action buttons
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              onPressed: _hasResponded ? null : _respondToEmergency,
                              icon: Icon(_hasResponded ? Icons.check : Icons.check_circle),
                              label: Text(
                                _hasResponded ? 'RESPONDING' : 'I AM RESPONDING',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _hasResponded ? Colors.green : Colors.red,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 1,
                            child: ElevatedButton.icon(
                              onPressed: _viewOnMap,
                              icon: const Icon(Icons.map),
                              label: const Text('VIEW MAP'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.blue,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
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

            // Loading overlay
            if (_isLoadingRoute)
              Container(
                color: Colors.black.withOpacity(0.7),
                child: const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(color: Colors.red),
                      SizedBox(height: 16),
                      Text(
                        'Calculating route...',
                        style: TextStyle(color: Colors.white),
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

  Widget _buildInfoItem(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, color: Colors.blue, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: Colors.grey[500],
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}