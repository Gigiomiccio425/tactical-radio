import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tactical_radio/models/message.dart';
import 'package:tactical_radio/services/crypto_service.dart';

void main() {
  group('ChannelCipher.generateKey', () {
    test('produce una chiave AES-256 da 32 byte', () {
      final key = ChannelCipher.generateKey();
      expect(base64Decode(key), hasLength(32));
    });

    test('genera una chiave diversa a ogni chiamata', () {
      final keys = List.generate(32, (_) => ChannelCipher.generateKey()).toSet();
      expect(keys, hasLength(32));
    });
  });

  group('ChannelCipher con chiave non valida', () {
    test('rifiuta chiavi più corte di 32 byte', () {
      expect(
        () => ChannelCipher(base64Encode(List<int>.filled(16, 0))),
        throwsFormatException,
      );
    });

    test('rifiuta chiavi più lunghe di 32 byte', () {
      expect(
        () => ChannelCipher(base64Encode(List<int>.filled(33, 0))),
        throwsFormatException,
      );
    });
  });

  group('ChannelCipher roundtrip', () {
    late ChannelCipher cipher;

    setUp(() {
      cipher = ChannelCipher(ChannelCipher.generateKey());
    });

    test('cifra e decifra testo con accenti, simboli ed emoji', () async {
      const clear = 'SOS · Squadra √2 in copertura 🚨';
      final envelope = await cipher.encryptText(clear);
      expect(await cipher.decryptText(envelope), clear);
    });

    test('cifra e decifra una stringa vuota', () async {
      final envelope = await cipher.encryptText('');
      expect(await cipher.decryptText(envelope), '');
    });

    test('cifra e decifra un frame PCM da 40 ms (1280 byte)', () async {
      final frame = List<int>.generate(1280, (index) => index % 256);
      final envelope = await cipher.encryptBytes(frame);
      expect(await cipher.decryptBytes(envelope), equals(frame));
    });

    test('sopravvive al passaggio su JSON come lo usa il relay', () async {
      const clear = 'Passaggio canale ALFA';
      final envelope = await cipher.encryptText(clear);
      final wire = EncryptedEnvelope.fromJson(
        jsonDecode(jsonEncode(envelope.toJson())) as Map<String, dynamic>,
      );
      expect(await cipher.decryptText(wire), clear);
    });

    test('non riutilizza il nonce tra due cifrature identiche', () async {
      const clear = 'Stesso messaggio';
      final first = await cipher.encryptText(clear);
      final second = await cipher.encryptText(clear);
      expect(first.nonce, isNot(second.nonce));
      expect(first.ciphertext, isNot(second.ciphertext));
    });

    test('il cifrato non contiene il testo in chiaro', () async {
      const clear = 'CANALE RISERVATO';
      final envelope = await cipher.encryptText(clear);
      final decoded = utf8.decode(base64Decode(envelope.ciphertext), allowMalformed: true);
      expect(decoded.contains(clear), isFalse);
    });
  });

  group('ChannelCipher protezione', () {
    late ChannelCipher cipher;
    late ChannelCipher other;

    setUp(() {
      cipher = ChannelCipher(ChannelCipher.generateKey());
      other = ChannelCipher(ChannelCipher.generateKey());
    });

    test('una chiave diversa non decifra il payload', () async {
      final envelope = await cipher.encryptText('Ordine di ripiegamento');
      await expectLater(
        other.decryptText(envelope),
        throwsA(anything),
      );
    });

    test('un payload manomesso fallisce la verifica del MAC', () async {
      final envelope = await cipher.encryptText('Movimento nemico a nord');
      final bytes = base64Decode(envelope.ciphertext);
      bytes[0] = bytes[0] ^ 0xFF;
      final tampered = EncryptedEnvelope(
        nonce: envelope.nonce,
        ciphertext: base64Encode(bytes),
      );
      await expectLater(cipher.decryptText(tampered), throwsA(anything));
    });

    test('un payload più corto del MAC viene rifiutato', () async {
      final envelope = await cipher.encryptText('test');
      final bytes = base64Decode(envelope.ciphertext);
      final truncated = EncryptedEnvelope(
        nonce: envelope.nonce,
        ciphertext: base64Encode(bytes.sublist(0, 8)),
      );
      await expectLater(
        cipher.decryptText(truncated),
        throwsFormatException,
      );
    });

    test('un nonce alterato fallisce la decifratura', () async {
      final envelope = await cipher.encryptText('Rapporto posizione');
      final nonce = base64Decode(envelope.nonce);
      nonce[0] = nonce[0] ^ 0x01;
      final tampered = EncryptedEnvelope(
        nonce: base64Encode(nonce),
        ciphertext: envelope.ciphertext,
      );
      await expectLater(cipher.decryptText(tampered), throwsA(anything));
    });
  });
}
