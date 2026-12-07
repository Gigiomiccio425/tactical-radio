import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

enum RadioNoticeKind { sos, message, channel, system }

class RadioNotice {
  const RadioNotice({
    required this.id,
    required this.title,
    required this.body,
    required this.at,
    required this.kind,
    this.channelId,
    this.read = false,
  });

  final String id;
  final String title;
  final String body;
  final DateTime at;
  final RadioNoticeKind kind;
  final String? channelId;
  final bool read;

  IconData get icon {
    switch (kind) {
      case RadioNoticeKind.sos:
        return Icons.sos_rounded;
      case RadioNoticeKind.message:
        return Icons.chat_bubble_outline_rounded;
      case RadioNoticeKind.channel:
        return Icons.graphic_eq_rounded;
      case RadioNoticeKind.system:
        return Icons.settings_input_antenna_rounded;
    }
  }

  Color get color {
    switch (kind) {
      case RadioNoticeKind.sos:
        return TacColors.red;
      case RadioNoticeKind.message:
        return TacColors.primary;
      case RadioNoticeKind.channel:
        return TacColors.blue;
      case RadioNoticeKind.system:
        return TacColors.amber;
    }
  }

  RadioNotice copyWith({bool? read}) => RadioNotice(
    id: id,
    title: title,
    body: body,
    at: at,
    kind: kind,
    channelId: channelId,
    read: read ?? this.read,
  );

  factory RadioNotice.fromJson(Map<String, dynamic> json) {
    return RadioNotice(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      at: DateTime.tryParse((json['at'] ?? '').toString()) ?? DateTime.now(),
      kind: RadioNoticeKind.values.firstWhere(
        (candidate) => candidate.name == json['kind'],
        orElse: () => RadioNoticeKind.system,
      ),
      channelId: json['channelId']?.toString(),
      read: json['read'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'at': at.toIso8601String(),
    'kind': kind.name,
    if (channelId != null) 'channelId': channelId,
    'read': read,
  };
}
