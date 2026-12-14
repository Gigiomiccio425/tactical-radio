import 'package:material_ui/material_ui.dart';

/// Colori "stile team" per i canali: ogni canale ha un colore stabile che
/// identifica il gruppo di operatori in mappa, nella lista canali e nel widget
/// di comunicazione.
class ChannelPalette {
  const ChannelPalette._();

  static const List<Color> colors = <Color>[
    Color(0xFF2E8B67), // verde
    Color(0xFFC97A1A), // ambra
    Color(0xFF2F86C4), // azzurro
    Color(0xFFC24A9A), // magenta
    Color(0xFF6E9A24), // lime
    Color(0xFFD0592F), // arancio
    Color(0xFF6E63D8), // viola
    Color(0xFF1E97A0), // ciano
  ];

  static const List<String> names = <String>[
    'VERDE',
    'AMBRA',
    'AZZURRO',
    'MAGENTA',
    'LIME',
    'ARANCIO',
    'VIOLA',
    'CIANO',
  ];

  static Color at(int index) {
    final safe = index < 0 ? 0 : index;
    return colors[safe % colors.length];
  }

  static String nameAt(int index) {
    final safe = index < 0 ? 0 : index;
    return names[safe % names.length];
  }

  /// Colore di riserva quando il canale non è (ancora) nella lista locale:
  /// stesso id, stesso colore su tutti i dispositivi.
  static Color fallbackFor(String id) {
    var hash = 7;
    for (final unit in id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return colors[hash % colors.length];
  }
}
