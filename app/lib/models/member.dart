import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';

enum TacticalStatus {
  inService('10-8', 'IN SERVIZIO', TacColors.primary),
  busy('10-6', 'OCCUPATO', TacColors.amber),
  outOfService('10-7', 'FUORI SERVIZIO', TacColors.muted),
  emergency('code-3', 'EMERGENZA', TacColors.red),
  noFurther('code-4', 'NESSUN SUPPORTO', TacColors.blue);

  const TacticalStatus(this.code, this.label, this.color);

  final String code;
  final String label;
  final Color color;

  static TacticalStatus fromCode(String? code) {
    return TacticalStatus.values.firstWhere(
      (status) => status.code == code,
      orElse: () => TacticalStatus.outOfService,
    );
  }
}

class Member {
  const Member({
    required this.deviceId,
    required this.callsign,
    required this.role,
    required this.online,
    required this.status,
    required this.channels,
    this.lastSeenAt,
    this.location,
    this.battery,
  });

  final String deviceId;
  final String callsign;
  final String role;
  final bool online;
  final TacticalStatus status;
  final List<String> channels;
  final DateTime? lastSeenAt;
  final LatLng? location;
  final int? battery;

  bool get isCommander => role == 'commander';
  bool get isDispatcher => role == 'dispatcher';
  bool get isDispatch => isCommander || isDispatcher;

  String get roleLabel {
    if (isCommander) return 'COMANDANTE';
    if (isDispatcher) return 'DISPATCHER';
    return 'OPERATORE';
  }

  factory Member.fromJson(Map<String, dynamic> json) {
    final locationJson = json['location'];
    LatLng? location;
    if (locationJson is Map<String, dynamic>) {
      final lat = (locationJson['lat'] as num?)?.toDouble();
      final lng = (locationJson['lng'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        location = LatLng(lat, lng);
      }
    }
    return Member(
      deviceId: (json['deviceId'] ?? '').toString(),
      callsign: (json['callsign'] ?? 'SCONOSCIUTO').toString(),
      role: (json['role'] ?? 'operator').toString(),
      online: json['online'] == true,
      status: TacticalStatus.fromCode(json['status']?.toString()),
      channels: (json['channels'] as List<dynamic>? ?? const [])
          .map((value) => value.toString())
          .toList(),
      lastSeenAt: DateTime.tryParse((json['lastSeenAt'] ?? '').toString()),
      location: location,
      battery: (json['battery'] as num?)?.toInt(),
    );
  }

  Member copyWith({
    bool? online,
    TacticalStatus? status,
    List<String>? channels,
    DateTime? lastSeenAt,
    LatLng? location,
    int? battery,
    bool clearLocation = false,
  }) {
    return Member(
      deviceId: deviceId,
      callsign: callsign,
      role: role,
      online: online ?? this.online,
      status: status ?? this.status,
      channels: channels ?? this.channels,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      location: clearLocation ? null : (location ?? this.location),
      battery: battery ?? this.battery,
    );
  }
}
