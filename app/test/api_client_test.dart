import 'package:flutter_test/flutter_test.dart';
import 'package:tactical_radio/models/app_settings.dart';
import 'package:tactical_radio/services/api_client.dart';

void main() {
  group('normalizeBaseUrl', () {
    test('trasforma http in https', () {
      expect(
        normalizeBaseUrl('http://relay.local:3000'),
        'https://relay.local:3000',
      );
    });

    test('aggiunge https a un host senza schema', () {
      expect(normalizeBaseUrl('relay.local'), 'https://relay.local');
    });

    test('accetta ws/wss solo come https', () {
      expect(normalizeBaseUrl('ws://relay.local/ws'), 'https://relay.local/ws');
      expect(
        normalizeBaseUrl('wss://relay.local/ws'),
        'https://relay.local/ws',
      );
    });

    test('rimuove lo slash finale e la query', () {
      expect(
        normalizeBaseUrl('https://relay.local:8443/?x=1'),
        'https://relay.local:8443',
      );
    });

    test('rifiuta schemi non web', () {
      expect(
        () => normalizeBaseUrl('ftp://relay.local'),
        throwsFormatException,
      );
    });
  });

  test('le impostazioni radio sopravvivono al round-trip JSON', () {
    const settings = AppSettings(
      outputMuted: true,
      volume: 0.42,
      squelch: 0.18,
      rogerBeep: false,
      sideTone: false,
      pttHold: false,
      offlineMaps: true,
      notificationsEnabled: false,
      lockChannel: true,
    );

    final restored = AppSettings.fromJson(settings.toJson());

    expect(restored.outputMuted, isTrue);
    expect(restored.volume, closeTo(0.42, 0.0001));
    expect(restored.squelch, closeTo(0.18, 0.0001));
    expect(restored.rogerBeep, isFalse);
    expect(restored.sideTone, isFalse);
    expect(restored.pttHold, isFalse);
    expect(restored.offlineMaps, isTrue);
    expect(restored.notificationsEnabled, isFalse);
    expect(restored.lockChannel, isTrue);
  });
}
