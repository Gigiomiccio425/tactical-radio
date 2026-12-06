import 'dart:math' as math;
import 'dart:typed_data';

/// Effetti sonori in stile radio professionale (Motorola): sidetone di
/// apertura PTT, "roger beep" di chiusura, chirp di cambio canale e buzzer di
/// errore. I toni sono sintetizzati in PCM16 mono a 16 kHz, lo stesso formato
/// del canale voce, e riprodotti dal motore audio dell'app.
enum RadioSfx {
  pttPress,
  pttRelease,
  channelSwitch,
  error,
  rxStart,
  sos,
  powerOn,
}

class RadioSfxSynth {
  const RadioSfxSynth._();

  static const int sampleRate = 16000;

  static Uint8List build(RadioSfx effect) {
    final segments = _segmentsFor(effect);
    var totalSamples = 0;
    for (final segment in segments) {
      totalSamples += _samplesFor(segment.ms);
    }
    final data = ByteData(totalSamples * 2);
    var index = 0;
    for (final segment in segments) {
      final count = _samplesFor(segment.ms);
      for (var i = 0; i < count; i++) {
        var value = 0.0;
        if (segment.freq > 0 && segment.gain > 0) {
          final t = i / sampleRate;
          final fundamental = math.sin(2 * math.pi * segment.freq * t);
          final harmonic = math.sin(2 * math.pi * segment.freq * 2 * t) * 0.22;
          final envelope = _envelope(i, count);
          value = (fundamental + harmonic) * envelope * segment.gain;
          if (segment.clipped) {
            value = (value * 1.8).clamp(-0.72, 0.72);
          }
        }
        final sample = (value.clamp(-1.0, 1.0) * 32767).round();
        data.setInt16(index * 2, sample, Endian.little);
        index++;
      }
    }
    return data.buffer.asUint8List();
  }

  static List<_Segment> _segmentsFor(RadioSfx effect) {
    return switch (effect) {
      // "Bip-bip" rapido quando si apre il canale.
      RadioSfx.pttPress => const <_Segment>[
        _Segment(1500, 28, gain: 0.20),
        _Segment(0, 10),
        _Segment(1950, 34, gain: 0.22),
      ],
      // Roger beep di chiusura trasmissione.
      RadioSfx.pttRelease => const <_Segment>[
        _Segment(1150, 58, gain: 0.20),
        _Segment(0, 28),
        _Segment(900, 70, gain: 0.18),
      ],
      // Chirp meccanico del selettore canali.
      RadioSfx.channelSwitch => const <_Segment>[
        _Segment(1250, 20, gain: 0.16),
        _Segment(0, 14),
        _Segment(1800, 26, gain: 0.18),
      ],
      // Buzzer basso per comando rifiutato.
      RadioSfx.error => const <_Segment>[
        _Segment(320, 90, gain: 0.16, clipped: true),
        _Segment(0, 22),
        _Segment(260, 110, gain: 0.16, clipped: true),
      ],
      // Alert breve all'arrivo di una portante.
      RadioSfx.rxStart => const <_Segment>[_Segment(2050, 24, gain: 0.10)],
      // Sequenza di emergenza, prima della sirena.
      RadioSfx.sos => const <_Segment>[
        _Segment(920, 120, gain: 0.22),
        _Segment(0, 40),
        _Segment(700, 150, gain: 0.22),
        _Segment(0, 40),
        _Segment(920, 120, gain: 0.22),
      ],
      // Tono di accensione della radio.
      RadioSfx.powerOn => const <_Segment>[
        _Segment(523, 55, gain: 0.16),
        _Segment(0, 12),
        _Segment(659, 55, gain: 0.16),
        _Segment(0, 12),
        _Segment(784, 75, gain: 0.18),
      ],
    };
  }

  static int _samplesFor(int milliseconds) {
    return (sampleRate * milliseconds / 1000).round();
  }

  static double _envelope(int index, int count) {
    if (count <= 1) {
      return 1;
    }
    const attackSamples = 48;
    const releaseSamples = 160;
    final attack = index < attackSamples ? index / attackSamples : 1.0;
    final remaining = count - index - 1;
    final release = remaining < releaseSamples
        ? remaining / releaseSamples
        : 1.0;
    return attack * release;
  }
}

class _Segment {
  const _Segment(this.freq, this.ms, {this.gain = 0.2, this.clipped = false});

  final double freq;
  final int ms;
  final double gain;
  final bool clipped;
}
