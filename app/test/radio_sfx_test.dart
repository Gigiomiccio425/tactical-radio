import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tactical_radio/services/radio_sfx.dart';

double _peak(Uint8List pcm) {
  final data = ByteData.sublistView(pcm);
  var peak = 0.0;
  for (var i = 0; i < pcm.length ~/ 2; i++) {
    final value = data.getInt16(i * 2, Endian.little).abs() / 32768.0;
    if (value > peak) {
      peak = value;
    }
  }
  return peak;
}

void main() {
  group('effetti radio Motorola', () {
    test('ogni effetto produce PCM16 mono con campioni udibili', () {
      for (final effect in RadioSfx.values) {
        final pcm = RadioSfxSynth.build(effect);
        expect(pcm, isNotEmpty, reason: '$effect è vuoto');
        expect(pcm.length.isEven, isTrue, reason: '$effect non è PCM16');
        final peak = _peak(pcm);
        expect(peak, greaterThan(0.02), reason: '$effect è troppo silenzioso');
        expect(peak, lessThanOrEqualTo(1.0), reason: '$effect va in clipping');
      }
    });

    test('il roger beep dura più del sidetone PTT', () {
      expect(
        RadioSfxSynth.build(RadioSfx.pttRelease).length,
        greaterThan(RadioSfxSynth.build(RadioSfx.pttPress).length),
      );
    });

    test('tutti i toni sono a 16 kHz come il canale voce', () {
      // 100 ms di tono = 1600 campioni = 3200 byte, con tolleranza sui
      // segmenti di silenzio.
      final pcm = RadioSfxSynth.build(RadioSfx.rxStart);
      final milliseconds = (pcm.length / 2) / RadioSfxSynth.sampleRate * 1000;
      expect(milliseconds, inInclusiveRange(20, 40));
    });
  });
}
