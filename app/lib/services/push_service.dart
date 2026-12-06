import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api_client.dart';

class PushService {
  PushService({required this.available});

  final bool available;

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
      final token = await messaging.getToken();
      if (token == null || token.isEmpty) {
        return null;
      }
      await api.registerPushToken(
        pushToken: token,
        platform: Platform.isIOS ? 'ios' : 'android',
      );
      return token;
    } catch (error) {
      debugPrint('Registrazione push non riuscita: $error');
      return null;
    }
  }

  StreamSubscription<RemoteMessage> listenForeground(
    void Function(RemoteMessage message) onMessage,
  ) {
    if (!available) {
      return const Stream<RemoteMessage>.empty().listen((_) {});
    }
    return FirebaseMessaging.onMessage.listen(onMessage);
  }
}
