import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/message.dart';
import '../models/session.dart';
import '../models/sos_event.dart';
import '../models/tactical_channel.dart';

/// Normalizza l'indirizzo del relay e forza sempre HTTPS.
///
/// Il relay può stare dietro un proxy TLS (Umbrel, Tailscale, Caddy) oppure
/// terminare lui stesso TLS con TLS_CERT_FILE/TLS_KEY_FILE. In nessun caso
/// l'app accetta una sessione in chiaro.
String normalizeBaseUrl(String input) {
  var value = input.trim();
  if (value.isEmpty) {
    throw const FormatException('Inserisci l\'indirizzo del relay.');
  }
  if (!value.contains('://')) {
    value = 'https://$value';
  }
  var uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) {
    throw const FormatException('Indirizzo del relay non valido.');
  }
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'ws' || scheme == 'wss') {
    uri = uri.replace(scheme: 'https');
  } else if (scheme != 'http' && scheme != 'https') {
    throw const FormatException('Il relay deve usare HTTPS.');
  }
  if (uri.scheme != 'https') {
    uri = uri.replace(scheme: 'https');
  }
  var normalized = uri.toString().split('?').first.split('#').first;
  while (normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

class ApiException implements Exception {
  const ApiException(this.status, this.code);

  final int status;
  final String code;

  @override
  String toString() => 'ApiException($status, $code)';
}

String humanizeApiError(Object error) {
  if (error is ApiException) {
    switch (error.code) {
      case 'invalid_code':
        return 'Codice non valido o scaduto. Genera un nuovo QR dalla console.';
      case 'callsign_taken':
        return 'Questo nominativo è già in uso sul relay.';
      case 'unauthorized':
        return 'Sessione non valida. Esegui di nuovo il pairing.';
      case 'channel_name_taken':
        return 'Esiste già un canale con questo nome.';
      case 'too_many_attempts':
        return 'Troppi tentativi di pairing. Riprova tra qualche minuto.';
      case 'forbidden':
        return 'Non hai i permessi per questa operazione.';
      default:
        return 'Errore del relay (${error.status}): ${error.code}';
    }
  }
  if (error is FormatException) {
    return error.message;
  }
  if (error is http.ClientException) {
    return 'Relay non raggiungibile in HTTPS. Controlla Tailscale, il certificato e l\'indirizzo.';
  }
  if (error is HandshakeException) {
    return 'Certificato TLS non valido. Usa un certificato attendibile per il relay.';
  }
  return 'Operazione non riuscita: $error';
}

class PairResult {
  const PairResult({
    required this.token,
    required this.device,
    required this.server,
    required this.channels,
  });

  final String token;
  final DeviceProfile device;
  final ServerEndpoint server;
  final List<TacticalChannel> channels;
}

class ApiClient {
  ApiClient({required String baseUrl, this.token})
    : baseUrl = normalizeBaseUrl(baseUrl);

  final String baseUrl;
  String? token;

  static const _timeout = Duration(seconds: 15);

  Map<String, String> get _headers => {
    'content-type': 'application/json',
    if (token != null && token!.isNotEmpty) 'authorization': 'Bearer $token',
  };

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<PairResult> pair({
    required String code,
    required String deviceName,
  }) async {
    final response = await http
        .post(
          _uri('/api/pair'),
          headers: _headers,
          body: jsonEncode({
            'code': code.trim().toUpperCase(),
            'deviceName': deviceName,
            'platform': Platform.isIOS ? 'ios' : 'android',
          }),
        )
        .timeout(_timeout);
    final json = _decode(response);
    final serverJson = json['server'] as Map<String, dynamic>? ?? const {};
    return PairResult(
      token: (json['token'] ?? '').toString(),
      device: DeviceProfile.fromJson(
        json['device'] as Map<String, dynamic>? ?? const {},
      ),
      server: ServerEndpoint.fromJson(serverJson, baseUrl: baseUrl),
      channels: (json['channels'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TacticalChannel.fromJson)
          .toList(),
    );
  }

  Future<List<TacticalChannel>> fetchChannels() async {
    final response = await http
        .get(_uri('/api/channels'), headers: _headers)
        .timeout(_timeout);
    final json = _decode(response);
    return (json['channels'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TacticalChannel.fromJson)
        .toList();
  }

  Future<List<StoredMessage>> fetchMessages(String channelId) async {
    final response = await http
        .get(_uri('/api/channels/$channelId/messages'), headers: _headers)
        .timeout(_timeout);
    final json = _decode(response);
    return (json['messages'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(StoredMessage.fromJson)
        .toList();
  }

  Future<TacticalChannel> createChannel({
    required String name,
    required String frequency,
  }) async {
    final response = await http
        .post(
          _uri('/api/channels'),
          headers: _headers,
          body: jsonEncode({'name': name, 'frequency': frequency}),
        )
        .timeout(_timeout);
    final json = _decode(response);
    return TacticalChannel.fromJson(
      json['channel'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<void> registerPushToken({
    required String pushToken,
    required String platform,
  }) async {
    final response = await http
        .post(
          _uri('/api/push-token'),
          headers: _headers,
          body: jsonEncode({'token': pushToken, 'platform': platform}),
        )
        .timeout(_timeout);
    _decode(response);
  }

  Future<SosEvent> sendSos({
    double? lat,
    double? lng,
    double? accuracy,
    String? message,
  }) async {
    final response = await http
        .post(
          _uri('/api/sos'),
          headers: _headers,
          body: jsonEncode({
            if (lat != null) 'lat': lat,
            if (lng != null) 'lng': lng,
            if (accuracy != null) 'accuracy': accuracy,
            if (message != null && message.trim().isNotEmpty)
              'message': message.trim(),
          }),
        )
        .timeout(_timeout);
    final json = _decode(response);
    return SosEvent.fromJson(
      json['event'] as Map<String, dynamic>? ?? const {},
    );
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic>? json;
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          json = decoded;
        }
      } catch (_) {
        json = null;
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        response.statusCode,
        (json?['error'] ?? 'http_error').toString(),
      );
    }
    if (json == null) {
      throw const FormatException('Risposta del relay non valida.');
    }
    return json;
  }
}
