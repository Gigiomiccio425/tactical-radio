import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tactical_radio/core/theme.dart';
import 'package:tactical_radio/widgets/ptt_button.dart';

void main() {
  testWidgets('renders the tactical PTT button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TacTheme.dark(),
        home: Scaffold(
          body: Center(
            child: PttButton(
              enabled: true,
              transmitting: false,
              pressed: false,
              busy: false,
              onPressStart: () {},
              onPressEnd: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('PTT'), findsOneWidget);
    expect(find.text('TIENI PREMUTO PER PARLARE'), findsOneWidget);
  });
}
