import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'screens/boot_screen.dart';
import 'screens/home_shell.dart';
import 'screens/pairing_screen.dart';
import 'state/radio_controller.dart';

class TacticalRadioApp extends StatefulWidget {
  const TacticalRadioApp({super.key, required this.firebaseReady});

  final bool firebaseReady;

  @override
  State<TacticalRadioApp> createState() => _TacticalRadioAppState();
}

class _TacticalRadioAppState extends State<TacticalRadioApp>
    with WidgetsBindingObserver {
  late final RadioController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = RadioController(firebaseReady: widget.firebaseReady);
    unawaited(_controller.bootstrap());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_controller.onAppPaused());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_controller.onAppResumed());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<RadioController>.value(
      value: _controller,
      child: MaterialApp(
        title: 'Tactical Radio',
        debugShowCheckedModeBanner: false,
        theme: TacTheme.field(),
        home: const _RootGate(),
      ),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    return Consumer<RadioController>(
      builder: (context, controller, _) {
        final Widget screen;
        if (controller.booting) {
          screen = const BootScreen(key: ValueKey('boot'));
        } else if (controller.session == null) {
          screen = const PairingScreen(key: ValueKey('pairing'));
        } else {
          screen = const HomeShell(key: ValueKey('shell'));
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          child: screen,
        );
      },
    );
  }
}
