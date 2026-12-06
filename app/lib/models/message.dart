class EncryptedEnvelope {
  const EncryptedEnvelope({
    required this.nonce,
    required this.ciphertext,
  });

  final String nonce;
  final String ciphertext;

  factory EncryptedEnvelope.fromJson(Map<String, dynamic> json) {
    return EncryptedEnvelope(
      nonce: (json['nonce'] ?? '').toString(),
      ciphertext: (json['ciphertext'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'nonce': nonce,
        'ciphertext': ciphertext,
      };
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
      sentAt: DateTime.tryParse((json['sentAt'] ?? '').toString()) ?? DateTime.now(),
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
