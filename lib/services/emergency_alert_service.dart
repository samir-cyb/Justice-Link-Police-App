import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' show max;
import 'dart:typed_data'; // ADD THIS IMPORT for Int64List
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vibration/vibration.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/emergency_model.dart';
import 'audio_service.dart';

/// 🚨 EMERGENCY ALERT SERVICE FOR POLICE APP
///
/// This service runs 24/7 to:
/// 1. Listen for new emergencies in 500m radius
/// 2. Show fullscreen alert with alarm + vibration
/// 3. Track real-time location updates from citizen
/// 4. Works in background/foreground/terminated states
class EmergencyAlertService {
  static final EmergencyAlertService _instance = EmergencyAlertService._internal();
  factory EmergencyAlertService() => _instance;
  EmergencyAlertService._internal();

  final SupabaseClient _supabase = Supabase.instance.client;
  final AudioService _audioService = AudioService();
  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();

  StreamSubscription? _emergencySubscription;
  StreamSubscription? _positionStream;
  LatLng? _currentLocation;
  String? _userId;

  // Track active emergencies
  final Map<String, EmergencyModel> _activeEmergencies = {};

  // Callbacks for UI updates
  Function(EmergencyModel)? onEmergencyDetected;
  Function(String emergencyId, LatLng newLocation)? onLocationUpdate;
  Function(String emergencyId)? onEmergencyResolved;

  bool get hasActiveEmergencies => _activeEmergencies.isNotEmpty;
  List<EmergencyModel> get activeEmergencies => _activeEmergencies.values.toList();

  /// Initialize the service
  Future<void> initialize() async {
    developer.log('🚔 Initializing Emergency Alert Service...');

    await _audioService.initialize();
    await _initializeNotifications();
    await _getCurrentUser();

    // Start listening to location
    await _startLocationTracking();

    // Start listening to emergencies
    await _startEmergencyListener();

    // Initialize background service
    await _initializeBackgroundService();

    developer.log('✅ Emergency Alert Service initialized');
  }

  Future<void> _initializeNotifications() async {
    const AndroidInitializationSettings androidSettings =
    AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initSettings =
    InitializationSettings(android: androidSettings);

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        _handleNotificationTap(details.payload);
      },
    );
  }

  Future<void> _getCurrentUser() async {
    final user = _supabase.auth.currentUser;
    _userId = user?.id;
  }

  /// Start tracking police location
  Future<void> _startLocationTracking() async {
    // Request permissions
    var status = await Permission.locationAlways.status;
    if (!status.isGranted) {
      status = await Permission.locationAlways.request();
    }

    if (!status.isGranted) return;

    const settings = LocationSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 10,
    );

    _positionStream = Geolocator.getPositionStream(locationSettings: settings)
        .listen((Position position) {
      _currentLocation = LatLng(position.latitude, position.longitude);
    });
  }

  /// Listen to emergency table in real-time
  Future<void> _startEmergencyListener() async {
    // Listen to ALL active emergencies
    _emergencySubscription = _supabase
        .from('emergencies')
        .stream(primaryKey: ['id'])
        .eq('status', 'active')
        .listen((data) async {
      for (final emergencyData in data) {
        await _processEmergency(emergencyData);
      }
    }, onError: (e) {
      developer.log('❌ Emergency stream error: $e');
    });
  }

  /// Process incoming emergency data
  Future<void> _processEmergency(Map<String, dynamic> data) async {
    if (_currentLocation == null || _userId == null) return;

    final emergency = EmergencyModel.fromMap(data);

    // Calculate distance
    final distance = const Distance().as(
      LengthUnit.Meter,
      _currentLocation!,
      emergency.location,
    );

    developer.log('📍 Emergency ${emergency.id} is ${distance.round()}m away');

    // If within 500m and not already tracked
    if (distance <= 500 && !_activeEmergencies.containsKey(emergency.id)) {
      // Load responders
      final responders = await _loadResponders(emergency.id);
      emergency.responders.addAll(responders);

      _activeEmergencies[emergency.id] = emergency;

      // Trigger alert!
      await _triggerEmergencyAlert(emergency, distance);

      // Subscribe to location updates for this emergency
      _subscribeToEmergencyUpdates(emergency.id);

      onEmergencyDetected?.call(emergency);
    }
  }

  Future<List<ResponderModel>> _loadResponders(String emergencyId) async {
    try {
      final response = await _supabase
          .from('emergency_responses')
          .select('*, police_users(full_name)')
          .eq('emergency_id', emergencyId);

      return (response as List)
          .map((r) => ResponderModel.fromMap(r, currentUserId: _userId))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Subscribe to real-time updates for specific emergency
  void _subscribeToEmergencyUpdates(String emergencyId) {
    _supabase
        .from('emergencies')
        .stream(primaryKey: ['id'])
        .eq('id', emergencyId)
        .listen((data) {
      if (data.isEmpty) return;

      final updated = data.first;
      final locationStr = updated['location'] as String?;

      if (locationStr != null) {
        final coordsStr = locationStr.replaceAll('POINT(', '').replaceAll(')', '').trim();
        final coords = coordsStr.split(' ').map((s) => double.tryParse(s)).whereType<double>().toList();

        if (coords.length == 2) {
          final newLocation = LatLng(coords[1], coords[0]);
          onLocationUpdate?.call(emergencyId, newLocation);
        }
      }

      // Check if resolved
      if (updated['status'] != 'active') {
        _activeEmergencies.remove(emergencyId);
        onEmergencyResolved?.call(emergencyId);
      }
    });
  }

  /// Trigger the full alert sequence
  Future<void> _triggerEmergencyAlert(EmergencyModel emergency, double distance) async {
    developer.log('🚨 TRIGGERING EMERGENCY ALERT!');

    // 1. Show notification
    await _showCriticalNotification(emergency, distance);

    // 2. Play alarm sound
    await playEmergencyAlarm(); // FIXED: Use the public method

    // 3. Vibrate intensely
    await _startIntenseVibration();

    // 4. Save to shared prefs for recovery if app killed
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('active_emergency', emergency.id);
  }

  Future<void> _showCriticalNotification(EmergencyModel emergency, double distance) async {
    // REMOVE 'const' from here
    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'emergency_critical_channel',
      'Critical Emergency Alerts',
      channelDescription: 'Active emergency within 500m radius',
      importance: Importance.max,
      priority: Priority.high,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 1000, 500, 1000, 500, 1000]), // Non-const
      sound: const RawResourceAndroidNotificationSound('emergency_alarm'),
      autoCancel: false,
      ongoing: true,
      visibility: NotificationVisibility.public,
      showWhen: true,
    );

    final details = NotificationDetails(android: androidDetails);

    await _notifications.show(
      emergency.id.hashCode,
      '🚨 EMERGENCY WITHIN ${distance.round()}M!',
      'Citizen needs immediate help. Tap to respond.',
      details,
      payload: '${emergency.id}|${emergency.location.latitude}|${emergency.location.longitude}',
    );
  }

  Future<void> _startIntenseVibration() async {
    // Pattern: 2 seconds on, 0.5 seconds off, repeat
    final hasAmplitude = await Vibration.hasAmplitudeControl() ?? false;

    if (hasAmplitude) {
      // Max intensity vibration
      final pattern = <int>[];
      final intensities = <int>[];

      for (int i = 0; i < 100; i++) { // ~5 minutes max
        pattern.add(500);  // wait
        pattern.add(2000); // vibrate
        intensities.add(0);
        intensities.add(255); // Max amplitude
      }

      await Vibration.vibrate(
        pattern: pattern,
        intensities: intensities,
      );
    } else {
      await Vibration.vibrate(duration: 5000); // 5 seconds
    }
  }

  void _handleNotificationTap(String? payload) {
    if (payload == null) return;

    // Parse payload: emergencyId|lat|lng
    final parts = payload.split('|');
    if (parts.length >= 3) {
      final emergencyId = parts[0];
      final lat = double.tryParse(parts[1]) ?? 0;
      final lng = double.tryParse(parts[2]) ?? 0;

      // This will be handled by the app navigator
      onEmergencyDetected?.call(EmergencyModel(
        id: emergencyId,
        userId: '',
        location: LatLng(lat, lng),
        createdAt: DateTime.now(),
        status: 'active',
        type: 'Emergency',
      ));
    }
  }

  /// Respond to emergency (claim it)
  Future<void> respondToEmergency(String emergencyId) async {
    if (_userId == null) return;

    try {
      await _supabase.from('emergency_responses').insert({
        'emergency_id': emergencyId,
        'responder_id': _userId,
        'responded_at': DateTime.now().toIso8601String(),
      });

      // Stop alarm for this specific emergency
      await stopAlert();

      developer.log('✅ Responded to emergency $emergencyId');
    } catch (e) {
      developer.log('❌ Failed to respond: $e');
    }
  }

  /// ADD THIS PUBLIC METHOD: Play alarm sound
  Future<void> playEmergencyAlarm() async {
    await _audioService.playEmergencyAlarm();
  }

  /// Stop alert (when officer views map)
  Future<void> stopAlert() async {
    await _audioService.stopAlarm();
    await Vibration.cancel();
  }

  /// Initialize background service for 24/7 listening
  Future<void> _initializeBackgroundService() async {
    final service = FlutterBackgroundService();

    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: _onBackgroundServiceStart,
        autoStart: true,
        autoStartOnBoot: true,
        isForegroundMode: true,
        notificationChannelId: 'police_emergency_channel',
        initialNotificationTitle: 'Justice Link Police',
        initialNotificationContent: 'Monitoring for emergencies...',
        foregroundServiceNotificationId: 999,
        foregroundServiceTypes: [AndroidForegroundType.location],
      ),
      iosConfiguration: IosConfiguration(
        autoStart: true,
        onForeground: _onBackgroundServiceStart,
        onBackground: (service) => true,
      ),
    );

    await service.startService();
  }

  @pragma('vm:entry-point')
  static void _onBackgroundServiceStart(ServiceInstance service) async {
    // Background service logic
    if (service is AndroidServiceInstance) {
      service.on('setAsForeground').listen((event) {
        service.setAsForegroundService();
      });
    }

    // Keep service alive
    Timer.periodic(const Duration(minutes: 1), (timer) async {
      service.invoke('update', {
        'time': DateTime.now().toIso8601String(),
      });
    });
  }

  void dispose() {
    _emergencySubscription?.cancel();
    _positionStream?.cancel();
    _audioService.dispose();
  }
}