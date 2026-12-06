import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../models/message.dart';

class ChannelCipher {
  ChannelCipher(this.keyBase64) : _key = SecretKey(base64Decode(keyBase64)) {
    if (base64Decode(keyBase64).length != 32) {
      throw const FormatException('La chiave del canale deve essere di 32 byte.');
    }
  }

  static final AesGcm _algorithm = AesGcm.with256bits();
  static final Random _random = Random.secure();

  final String keyBase64;
  final SecretKey _key;

  static String generateKey() {
    final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    return base64Encode(bytes);
  }

  Future<EncryptedEnvelope> encryptBytes(List<int> clearText) async {
    final nonce = _algorithm.newNonce();
    final box = await _algorithm.encrypt(clearText, secretKey: _key, nonce: nonce);
    final combined = <int>[...box.cipherText, ...box.mac.bytes];
    return EncryptedEnvelope(
      nonce: base64Encode(nonce),
      ciphertext: base64Encode(combined),
    );
  }

  Future<Uint8List> decryptBytes(EncryptedEnvelope envelope) async {
    final nonce = base64Decode(envelope.nonce);
    final combined = base64Decode(envelope.ciphertext);
    if (combined.length <= 16) {
      throw const FormatException('Payload cifrato troppo corto.');
    }
    final cipherText = combined.sublist(0, combined.length - 16);
    final mac = combined.sublist(combined.length - 16);
    final box = SecretBox(cipherText, nonce: nonce, mac: Mac(mac));
    final clearText = await _algorithm.decrypt(box, secretKey: _key);
    return Uint8List.fromList(clearText);
  }

  Future<EncryptedEnvelope> encryptText(String text) {
    return encryptBytes(utf8.encode(text));
  }

  Future<String> decryptText(EncryptedEnvelope envelope) async {
    return utf8.decode(await decryptBytes(envelope));
  }
}
