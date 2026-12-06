import 'dart:typed_data';

/// Mixer PCM16 mono: somma i frame di più operatori che parlano
/// contemporaneamente, con saturazione per evitare clipping digitale.
class PcmMixer {
  const PcmMixer._();

  static Uint8List mix(List<Uint8List> frames, {int frameBytes = 1280}) {
    if (frames.isEmpty) {
      return Uint8List(0);
    }
    final views = <ByteData>[];
    for (final frame in frames) {
      views.add(ByteData.sublistView(frame));
    }
    final out = ByteData(frameBytes);
    final samples = frameBytes ~/ 2;
    for (var i = 0; i < samples; i++) {
      var sum = 0;
      final offset = i * 2;
      for (final view in views) {
        if (offset + 2 <= view.lengthInBytes) {
          sum += view.getInt16(offset, Endian.little);
        }
      }
      out.setInt16(i * 2, sum.clamp(-32768, 32767), Endian.little);
    }
    return out.buffer.asUint8List();
  }
}
