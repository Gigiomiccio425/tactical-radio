import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

String formatClock(DateTime? value) {
  if (value == null) {
    return '--:--';
  }
  return DateFormat('HH:mm').format(value.toLocal());
}

String formatDateTime(DateTime? value) {
  if (value == null) {
    return '—';
  }
  return DateFormat('dd/MM HH:mm').format(value.toLocal());
}

String relativeTime(DateTime? value) {
  if (value == null) {
    return 'mai';
  }
  final diff = DateTime.now().difference(value.toLocal());
  if (diff.inSeconds < 30) {
    return 'adesso';
  }
  if (diff.inMinutes < 1) {
    return '${diff.inSeconds}s fa';
  }
  if (diff.inMinutes < 60) {
    return '${diff.inMinutes}m fa';
  }
  if (diff.inHours < 24) {
    return '${diff.inHours}h fa';
  }
  return '${diff.inDays}g fa';
}

String initials(String callsign) {
  final cleaned = callsign.trim();
  if (cleaned.isEmpty) {
    return '--';
  }
  final parts = cleaned.split(RegExp(r'[\s_-]+')).where((part) => part.isNotEmpty).toList();
  if (parts.length >= 2) {
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }
  return cleaned.substring(0, cleaned.length.clamp(1, 2)).toUpperCase();
}

String formatDistance(LatLng? from, LatLng? to) {
  if (from == null || to == null) {
    return '—';
  }
  final meters = const Distance().as(LengthUnit.Meter, from, to);
  if (meters < 1000) {
    return '${meters.round()} m';
  }
  return '${(meters / 1000).toStringAsFixed(1)} km';
}

String formatBearing(LatLng? from, LatLng? to) {
  if (from == null || to == null) {
    return '—';
  }
  final bearing = const Distance().bearing(from, to);
  const directions = ['N', 'NE', 'E', 'SE', 'S', 'SO', 'O', 'NO'];
  final index = (((bearing % 360) / 45).round()) % 8;
  return '${directions[index]} ${bearing.round()}°';
}

String formatBytes(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String sanitizeFilePart(String value) {
  return value.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
}
