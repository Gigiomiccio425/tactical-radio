import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tactical_radio/core/theme.dart';
import 'package:tactical_radio/widgets/ptt_button.dart';

Widget _host(PttButton button) {
  return MaterialApp(
    theme: TacTheme.dark(),
    home: Scaffold(body: Center(child: button)),
  );
}

PttButton _button({
  bool enabled = true,
  bool transmitting = false,
  bool pressed = false,
  bool busy = false,
  bool priority = false,
  bool latched = false,
  String? talker,
  VoidCallback? onPressStart,
  VoidCallback? onPressEnd,
}) {
  return PttButton(
    enabled: enabled,
    transmitting: transmitting,
    pressed: pressed,
    busy: busy,
    priority: priority,
    latched: latched,
    talker: talker,
    onPressStart: onPressStart ?? () {},
    onPressEnd: onPressEnd ?? () {},
  );
}

void main() {
  testWidgets('mostra lo stato di riposo', (tester) async {
    await tester.pumpWidget(_host(_button()));

    expect(find.text('PTT'), findsOneWidget);
    expect(find.text('TIENI PREMUTO PER PARLARE'), findsOneWidget);
  });

  testWidgets('premere e rilasciare chiama inizio e fine trasmissione', (
    tester,
  ) async {
    var starts = 0;
    var ends = 0;
    await tester.pumpWidget(
      _host(_button(onPressStart: () => starts++, onPressEnd: () => ends++)),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PttButton)),
    );
    await tester.pump();
    expect(starts, 1);
    expect(ends, 0);

    await gesture.up();
    await tester.pump();
    expect(ends, 1);
  });

  testWidgets('un gesto annullato chiude comunque la trasmissione', (
    tester,
  ) async {
    var ends = 0;
    await tester.pumpWidget(_host(_button(onPressEnd: () => ends++)));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PttButton)),
    );
    await tester.pump();
    await gesture.cancel();
    await tester.pump();

    expect(ends, 1);
  });

  testWidgets('da disabilitato non avvia la trasmissione', (tester) async {
    var starts = 0;
    await tester.pumpWidget(
      _host(_button(enabled: false, onPressStart: () => starts++)),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PttButton)),
    );
    await tester.pump();
    expect(starts, 0);

    await gesture.up();
    await tester.pump();
  });

  testWidgets('mostra ON AIR durante la trasmissione', (tester) async {
    await tester.pumpWidget(_host(_button(transmitting: true)));
    await tester.pump();

    expect(find.text('ON AIR'), findsOneWidget);
    expect(find.text('TRASMISSIONE IN CORSO'), findsOneWidget);

    // Stop the repeating pulse animation before the test ends.
    await tester.pumpWidget(_host(_button()));
    await tester.pump();
    expect(find.text('PTT'), findsOneWidget);
  });

  testWidgets('mostra la ricezione con il nominativo e permette di parlare', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_button(busy: true, talker: 'ALFA-1')));

    expect(find.text('RICEZIONE · ALFA-1 · PUOI PARLARE'), findsOneWidget);
  });

  testWidgets('mostra la ricezione anche senza nominativo', (tester) async {
    await tester.pumpWidget(_host(_button(busy: true)));

    expect(find.text('RICEZIONE · PUOI PARLARE'), findsOneWidget);
  });

  testWidgets('mostra apertura canale durante la pressione', (tester) async {
    await tester.pumpWidget(_host(_button(pressed: true)));

    expect(find.text('APERTURA CANALE…'), findsOneWidget);
  });

  testWidgets('indica la priorità della centrale', (tester) async {
    await tester.pumpWidget(_host(_button(priority: true)));

    expect(find.text('PRIORITÀ CENTRALE'), findsOneWidget);
    expect(find.text('PUSH TO TALK'), findsNothing);
  });

  testWidgets(
    'canale aperto: un tocco apre la trasmissione senza tenerla premuta',
    (tester) async {
      var starts = 0;
      var ends = 0;

      await tester.pumpWidget(
        _host(
          _button(
            latched: true,
            onPressStart: () => starts++,
            onPressEnd: () => ends++,
          ),
        ),
      );

      await tester.tap(find.byType(PttButton));
      await tester.pump();

      expect(starts, 1);
      expect(ends, 0);
      expect(find.text('MANI LIBERE · TOCCA PER PARLARE'), findsOneWidget);
    },
  );

  testWidgets('canale aperto: un secondo tocco chiude la trasmissione', (
    tester,
  ) async {
    var ends = 0;

    await tester.pumpWidget(
      _host(
        _button(latched: true, transmitting: true, onPressEnd: () => ends++),
      ),
    );

    await tester.tap(find.byType(PttButton));
    await tester.pump();

    expect(ends, 1);
    expect(find.text('TRASMISSIONE · TOCCA PER CHIUDERE'), findsOneWidget);

    // Stop the repeating pulse animation before the test ends.
    await tester.pumpWidget(_host(_button(latched: true)));
    await tester.pump();
  });
}
