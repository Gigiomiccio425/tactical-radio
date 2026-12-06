import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tactical_radio/models/message.dart';
import 'package:tactical_radio/services/pcm_mixer.dart';

Uint8List _frame(List<int> samples) {
  final data = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(i * 2, samples[i], Endian.little);
  }
  return data.buffer.asUint8List();
}

List<int> _samples(Uint8List pcm) {
  final data = ByteData.sublistView(pcm);
  return List<int>.generate(
    pcm.length ~/ 2,
    (index) => data.getInt16(index * 2, Endian.little),
  );
}

void main() {
  test('somma due operatori che parlano insieme', () {
    final mixed = PcmMixer.mix([
      _frame([1000, -500]),
      _frame([2000, 500]),
    ], frameBytes: 4);

    expect(_samples(mixed), [3000, 0]);
  });

  test('satura il mix senza clipping digitale', () {
    final mixed = PcmMixer.mix([
      _frame([30000]),
      _frame([30000]),
    ], frameBytes: 2);

    expect(_samples(mixed), [32767]);
  });

  test('allinea una sorgente più corta con silenzio', () {
    final mixed = PcmMixer.mix([
      _frame([1000, 2000]),
      _frame([500]),
    ], frameBytes: 4);

    expect(_samples(mixed), [1500, 2000]);
  });

  test('envelope in chiaro si decodifica senza chiave', () {
    final envelope = EncryptedEnvelope.plain([1, 2, 3]);

    expect(envelope.isPlain, isTrue);
    expect(envelope.plainBytes, [1, 2, 3]);
    expect(EncryptedEnvelope.fromJson(envelope.toJson()).plainBytes, [1, 2, 3]);
  });
}
