import 'package:latlong2/latlong.dart';

class EmergencyModel {
  final String id;
  final String userId;
  final LatLng location;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String status;
  final String type;

  // Responder info
  final List<ResponderModel> responders;

  // Citizen info (if available)
  final String? citizenName;
  final String? citizenPhone;

  EmergencyModel({
    required this.id,
    required this.userId,
    required this.location,
    required this.createdAt,
    this.updatedAt,
    required this.status,
    required this.type,
    this.responders = const [],
    this.citizenName,
    this.citizenPhone,
  });

  factory EmergencyModel.fromMap(Map<String, dynamic> map) {
    final locationStr = map['location'] as String?;
    LatLng? parsedLocation;

    if (locationStr != null && locationStr.startsWith('POINT(')) {
      final coordsStr = locationStr.replaceAll('POINT(', '').replaceAll(')', '').trim();
      final coords = coordsStr.split(' ').map((s) => double.tryParse(s)).whereType<double>().toList();
      if (coords.length == 2) {
        parsedLocation = LatLng(coords[1], coords[0]); // lat, lng
      }
    }

    return EmergencyModel(
      id: map['id'].toString(),
      userId: map['user_id'].toString(),
      location: parsedLocation ?? const LatLng(0, 0),
      createdAt: DateTime.parse(map['created_at'] ?? DateTime.now().toIso8601String()),
      updatedAt: map['updated_at'] != null ? DateTime.parse(map['updated_at']) : null,
      status: map['status'] ?? 'active',
      type: map['type'] ?? 'General',
      citizenName: map['citizen_name'],
      citizenPhone: map['citizen_phone'],
    );
  }

  bool get isActive => status == 'active';

  bool get isRespondedByMe => responders.any((r) => r.isCurrentUser);

  int get responderCount => responders.length;
}

class ResponderModel {
  final String id;
  final String emergencyId;
  final String responderId;
  final String responderName;
  final DateTime respondedAt;
  final bool isCurrentUser;

  ResponderModel({
    required this.id,
    required this.emergencyId,
    required this.responderId,
    required this.responderName,
    required this.respondedAt,
    this.isCurrentUser = false,
  });

  factory ResponderModel.fromMap(Map<String, dynamic> map, {String? currentUserId}) {
    return ResponderModel(
      id: map['id'].toString(),
      emergencyId: map['emergency_id'].toString(),
      responderId: map['responder_id'].toString(),
      responderName: map['police_users']?['full_name'] ?? 'Unknown Officer',
      respondedAt: DateTime.parse(map['responded_at'] ?? DateTime.now().toIso8601String()),
      isCurrentUser: currentUserId != null && map['responder_id'].toString() == currentUserId,
    );
  }
}