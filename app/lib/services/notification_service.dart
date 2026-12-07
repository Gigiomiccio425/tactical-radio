import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notifiche locali del sistema. Funzionano anche senza un progetto Firebase:
/// sono il fallback immediato per SOS e traffico quando l'app è in background.
class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<String?> _taps = StreamController<String?>.broadcast();

  bool _ready = false;
  bool _permissionAsked = false;
  String? _launchPayload;

  Stream<String?> get taps => _taps.stream;
  bool get ready => _ready;

  /// Payload che ha avviato l'app. Va letto dopo il primo init perché lo
  /// stream broadcast non trattiene gli eventi senza listener.
  String? takeLaunchPayload() {
    final payload = _launchPayload;
    _launchPayload = null;
    return payload;
  }

  static const _alertsChannel = AndroidNotificationDetails(
    'tactical_radio_alerts',
    'Allarmi radio',
    channelDescription:
        'SOS, chiamate di emergenza e avvisi critici della rete tattica.',
    importance: Importance.max,
    priority: Priority.max,
    category: AndroidNotificationCategory.alarm,
    color: Color(0xFFFF5A5A),
    icon: 'ic_stat_radio',
    playSound: true,
    enableVibration: true,
  );

  static const _trafficChannel = AndroidNotificationDetails(
    'tactical_radio_traffic',
    'Traffico radio',
    channelDescription:
        'Messaggi e attività dei canali mentre la radio è in background.',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.message,
    color: Color(0xFF7CF2A1),
    icon: 'ic_stat_radio',
    playSound: true,
    enableVibration: true,
  );

  Future<void> init() async {
    if (_ready) {
      return;
    }
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_radio'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          _taps.add(response.payload);
        },
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        _launchPayload = launch?.notificationResponse?.payload;
        _taps.add(_launchPayload);
      }
      _ready = true;
    } catch (error) {
      debugPrint('Notifiche locali non disponibili: $error');
      _ready = false;
    }
  }

  Future<bool> requestPermission() async {
    if (!_ready) {
      await init();
    }
    if (!_ready) {
      return false;
    }
    if (_permissionAsked) {
      return true;
    }
    _permissionAsked = true;
    try {
      if (Platform.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await android?.requestNotificationsPermission();
        return granted ?? true;
      }
      if (Platform.isIOS || Platform.isMacOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final granted = await ios?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? true;
      }
    } catch (error) {
      debugPrint('Permesso notifiche non richiesto: $error');
    }
    return false;
  }

  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String payload,
    bool critical = false,
  }) async {
    if (!_ready) {
      await init();
    }
    if (!_ready) {
      return;
    }
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: payload,
        notificationDetails: NotificationDetails(
          android: critical ? _alertsChannel : _trafficChannel,
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            interruptionLevel: critical
                ? InterruptionLevel.timeSensitive
                : InterruptionLevel.active,
          ),
        ),
      );
    } catch (error) {
      debugPrint('Notifica non mostrata: $error');
    }
  }

  Future<void> cancelAll() async {
    if (!_ready) {
      return;
    }
    try {
      await _plugin.cancelAll();
    } catch (_) {
      /* best effort */
    }
  }

  Future<void> dispose() async {
    await _taps.close();
  }
}
