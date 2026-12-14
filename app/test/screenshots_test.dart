import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:tactical_radio/core/theme.dart';
import 'package:tactical_radio/models/incident.dart';
import 'package:tactical_radio/models/member.dart';
import 'package:tactical_radio/models/message.dart';
import 'package:tactical_radio/models/tactical_channel.dart';
import 'package:tactical_radio/screens/chat_screen.dart';
import 'package:tactical_radio/screens/control_center_screen.dart';
import 'package:tactical_radio/screens/direct_chat_screen.dart';
import 'package:tactical_radio/screens/home_shell.dart';
import 'package:tactical_radio/screens/operators_screen.dart';
import 'package:tactical_radio/screens/tools_screen.dart';
import 'package:tactical_radio/state/radio_controller.dart';

const _size = Size(390, 844);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.record/messages'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
    await _loadFonts();
  });

  testWidgets('centro di controllo 390x844', (tester) async {
    await _pumpScreen(
      tester,
      (controller) => ControlCenterScreen(
        onOpenChat: () {},
        onOpenOperators: () {},
        onOpenTools: () {},
      ),
    );
    await _capture(tester, 'centro');
  });

  testWidgets('operatori 390x844', (tester) async {
    await _pumpScreen(
      tester,
      (controller) => const OperatorsScreen(),
    );
    await _capture(tester, 'operatori');
  });

  testWidgets('chat di canale 390x844', (tester) async {
    await _pumpScreen(
      tester,
      (controller) => ChatScreen(onOpenMap: () {}),
    );
    await _capture(tester, 'chat_canale');
  });

  testWidgets('scheda operatore 390x844', (tester) async {
    await _pumpScreen(
      tester,
      (controller) => const OperatorsScreen(),
    );
    await tester.tap(find.text('ALFA 01'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('CHAT DIRETTA'), findsOneWidget);
    await _capture(tester, 'scheda_operatore');
  });

  testWidgets('chat diretta 390x844', (tester) async {
    await _pumpScreen(
      tester,
      (controller) => const DirectChatScreen(peerId: 'dev-bravo'),
      home: true,
    );
    await _capture(tester, 'chat_diretta');
  });

  testWidgets('scegli operatore 390x844', (tester) async {
    await _pumpScreen(
      tester,
      (controller) => ChatScreen(onOpenMap: () {}),
    );
    await tester.tap(find.byTooltip('Chat diretta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Scegli operatore'), findsOneWidget);
    await _capture(tester, 'scegli_operatore');
  });

  testWidgets('chat diretta in ricezione 390x844', (tester) async {
    await _pumpScreen(
      tester,
      (controller) => const DirectChatScreen(peerId: 'dev-bravo'),
      home: true,
      incomingDirect: true,
    );
    await _capture(tester, 'chat_diretta_ricezione');
  });

  testWidgets('shell con tab 390x844', (tester) async {
    await _pumpScreen(tester, (controller) => const HomeShell(), home: true);
    await tester.tap(find.text('Chat').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await _capture(tester, 'shell_chat');
    await tester.tap(find.text('Strumenti').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await _capture(tester, 'shell_strumenti');
  });

  testWidgets('strumenti 390x844', (tester) async {
    await _pumpScreen(
      tester,
      (controller) => ToolsScreen(
        onOpenChat: () {},
        onOpenMap: () {},
        onOpenOperators: () {},
      ),
    );
    await _capture(tester, 'strumenti');
  });

  testWidgets('dispatch centrale 390x844', (tester) async {
    await _pumpScreen(tester, (controller) => const HomeShell(), home: true);
    expect(find.text('Centrale operativa'), findsOneWidget);
    await _capture(tester, 'dispatch_centrale');
  });

  testWidgets('dispatch unità 390x844', (tester) async {
    await _pumpScreen(tester, (controller) => const HomeShell(), home: true);
    await tester.tap(find.text('UNITÀ 3'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await _capture(tester, 'dispatch_unita');
  });

  testWidgets('dispatch nuova chiamata 390x844', (tester) async {
    await _pumpScreen(tester, (controller) => const HomeShell(), home: true);
    await tester.tap(find.text('NUOVA').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Apri una chiamata'), findsOneWidget);
    await _capture(tester, 'dispatch_nuova');
  });

  testWidgets('dispatch dettaglio chiamata 390x844', (tester) async {
    await _pumpScreen(tester, (controller) => const HomeShell(), home: true);
    await tester.tap(find.text('Persona a terra al mercato'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('CRONOLOGIA · 2'), findsOneWidget);
    await _capture(tester, 'dispatch_chiamata');
    await tester.tap(find.text('GESTISCI'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _capture(tester, 'dispatch_assegna');
  });

  testWidgets('dispatch broadcast 390x844', (tester) async {
    await _pumpScreen(tester, (controller) => const HomeShell(), home: true);
    await tester.tap(find.text('BROADCAST'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('COMUNICAZIONE A TUTTE LE UNITÀ'), findsOneWidget);
    await _capture(tester, 'dispatch_broadcast');
  });

  testWidgets('dispatch contatti 390x844', (tester) async {
    await _pumpScreen(tester, (controller) => const HomeShell(), home: true);
    await tester.tap(find.text('CONTATTI'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Contatti'), findsOneWidget);
    await _capture(tester, 'dispatch_contatti');
  });

  testWidgets('unità con chiamata assegnata 390x844', (tester) async {
    await _pumpScreen(
      tester,
      (controller) => const HomeShell(),
      home: true,
      myRole: 'operator',
      assignedToMe: true,
    );
    expect(find.text('CHIAMATA ASSEGNATA · CAD-014'), findsOneWidget);
    expect(find.text('Dispatch'), findsNothing);
    await _capture(tester, 'unita_chiamata');
    await tester.tap(find.text('Persona a terra al mercato'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('CRONOLOGIA · 2'), findsOneWidget);
    expect(find.text('GESTISCI'), findsNothing);
    await _capture(tester, 'unita_chiamata_dettaglio');
  });
}

Future<void> _pumpScreen(
  WidgetTester tester,
  Widget Function(RadioController controller) builder, {
  bool home = false,
  bool incomingDirect = false,
  String myRole = 'commander',
  bool assignedToMe = false,
}) async {
  tester.view.physicalSize = _size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final controller = RadioController(firebaseReady: false);
  addTearDown(controller.dispose);
  controller.seedPreview(
    myId: 'dev-me',
    callsign: 'ALFA 01',
    role: myRole,
    channels: const [
      TacticalChannel(id: 'alpha', name: 'ALPHA', frequency: '446.031'),
      TacticalChannel(id: 'bravo', name: 'BRAVO', frequency: '446.056'),
    ],
    members: [
      Member(
        deviceId: 'dev-me',
        callsign: 'ALFA 01',
        role: myRole,
        online: true,
        status: TacticalStatus.inService,
        channels: const ['alpha', 'bravo'],
        lastSeenAt: DateTime(2026, 12, 14, 12, 10),
        location: const LatLng(41.9028, 12.4964),
        battery: 86,
      ),
      Member(
        deviceId: 'dev-bravo',
        callsign: 'BRAVO 02',
        role: 'operator',
        online: true,
        status: TacticalStatus.inService,
        channels: const ['alpha', 'bravo'],
        lastSeenAt: DateTime(2026, 12, 14, 12, 10),
        location: const LatLng(41.9046, 12.5012),
        battery: 64,
      ),
      Member(
        deviceId: 'dev-charlie',
        callsign: 'CHARLIE 03',
        role: 'commander',
        online: true,
        status: TacticalStatus.busy,
        channels: const ['alpha'],
        lastSeenAt: DateTime(2026, 12, 14, 12, 10),
        location: const LatLng(41.8995, 12.4915),
        battery: 91,
      ),
      Member(
        deviceId: 'dev-delta',
        callsign: 'DELTA 04',
        role: 'dispatcher',
        online: true,
        status: TacticalStatus.noFurther,
        channels: const ['alpha', 'bravo'],
        lastSeenAt: DateTime(2026, 12, 14, 12, 11),
        location: const LatLng(41.9071, 12.4998),
        battery: 73,
      ),
    ],
    incidents: [
      Incident(
        id: 'CAD-014',
        title: 'Persona a terra al mercato',
        category: IncidentCategory.medical,
        priority: IncidentPriority.p1,
        status: IncidentStatus.enroute,
        createdAt: DateTime(2026, 12, 14, 12, 1),
        updatedAt: DateTime(2026, 12, 14, 12, 9),
        createdByCallsign: 'CENTRALE',
        assignedDeviceIds: [
          'dev-bravo',
          'dev-delta',
          if (assignedToMe) 'dev-me',
        ],
        notes: [
          IncidentNote(
            id: 'n1',
            authorCallsign: 'CENTRALE',
            text: 'Allertato 118. Accesso dal lato est del mercato.',
            at: DateTime(2026, 12, 14, 12, 3),
          ),
          IncidentNote(
            id: 'n2',
            authorCallsign: 'CENTRALE',
            text: 'BRAVO 02 in arrivo tra 2 minuti.',
            at: DateTime(2026, 12, 14, 12, 9),
          ),
        ],
        summary: 'Donna cosciente, dolore al braccio. Area affollata.',
        lat: 41.9009,
        lng: 12.4938,
        locationLabel: 'Via del Mercato 4',
      ),
      Incident(
        id: 'CAD-013',
        title: 'Veicolo fermo in corsia',
        category: IncidentCategory.traffic,
        priority: IncidentPriority.p2,
        status: IncidentStatus.incoming,
        createdAt: DateTime(2026, 12, 14, 11, 52),
        updatedAt: DateTime(2026, 12, 14, 11, 52),
        createdByCallsign: 'CENTRALE',
        assignedDeviceIds: const [],
        notes: const [],
        summary: 'Furgone in avaria, corsia di destra ostruita.',
        lat: 41.9062,
        lng: 12.4891,
        locationLabel: 'Via Appia Nuova',
      ),
      Incident(
        id: 'CAD-012',
        title: 'Allarme cancello est',
        category: IncidentCategory.security,
        priority: IncidentPriority.p3,
        status: IncidentStatus.closed,
        createdAt: DateTime(2026, 12, 14, 10, 20),
        updatedAt: DateTime(2026, 12, 14, 10, 55),
        createdByCallsign: 'CENTRALE',
        assignedDeviceIds: const ['dev-charlie'],
        notes: const [],
        lat: 41.8972,
        lng: 12.5024,
        locationLabel: 'Deposito est',
      ),
    ],
    activeChannelId: 'alpha',
    ownLocation: const LatLng(41.9028, 12.4964),
    channelMessages: {
      'alpha': [
        ChatMessage(
          id: 'm1',
          channelId: 'alpha',
          fromDeviceId: 'dev-bravo',
          fromCallsign: 'BRAVO 02',
          sentAt: DateTime(2026, 12, 14, 12, 3),
          text: 'Passo a nord del ponte. Tutto tranquillo.',
          isMine: false,
        ),
        ChatMessage(
          id: 'm2',
          channelId: 'alpha',
          fromDeviceId: 'dev-me',
          fromCallsign: 'ALFA 01',
          sentAt: DateTime(2026, 12, 14, 12, 4),
          text: 'Ricevuto. Mantieni posizione e riporta ogni movimento.',
          isMine: true,
        ),
        ChatMessage(
          id: 'm3',
          channelId: 'alpha',
          fromDeviceId: 'dev-charlie',
          fromCallsign: 'CHARLIE 03',
          sentAt: DateTime(2026, 12, 14, 12, 8),
          text: 'POSIZIONE 41.898200, 12.489100\n'
              'https://maps.google.com/?q=41.8982,12.4891',
          isMine: false,
        ),
      ],
    },
    directMessages: {
      'dev-bravo': [
        DirectChatMessage(
          id: 'd1',
          peerId: 'dev-bravo',
          fromDeviceId: 'dev-bravo',
          fromCallsign: 'BRAVO 02',
          sentAt: DateTime(2026, 12, 14, 12, 5),
          text: 'Mi ricevi in diretta?',
          isMine: false,
        ),
        DirectChatMessage(
          id: 'd2',
          peerId: 'dev-bravo',
          fromDeviceId: 'dev-me',
          fromCallsign: 'ALFA 01',
          sentAt: DateTime(2026, 12, 14, 12, 6),
          text: 'Ti ricevo forte e chiaro.',
          isMine: true,
        ),
        DirectChatMessage(
          id: 'd3',
          peerId: 'dev-bravo',
          fromDeviceId: 'dev-bravo',
          fromCallsign: 'BRAVO 02',
          sentAt: DateTime(2026, 12, 14, 12, 7),
          text: 'Ok, resto in ascolto sul punto 3.',
          isMine: false,
        ),
      ],
    },
    activeDirectId: 'dev-bravo',
    directTalkerPeerId: incomingDirect ? 'dev-bravo' : null,
    directTalkerCallsign: incomingDirect ? 'BRAVO 02' : null,
  );

  final content = home
      ? builder(controller)
      : Scaffold(
          backgroundColor: TacColors.bg,
          body: SafeArea(child: builder(controller)),
        );

  await tester.pumpWidget(
    ChangeNotifierProvider<RadioController>.value(
      value: controller,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: TacTheme.field(),
        home: content,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 120));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _capture(WidgetTester tester, String name) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );
}

Future<void> _loadFonts() async {
  final materialFonts = _materialFontsDirectory();
  if (materialFonts == null) {
    throw StateError('Font Material non trovati nel Flutter SDK.');
  }
  final roboto = FontLoader('Roboto');
  final mono = FontLoader('JetBrainsMono');
  final icons = FontLoader('MaterialIcons');
  for (final name in ['Roboto-Regular', 'Roboto-Medium', 'Roboto-Bold']) {
    roboto.addFont(_font('$materialFonts/$name.ttf'));
  }
  for (final name in [
    'JetBrainsMono-Regular',
    'JetBrainsMono-Medium',
    'JetBrainsMono-Bold',
  ]) {
    mono.addFont(_font('assets/fonts/$name.ttf'));
  }
  icons.addFont(_font('$materialFonts/MaterialIcons-Regular.otf'));
  await Future.wait([roboto.load(), mono.load(), icons.load()]);
}

Future<ByteData> _font(String path) async {
  final bytes = await File(path).readAsBytes();
  return ByteData.view(bytes.buffer);
}

String? _materialFontsDirectory() {
  final roots = <String>[
    if (Platform.environment['FLUTTER_ROOT'] case final root?) root,
  ];
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    roots.add(dir.path);
    dir = dir.parent;
  }
  for (final root in roots) {
    final candidate = Directory('$root/bin/cache/artifacts/material_fonts');
    if (candidate.existsSync()) {
      return candidate.path;
    }
  }
  return null;
}
