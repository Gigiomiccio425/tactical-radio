import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tactical_radio/services/audio_service.dart';

Uint8List _pcm(List<int> samples) {
  final data = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(i * 2, samples[i], Endian.little);
  }
  return data.buffer.asUint8List();
}

void main() {
  group('formato dei frame PTT', () {
    test('usa PCM16 mono a 16 kHz con frame da 40 ms', () {
      expect(AudioService.sampleRate, 16000);
      expect(AudioService.frameBytes, 1280);
      final samples = AudioService.frameBytes ~/ 2;
      final milliseconds = samples / AudioService.sampleRate * 1000;
      expect(milliseconds, 40);
    });
  });

  group('estimateLevel', () {
    test('restituisce 0 su un frame vuoto o troppo corto', () {
      expect(AudioService.estimateLevel(Uint8List(0)), 0);
      expect(AudioService.estimateLevel(Uint8List.fromList(<int>[1])), 0);
    });

    test('restituisce 0 sul silenzio', () {
      expect(AudioService.estimateLevel(_pcm(List<int>.filled(640, 0))), 0);
    });

    test('restituisce circa 1 a fondo scala', () {
      final level = AudioService.estimateLevel(_pcm(List<int>.filled(640, 32767)));
      expect(level, closeTo(1.0, 0.001));
    });

    test('restituisce circa 0.5 a metà scala', () {
      final samples = List<int>.generate(640, (index) => index.isEven ? 16384 : -16384);
      final level = AudioService.estimateLevel(_pcm(samples));
      expect(level, closeTo(0.5, 0.001));
    });

    test('resta nell’intervallo 0..1 anche con campioni negativi', () {
      final samples = List<int>.generate(640, (index) => index.isEven ? -32768 : 32767);
      final level = AudioService.estimateLevel(_pcm(samples));
      expect(level, inInclusiveRange(0.0, 1.0));
    });

    test('un frame più forte ha un livello maggiore', () {
      final quiet = AudioService.estimateLevel(_pcm(List<int>.filled(640, 1000)));
      final loud = AudioService.estimateLevel(_pcm(List<int>.filled(640, 20000)));
      expect(loud, greaterThan(quiet));
    });
  });

  group('pcm16ToSamples', () {
    test('converte i campioni little endian mantenendo il segno', () {
      final samples = AudioService.pcm16ToSamples(
        _pcm(<int>[0, 1, -1, 32767, -32768]),
      );
      expect(samples, <int>[0, 1, -1, 32767, -32768]);
    });

    test('ignora un byte finale spaiato', () {
      final bytes = Uint8List.fromList(<int>[0x10, 0x00, 0x42]);
      expect(AudioService.pcm16ToSamples(bytes), <int>[16]);
    });

    test('un frame PTT completo produce 640 campioni', () {
      final frame = _pcm(List<int>.filled(640, 1234));
      expect(frame, hasLength(AudioService.frameBytes));
      expect(AudioService.pcm16ToSamples(frame), hasLength(640));
    });
  });
}
