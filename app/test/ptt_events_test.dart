import 'package:flutter_test/flutter_test.dart';
import 'package:tactical_radio/state/ptt_events.dart';

const String _me = 'device-me';
const String _other = 'device-other';

void main() {
  group('ptt_start', () {
    test('la mia trasmissione concessa attiva la cattura', () {
      final outcome = applyPttStart(
        local: const PttLocalState(pressed: true, channelId: 'alpha', priority: true),
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: 'alpha',
        talkerDeviceId: _me,
      );

      expect(outcome.local.pressed, isTrue);
      expect(outcome.local.transmitting, isTrue);
      expect(outcome.local.channelId, 'alpha');
      expect(outcome.local.priority, isTrue);
      expect(outcome.stopCapture, isFalse);
      expect(outcome.sendEndFor, isNull);
    });

    test('una trasmissione a me intestata senza pressione va chiusa', () {
      final outcome = applyPttStart(
        local: PttLocalState.idle,
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: 'alpha',
        talkerDeviceId: _me,
      );

      expect(outcome.local, PttLocalState.idle);
      expect(outcome.stopCapture, isTrue);
      expect(outcome.sendEndFor, 'alpha');
    });

    test('un talker remoto su un altro canale non tocca la mia pressione', () {
      final outcome = applyPttStart(
        local: const PttLocalState(pressed: true, transmitting: true, channelId: 'alpha'),
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: 'bravo',
        talkerDeviceId: _other,
      );

      expect(outcome.relevant, isFalse);
      expect(outcome.local.transmitting, isTrue);
      expect(outcome.local.channelId, 'alpha');
      expect(outcome.stopCapture, isFalse);
    });

    test('un talker remoto sul canale attivo non interrompe la mia pressione', () {
      final outcome = applyPttStart(
        local: const PttLocalState(pressed: true, channelId: 'alpha'),
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: 'alpha',
        talkerDeviceId: _other,
      );

      expect(outcome.relevant, isFalse);
      expect(outcome.local.pressed, isTrue);
      expect(outcome.stopCapture, isFalse);
    });

    test('un talker remoto sul canale attivo non ferma la cattura in corso', () {
      final outcome = applyPttStart(
        local: const PttLocalState(pressed: true, transmitting: true, channelId: 'alpha'),
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: 'alpha',
        talkerDeviceId: _other,
      );

      expect(outcome.relevant, isFalse);
      expect(outcome.local.transmitting, isTrue);
      expect(outcome.stopCapture, isFalse);
    });
  });

  group('ptt_end', () {
    test('la fine di una trasmissione su un altro canale non cancella la pressione', () {
      final outcome = applyPttEnd(
        local: const PttLocalState(pressed: true, transmitting: true, channelId: 'alpha'),
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: 'bravo',
        eventDeviceId: _other,
      );

      expect(outcome.relevant, isFalse);
      expect(outcome.local.pressed, isTrue);
      expect(outcome.local.transmitting, isTrue);
      expect(outcome.local.channelId, 'alpha');
      expect(outcome.stopCapture, isFalse);
    });

    test('la fine di una trasmissione su un altro canale non tocca una pressione in attesa', () {
      final outcome = applyPttEnd(
        local: const PttLocalState(pressed: true, channelId: 'alpha'),
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: 'bravo',
        eventDeviceId: _other,
      );

      expect(outcome.relevant, isFalse);
      expect(outcome.local.pressed, isTrue);
      expect(outcome.local.channelId, 'alpha');
    });

    test('la fine della mia trasmissione azzera lo stato e la cattura', () {
      final outcome = applyPttEnd(
        local: const PttLocalState(pressed: true, transmitting: true, channelId: 'alpha'),
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: 'alpha',
        eventDeviceId: _me,
      );

      expect(outcome.local, PttLocalState.idle);
      expect(outcome.stopCapture, isTrue);
    });

    test('la fine di un talker remoto non azzera la mia pressione', () {
      final outcome = applyPttEnd(
        local: const PttLocalState(pressed: true, channelId: 'alpha'),
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: 'alpha',
        eventDeviceId: _other,
      );

      expect(outcome.relevant, isFalse);
      expect(outcome.local.pressed, isTrue);
      expect(outcome.stopCapture, isFalse);
    });

    test('senza canale nell’evento conta solo la mia trasmissione', () {
      final remoto = applyPttEnd(
        local: const PttLocalState(pressed: true, channelId: 'alpha'),
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: null,
        eventDeviceId: _other,
      );
      expect(remoto.relevant, isFalse);
      expect(remoto.local.pressed, isTrue);

      final mio = applyPttEnd(
        local: const PttLocalState(pressed: true, transmitting: true, channelId: 'alpha'),
        myDeviceId: _me,
        activeChannelId: 'alpha',
        eventChannelId: null,
        eventDeviceId: _me,
      );
      expect(mio.relevant, isTrue);
      expect(mio.local, PttLocalState.idle);
      expect(mio.stopCapture, isTrue);
    });
  });
}
