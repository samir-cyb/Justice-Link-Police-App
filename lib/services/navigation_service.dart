import 'dart:convert';
import 'dart:developer' as developer;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Service to calculate route from Police to Citizen using OSRM (Open Source Routing Machine)
/// Free alternative to Google Maps Directions API
class NavigationService {
  static const String _osrmBaseUrl = 'https://router.project-osrm.org/route/v1';

  /// Get driving route between two points
  static Future<RouteModel?> getRoute(LatLng from, LatLng to) async {
    try {
      // OSRM expects coordinates as: longitude,latitude
      final coordinates = '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
      final url = '$_osrmBaseUrl/driving/$coordinates?overview=full&geometries=geojson&steps=true';

      developer.log('🗺️ Fetching route from OSRM...');

      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['code'] == 'Ok' && data['routes'].isNotEmpty) {
          final route = data['routes'][0];
          final geometry = route['geometry']['coordinates'] as List;

          // Convert from [lng, lat] to LatLng(lat, lng)
          final points = geometry.map((coord) {
            return LatLng(coord[1] as double, coord[0] as double);
          }).toList();

          return RouteModel(
            points: points,
            distanceMeters: (route['distance'] as num).toDouble(),
            durationSeconds: (route['duration'] as num).toDouble(),
            distanceText: _formatDistance((route['distance'] as num).toDouble()),
            durationText: _formatDuration((route['duration'] as num).toDouble()),
          );
        }
      }

      developer.log('⚠️ OSRM failed, using straight line');
      return _createStraightLineRoute(from, to);

    } catch (e) {
      developer.log('❌ Routing error: $e');
      return _createStraightLineRoute(from, to);
    }
  }

  /// Fallback: Create straight line route
  static RouteModel _createStraightLineRoute(LatLng from, LatLng to) {
    final distance = const Distance().as(LengthUnit.Meter, from, to);
    // Estimate duration: assuming 40km/h average speed in city
    final duration = (distance / 11.1); // meters / (meters per second)

    return RouteModel(
      points: [from, to],
      distanceMeters: distance,
      durationSeconds: duration,
      distanceText: _formatDistance(distance),
      durationText: _formatDuration(duration),
    );
  }

  static String _formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  static String _formatDuration(double seconds) {
    final minutes = (seconds / 60).ceil();
    if (minutes < 60) {
      return '$minutes min';
    }
    final hours = minutes ~/ 60;
    final remainingMinutes = minutes % 60;
    return '$hours hr ${remainingMinutes} min';
  }
}

class RouteModel {
  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final String distanceText;
  final String durationText;

  RouteModel({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.distanceText,
    required this.durationText,
  });
}