import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

@pragma('vm:entry-point')
void tacticalForegroundCallback() {
  FlutterForegroundTask.setTaskHandler(TacticalForegroundHandler());
}

class TacticalForegroundHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

class BackgroundService {
  bool _initialized = false;
  bool _running = false;

  bool get isAndroid => Platform.isAndroid;

  Future<void> start() async {
    if (!Platform.isAndroid || _running) {
      return;
    }
    try {
      if (!_initialized) {
        FlutterForegroundTask.init(
          androidNotificationOptions: AndroidNotificationOptions(
            channelId: 'tactical_radio_service',
            channelName: 'Radio tattica',
            channelDescription:
                'Mantiene la radio in ascolto e la sessione PTT attiva.',
            onlyAlertOnce: true,
            showWhen: true,
          ),
          iosNotificationOptions: IOSNotificationOptions(
            showNotification: false,
            playSound: false,
          ),
          foregroundTaskOptions: ForegroundTaskOptions(
            eventAction: ForegroundTaskEventAction.repeat(60000),
            allowWakeLock: true,
            allowWifiLock: true,
            stopWithTask: false,
            autoRunOnBoot: false,
          ),
        );
        _initialized = true;
      }
      if (await FlutterForegroundTask.isRunningService) {
        _running = true;
        return;
      }
      await FlutterForegroundTask.startService(
        serviceId: 7311,
        notificationTitle: 'Tactical Radio attiva',
        notificationText: 'In ascolto sul relay · PTT pronto',
        notificationIcon: null,
        callback: tacticalForegroundCallback,
        serviceTypes: const [
          ForegroundServiceTypes.dataSync,
          ForegroundServiceTypes.microphone,
        ],
      );
      _running = true;
    } catch (error) {
      debugPrint('Foreground service non avviato: $error');
    }
  }

  Future<void> stop() async {
    if (!Platform.isAndroid || !_running) {
      return;
    }
    try {
      await FlutterForegroundTask.stopService();
    } catch (error) {
      debugPrint('Foreground service non fermato: $error');
    }
    _running = false;
  }
}
