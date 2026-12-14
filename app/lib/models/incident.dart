import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

enum IncidentPriority {
  p1('P1', 'PRIORITÀ 1', TacColors.red),
  p2('P2', 'PRIORITÀ 2', TacColors.amber),
  p3('P3', 'PRIORITÀ 3', TacColors.primary);

  const IncidentPriority(this.code, this.label, this.color);

  final String code;
  final String label;
  final Color color;

  static IncidentPriority fromCode(String? code) {
    return IncidentPriority.values.firstWhere(
      (priority) => priority.code == code,
      orElse: () => IncidentPriority.p3,
    );
  }
}

enum IncidentStatus {
  incoming('new', 'NUOVA', TacColors.amber),
  assigned('assigned', 'ASSEGNATA', TacColors.blue),
  enroute('enroute', 'IN ROUTE', TacColors.action),
  onScene('onscene', 'SUL POSTO', TacColors.primary),
  closed('closed', 'CHIUSA', TacColors.dim);

  const IncidentStatus(this.code, this.label, this.color);

  final String code;
  final String label;
  final Color color;

  bool get isOpen => this != IncidentStatus.closed;

  static IncidentStatus fromCode(String? code) {
    return IncidentStatus.values.firstWhere(
      (status) => status.code == code,
      orElse: () => IncidentStatus.incoming,
    );
  }
}

enum IncidentCategory {
  medical('medical', 'MEDICO', Icons.medical_services_rounded),
  fire('fire', 'INCENDIO', Icons.local_fire_department_rounded),
  security('security', 'SICUREZZA', Icons.shield_rounded),
  traffic('traffic', 'TRAFFICO', Icons.traffic_rounded),
  other('other', 'ALTRO', Icons.report_problem_rounded);

  const IncidentCategory(this.code, this.label, this.icon);

  final String code;
  final String label;
  final IconData icon;

  static IncidentCategory fromCode(String? code) {
    return IncidentCategory.values.firstWhere(
      (category) => category.code == code,
      orElse: () => IncidentCategory.other,
    );
  }
}

class IncidentNote {
  const IncidentNote({
    required this.id,
    required this.authorCallsign,
    required this.text,
    required this.at,
  });

  final String id;
  final String authorCallsign;
  final String text;
  final DateTime at;

  factory IncidentNote.fromJson(Map<String, dynamic> json) {
    return IncidentNote(
      id: (json['id'] ?? '').toString(),
      authorCallsign: (json['authorCallsign'] ?? 'CENTRALE').toString(),
      text: (json['text'] ?? '').toString(),
      at: DateTime.tryParse((json['at'] ?? '').toString()) ?? DateTime.now(),
    );
  }
}

class Incident {
  const Incident({
    required this.id,
    required this.title,
    required this.category,
    required this.priority,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.createdByCallsign,
    required this.assignedDeviceIds,
    required this.notes,
    this.summary,
    this.lat,
    this.lng,
    this.locationLabel,
  });

  final String id;
  final String title;
  final IncidentCategory category;
  final IncidentPriority priority;
  final IncidentStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String createdByCallsign;
  final List<String> assignedDeviceIds;
  final List<IncidentNote> notes;
  final String? summary;
  final double? lat;
  final double? lng;
  final String? locationLabel;

  bool get isOpen => status.isOpen;
  LatLng? get point =>
      lat != null && lng != null ? LatLng(lat!, lng!) : null;
  String get location => locationLabel?.trim().isNotEmpty == true
      ? locationLabel!
      : (point == null ? 'POSIZIONE NON DISPONIBILE' : 'MAPPA');

  factory Incident.fromJson(Map<String, dynamic> json) {
    return Incident(
      id: (json['id'] ?? 'CAD-000').toString(),
      title: (json['title'] ?? 'CHIAMATA').toString(),
      category: IncidentCategory.fromCode(json['category']?.toString()),
      priority: IncidentPriority.fromCode(json['priority']?.toString()),
      status: IncidentStatus.fromCode(json['status']?.toString()),
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse((json['updatedAt'] ?? '').toString()) ??
          DateTime.now(),
      createdByCallsign: (json['createdByCallsign'] ?? 'CENTRALE').toString(),
      assignedDeviceIds: (json['assignedDeviceIds'] as List<dynamic>? ?? const [])
          .map((value) => value.toString())
          .toList(),
      notes: (json['notes'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(IncidentNote.fromJson)
          .toList(),
      summary: json['summary']?.toString(),
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      locationLabel: json['locationLabel']?.toString(),
    );
  }
}
