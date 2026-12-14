import 'dart:convert';
import 'dart:typed_data';

class EncryptedEnvelope {
  const EncryptedEnvelope({required this.nonce, required this.ciphertext});

  /// Canale aperto: nessuna cifratura, payload base64 in chiaro.
  static const String plainNonce = 'plain';

  final String nonce;
  final String ciphertext;

  bool get isPlain => nonce == plainNonce;

  /// Envelope di un canale senza chiave: chi è connesso può parlare.
  factory EncryptedEnvelope.plain(List<int> bytes) {
    return EncryptedEnvelope(
      nonce: plainNonce,
      ciphertext: base64Encode(bytes),
    );
  }

  Uint8List get plainBytes => Uint8List.fromList(base64Decode(ciphertext));

  factory EncryptedEnvelope.fromJson(Map<String, dynamic> json) {
    return EncryptedEnvelope(
      nonce: (json['nonce'] ?? '').toString(),
      ciphertext: (json['ciphertext'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {'nonce': nonce, 'ciphertext': ciphertext};
}

class StoredMessage {
  const StoredMessage({
    required this.id,
    required this.channelId,
    required this.fromDeviceId,
    required this.fromCallsign,
    required this.sentAt,
    required this.envelope,
  });

  final String id;
  final String channelId;
  final String fromDeviceId;
  final String fromCallsign;
  final DateTime sentAt;
  final EncryptedEnvelope envelope;

  factory StoredMessage.fromJson(Map<String, dynamic> json) {
    return StoredMessage(
      id: (json['id'] ?? '').toString(),
      channelId: (json['channelId'] ?? '').toString(),
      fromDeviceId: (json['fromDeviceId'] ?? '').toString(),
      fromCallsign: (json['fromCallsign'] ?? 'SCONOSCIUTO').toString(),
      sentAt:
          DateTime.tryParse((json['sentAt'] ?? '').toString()) ??
          DateTime.now(),
      envelope: EncryptedEnvelope.fromJson(
        json['envelope'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.channelId,
    required this.fromDeviceId,
    required this.fromCallsign,
    required this.sentAt,
    required this.text,
    required this.isMine,
    this.decryptFailed = false,
    this.pending = false,
  });

  final String id;
  final String channelId;
  final String fromDeviceId;
  final String fromCallsign;
  final DateTime sentAt;
  final String text;
  final bool isMine;
  final bool decryptFailed;
  final bool pending;

  ChatMessage copyWith({bool? pending}) {
    return ChatMessage(
      id: id,
      channelId: channelId,
      fromDeviceId: fromDeviceId,
      fromCallsign: fromCallsign,
      sentAt: sentAt,
      text: text,
      isMine: isMine,
      decryptFailed: decryptFailed,
      pending: pending ?? this.pending,
    );
  }
}

/// Messaggio 1:1 salvato dal relay. Il peer è il dispositivo dell'altro
/// operatore, non un canale.
class StoredDirectMessage {
  const StoredDirectMessage({
    required this.id,
    required this.fromDeviceId,
    required this.toDeviceId,
    required this.fromCallsign,
    required this.sentAt,
    required this.envelope,
  });

  final String id;
  final String fromDeviceId;
  final String toDeviceId;
  final String fromCallsign;
  final DateTime sentAt;
  final EncryptedEnvelope envelope;

  factory StoredDirectMessage.fromJson(Map<String, dynamic> json) {
    return StoredDirectMessage(
      id: (json['id'] ?? '').toString(),
      fromDeviceId: (json['fromDeviceId'] ?? '').toString(),
      toDeviceId: (json['toDeviceId'] ?? '').toString(),
      fromCallsign: (json['fromCallsign'] ?? 'SCONOSCIUTO').toString(),
      sentAt:
          DateTime.tryParse((json['sentAt'] ?? '').toString()) ??
          DateTime.now(),
      envelope: EncryptedEnvelope.fromJson(
        json['envelope'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }

  String peerFor(String? myId) => fromDeviceId == myId ? toDeviceId : fromDeviceId;
}

class DirectChatMessage {
  const DirectChatMessage({
    required this.id,
    required this.peerId,
    required this.fromDeviceId,
    required this.fromCallsign,
    required this.sentAt,
    required this.text,
    required this.isMine,
    this.decryptFailed = false,
  });

  final String id;
  final String peerId;
  final String fromDeviceId;
  final String fromCallsign;
  final DateTime sentAt;
  final String text;
  final bool isMine;
  final bool decryptFailed;
}
