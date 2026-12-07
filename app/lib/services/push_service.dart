import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api_client.dart';

class PushService {
  PushService({required this.available});

  final bool available;
  final StreamController<String?> _taps = StreamController<String?>.broadcast();
  StreamSubscription<RemoteMessage>? _openedSub;
  StreamSubscription<String>? _tokenSub;

  Stream<String?> get taps => _taps.stream;

  Future<String?> register(ApiClient api) async {
    if (!available) {
      return null;
    }
    try {
      if (Firebase.apps.isEmpty) {
        return null;
      }
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      await messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: true,
      );
      _listenTaps(messaging);
      final token = await messaging.getToken();
      if (token == null || token.isEmpty) {
        return null;
      }
      await api.registerPushToken(
        pushToken: token,
        platform: defaultTargetPlatform == TargetPlatform.iOS
            ? 'ios'
            : 'android',
      );
      _tokenSub ??= messaging.onTokenRefresh.listen((fresh) {
        unawaited(
          api.registerPushToken(
            pushToken: fresh,
            platform: defaultTargetPlatform == TargetPlatform.iOS
                ? 'ios'
                : 'android',
          ),
        );
      });
      return token;
    } catch (error) {
      debugPrint('Registrazione push non riuscita: $error');
      return null;
    }
  }

  void _listenTaps(FirebaseMessaging messaging) {
    _openedSub ??= FirebaseMessaging.onMessageOpenedApp.listen((message) {
      _taps.add(_payloadFor(message));
    });
    unawaited(
      messaging.getInitialMessage().then((message) {
        if (message != null) {
          _taps.add(_payloadFor(message));
        }
      }),
    );
  }

  String? _payloadFor(RemoteMessage message) {
    final type = message.data['type']?.toString();
    if (type == null) {
      return null;
    }
    final channelId = message.data['channelId']?.toString();
    return channelId == null ? type : '$type|$channelId';
  }

  StreamSubscription<RemoteMessage> listenForeground(
    void Function(RemoteMessage message) onMessage,
  ) {
    if (!available) {
      return const Stream<RemoteMessage>.empty().listen((_) {});
    }
    return FirebaseMessaging.onMessage.listen(onMessage);
  }

  /// Payload JSON usato dal server per le notifiche FCM (utile nei test).
  static String encodePayload(Map<String, String> data) => jsonEncode(data);

  Future<void> dispose() async {
    await _openedSub?.cancel();
    await _tokenSub?.cancel();
    await _taps.close();
  }
}
