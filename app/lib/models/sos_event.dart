import 'package:latlong2/latlong.dart';

class SosEvent {
  const SosEvent({
    required this.id,
    required this.deviceId,
    required this.callsign,
    required this.createdAt,
    required this.status,
    required this.acknowledgedBy,
    this.lat,
    this.lng,
    this.message,
    this.resolvedBy,
  });

  final String id;
  final String deviceId;
  final String callsign;
  final DateTime createdAt;
  final String status;
  final List<String> acknowledgedBy;
  final double? lat;
  final double? lng;
  final String? message;
  final String? resolvedBy;

  bool get isActive => status == 'active';

  LatLng? get point {
    if (lat == null || lng == null) {
      return null;
    }
    return LatLng(lat!, lng!);
  }

  factory SosEvent.fromJson(Map<String, dynamic> json) {
    return SosEvent(
      id: (json['id'] ?? '').toString(),
      deviceId: (json['deviceId'] ?? '').toString(),
      callsign: (json['callsign'] ?? 'SCONOSCIUTO').toString(),
      createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString()) ?? DateTime.now(),
      status: (json['status'] ?? 'active').toString(),
      acknowledgedBy: (json['acknowledgedBy'] as List<dynamic>? ?? const [])
          .map((value) => value.toString())
          .toList(),
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      message: json['message']?.toString(),
      resolvedBy: json['resolvedBy']?.toString(),
    );
  }

  SosEvent copyWith({
    String? status,
    List<String>? acknowledgedBy,
    String? resolvedBy,
  }) {
    return SosEvent(
      id: id,
      deviceId: deviceId,
      callsign: callsign,
      createdAt: createdAt,
      status: status ?? this.status,
      acknowledgedBy: acknowledgedBy ?? this.acknowledgedBy,
      lat: lat,
      lng: lng,
      message: message,
      resolvedBy: resolvedBy ?? this.resolvedBy,
    );
  }
}
