import 'package:material_ui/material_ui.dart';

/// Colori "stile team" per i canali: ogni canale ha un colore stabile che
/// identifica il gruppo di operatori in mappa, nella lista canali e nel widget
/// di comunicazione.
class ChannelPalette {
  const ChannelPalette._();

  static const List<Color> colors = <Color>[
    Color(0xFF7CF2A1), // verde
    Color(0xFFFFB454), // ambra
    Color(0xFF65C7FF), // azzurro
    Color(0xFFFF7AD9), // magenta
    Color(0xFFB6F36B), // lime
    Color(0xFFFF9166), // arancio
    Color(0xFF9D8CFF), // viola
    Color(0xFF5CE1E6), // ciano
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
