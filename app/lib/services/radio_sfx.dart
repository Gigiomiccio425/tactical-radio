import 'dart:math' as math;
import 'dart:typed_data';

/// Effetti sonori in stile radio professionale: click meccanico del PTT,
/// sidetone di apertura, roger beep con coda di squelch, detent del selettore
/// canali e buzzer di errore.
///
/// Tutti i suoni sono sintetizzati qui, campione per campione: non viene
/// caricato alcun file audio di terzi, quindi non ci sono licenze o diritti
/// da rispettare (equivale a un'opera originale CC0).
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
    final random = math.Random(0x5EED);
    var index = 0;

    for (final segment in segments) {
      final count = _samplesFor(segment.ms);
      var filtered = 0.0;
      for (var i = 0; i < count; i++) {
        var value = 0.0;
        if (segment.noise && segment.gain > 0) {
          final white = random.nextDouble() * 2 - 1;
          filtered += (white - filtered) * segment.filter;
          final shaped = white - filtered * 0.55;
          // La coda di squelch decade in fretta, come la portante che cade.
          final decay = math.pow(1 - i / count, 1.7).toDouble();
          final attack = i < 24 ? i / 24 : 1.0;
          value = shaped * decay * attack * segment.gain;
        } else if (segment.click && segment.gain > 0) {
          final white = random.nextDouble() * 2 - 1;
          final decay = math.pow(1 - i / count, 2.6).toDouble();
          value = white * decay * segment.gain;
        } else if (segment.freq > 0 && segment.gain > 0) {
          final t = i / sampleRate;
          final fundamental = math.sin(2 * math.pi * segment.freq * t);
          final harmonic = math.sin(2 * math.pi * segment.freq * 2 * t) * 0.18;
          final envelope = _envelope(i, count);
          value = (fundamental + harmonic) * envelope * segment.gain;
          if (segment.clipped) {
            value = (value * 2.4).clamp(-0.7, 0.7);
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
      // Click del tasto + "bip-bop" di apertura portante.
      RadioSfx.pttPress => const <_Segment>[
        _Segment(6, click: true, gain: 0.42),
        _Segment(8),
        _Segment(26, freq: 1480, gain: 0.22),
        _Segment(8),
        _Segment(30, freq: 1900, gain: 0.20),
      ],
      // Roger beep di chiusura, click e coda di statica che si spegne.
      RadioSfx.pttRelease => const <_Segment>[
        _Segment(62, freq: 1200, gain: 0.20),
        _Segment(12),
        _Segment(5, click: true, gain: 0.30),
        _Segment(130, noise: true, gain: 0.20, filter: 0.38),
      ],
      // Scatto meccanico del selettore con un soffio di statica.
      RadioSfx.channelSwitch => const <_Segment>[
        _Segment(5, click: true, gain: 0.38),
        _Segment(6),
        _Segment(26, noise: true, gain: 0.15, filter: 0.82),
        _Segment(5),
        _Segment(24, freq: 1680, gain: 0.16),
      ],
      // Buzzer basso per comando rifiutato.
      RadioSfx.error => const <_Segment>[
        _Segment(80, freq: 300, gain: 0.16, clipped: true),
        _Segment(22),
        _Segment(105, freq: 240, gain: 0.16, clipped: true),
      ],
      // Apertura squelch: brevissima statica all'arrivo della portante.
      RadioSfx.rxStart => const <_Segment>[
        _Segment(3, click: true, gain: 0.28),
        _Segment(26, noise: true, gain: 0.22, filter: 0.88),
        _Segment(4),
      ],
      // Sequenza di emergenza, prima della sirena.
      RadioSfx.sos => const <_Segment>[
        _Segment(120, freq: 920, gain: 0.22),
        _Segment(40),
        _Segment(150, freq: 700, gain: 0.22),
        _Segment(40),
        _Segment(120, freq: 920, gain: 0.22),
      ],
      // Click di accensione e triade di avvio.
      RadioSfx.powerOn => const <_Segment>[
        _Segment(4, click: true, gain: 0.30),
        _Segment(50, freq: 523, gain: 0.15),
        _Segment(10),
        _Segment(50, freq: 659, gain: 0.15),
        _Segment(10),
        _Segment(70, freq: 784, gain: 0.17),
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
    const attackSamples = 40;
    const releaseSamples = 150;
    final attack = index < attackSamples ? index / attackSamples : 1.0;
    final remaining = count - index - 1;
    final release = remaining < releaseSamples
        ? remaining / releaseSamples
        : 1.0;
    return attack * release;
  }
}

class _Segment {
  const _Segment(
    this.ms, {
    this.freq = 0,
    this.gain = 0,
    this.noise = false,
    this.click = false,
    this.filter = 0.5,
    this.clipped = false,
  });

  final int ms;
  final double freq;
  final double gain;
  final bool noise;
  final bool click;
  final double filter;
  final bool clipped;
}
