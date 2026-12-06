import 'dart:convert';

class PairingInfo {
  const PairingInfo({
    required this.baseUrl,
    required this.code,
    required this.server,
    required this.expiresAt,
  });

  final String baseUrl;
  final String code;
  final String server;
  final DateTime? expiresAt;
}

class ChannelInvite {
  const ChannelInvite({
    required this.channelId,
    required this.name,
    required this.frequency,
    required this.key,
    this.baseUrl,
  });

  final String channelId;
  final String name;
  final String frequency;
  final String key;
  final String? baseUrl;
}

class ScannedPayload {
  const ScannedPayload({this.pairing, this.channel});

  final PairingInfo? pairing;
  final ChannelInvite? channel;

  static ScannedPayload parse(String raw) {
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const FormatException('Il QR non contiene un payload JSON valido.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Payload QR non riconosciuto.');
    }
    final kind = decoded['kind']?.toString();
    if (kind == 'tactical-radio-pair') {
      final baseUrl = decoded['baseUrl']?.toString() ?? '';
      final code = decoded['code']?.toString() ?? '';
      if (baseUrl.isEmpty || code.isEmpty) {
        throw const FormatException('QR di pairing incompleto.');
      }
      return ScannedPayload(
        pairing: PairingInfo(
          baseUrl: baseUrl,
          code: code,
          server: decoded['server']?.toString() ?? 'Tactical Relay',
          expiresAt: DateTime.tryParse(decoded['expiresAt']?.toString() ?? ''),
        ),
      );
    }
    if (kind == 'tactical-radio-channel') {
      final channelId = decoded['channelId']?.toString() ?? '';
      final key = decoded['key']?.toString() ?? '';
      if (channelId.isEmpty || key.isEmpty) {
        throw const FormatException('QR canale incompleto.');
      }
      return ScannedPayload(
        channel: ChannelInvite(
          channelId: channelId,
          name: decoded['name']?.toString() ?? 'CANALE',
          frequency: decoded['frequency']?.toString() ?? '---.---',
          key: key,
          baseUrl: decoded['baseUrl']?.toString(),
        ),
      );
    }
    throw const FormatException('QR non riconosciuto da Tactical Radio.');
  }
}
