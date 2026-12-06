import 'package:flutter_test/flutter_test.dart';
import 'package:tactical_radio/core/channel_colors.dart';

void main() {
  group('palette team dei canali', () {
    test('ruota i colori mantenendo un colore per canale', () {
      expect(
        ChannelPalette.at(0),
        ChannelPalette.at(ChannelPalette.colors.length),
      );
      expect(ChannelPalette.nameAt(0), ChannelPalette.names[0]);
      expect(ChannelPalette.at(-1), ChannelPalette.colors.first);
    });

    test('lo stesso canale ha lo stesso colore di riserva ovunque', () {
      final first = ChannelPalette.fallbackFor('alpha');
      final second = ChannelPalette.fallbackFor('alpha');
      expect(first, second);
      expect(ChannelPalette.colors, contains(first));
    });

    test('canali diversi possono avere colori diversi', () {
      final colors = {
        for (final id in [
          'alpha',
          'bravo',
          'charlie',
          'delta',
          'echo',
          'foxtrot',
        ])
          ChannelPalette.fallbackFor(id),
      };
      expect(colors.length, greaterThan(1));
    });
  });
}
