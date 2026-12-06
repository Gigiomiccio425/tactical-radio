import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/format.dart';
import '../models/app_settings.dart';
import '../models/member.dart';
import '../models/message.dart';
import '../models/scanned_payload.dart';
import '../models/session.dart';
import '../models/sos_event.dart';
import '../models/tactical_channel.dart';
import '../services/api_client.dart';
import '../services/audio_service.dart';
import '../services/background_service.dart';
import '../services/crypto_service.dart';
import '../services/location_service.dart';
import '../services/push_service.dart';
import '../services/recording_service.dart';
import '../services/relay_service.dart';
import '../services/storage_service.dart';
import 'ptt_events.dart';

class RadioController extends ChangeNotifier {
  RadioController({required bool firebaseReady})
      : _firebaseReady = firebaseReady,
        _push = PushService(available: firebaseReady) {
    _relayEventsSub = _relay.events.listen(_handleEvent);
    _relayStatesSub = _relay.states.listen(_handleRelayState);
    _levelTimer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      final current = level.value;
      if (_transmitting || _talkerDeviceId != null) {
        return;
      }
      if (current < 0.006) {
        if (current != 0) {
          level.value = 0;
        }
        return;
      }
      level.value = (current * 0.72).clamp(0.0, 1.0);
    });
  }

  final StorageService _storage = StorageService();
  final RelayService _relay = RelayService();
  final AudioService _audio = AudioService();
  final LocationService _location = LocationService();
  final TrafficRecorder _recorder = TrafficRecorder();
  final BackgroundService _background = BackgroundService();
  final PushService _push;
  final bool _firebaseReady;

  late final StreamSubscription<Map<String, dynamic>> _relayEventsSub;
  late final StreamSubscription<RelayConnectionState> _relayStatesSub;
  late final Timer _levelTimer;
  StreamSubscription<RemoteMessage>? _pushSubscription;

  final ValueNotifier<double> level = ValueNotifier<double>(0);

  Session? _session;
  ApiClient? _api;
  AppSettings _settings = AppSettings.defaults();
  bool _booting = true;
  bool _bootstrapped = false;
  bool _pairing = false;
  String? _pairError;
  String? _notice;
  bool _disposed = false;

  List<TacticalChannel> _channels = <TacticalChannel>[];
  final Map<String, Member> _members = <String, Member>{};
  final Map<String, List<ChatMessage>> _messagesByChannel = <String, List<ChatMessage>>{};
  final Map<String, ChannelCipher> _ciphers = <String, ChannelCipher>{};
  final Map<String, int> _unread = <String, int>{};
  final Set<String> _joined = <String>{};
  String? _activeChannelId;

  RelayConnectionState _connection = RelayConnectionState.disconnected;
  bool _authenticated = false;
  bool _audioReady = false;
  bool _pushRegistered = false;

  bool _pttPressed = false;
  bool _transmitting = false;
  bool _pttPriorityRequested = false;
  String? _pendingChannel;
  String? _talkerDeviceId;
  String? _talkerCallsign;
  String? _talkerChannelId;
  bool _talkerPriority = false;
  int _audioSeq = 0;
  Future<void> _txChain = Future<void>.value();
  Future<void> _audioChain = Future<void>.value();
  Future<void> _messageChain = Future<void>.value();

  LatLng? _ownLocation;
  DateTime? _ownLocationAt;
  SosEvent? _activeSos;
  bool _sirenMuted = false;
  bool _recordingEnabled = false;
  List<RecordingEntry> _recordings = <RecordingEntry>[];

  // ---------------------------------------------------------------------------
  // Read-only state
  // ---------------------------------------------------------------------------

  Session? get session => _session;
  AppSettings get settings => _settings;
  bool get booting => _booting;
  bool get bootstrapped => _bootstrapped;
  bool get pairing => _pairing;
  String? get pairError => _pairError;
  String? get notice => _notice;
  RelayConnectionState get relayState => _connection;
  bool get authenticated => _authenticated;
  bool get isConnected => _authenticated && _relay.isConnected;
  bool get audioReady => _audioReady;
  bool get firebaseReady => _firebaseReady;
  bool get pushRegistered => _pushRegistered;
  bool get isCommander => _session?.device.isCommander ?? false;
  String get callsign => _session?.device.callsign ?? '—';
  String? get myId => _session?.device.id;

  List<TacticalChannel> get channels => List<TacticalChannel>.unmodifiable(_channels);
  List<Member> get members => _members.values.toList(growable: false);
  Map<String, int> get unread => Map<String, int>.unmodifiable(_unread);
  int unreadFor(String channelId) => _unread[channelId] ?? 0;

  TacticalChannel? get activeChannel {
    final id = _activeChannelId;
    if (id == null) {
      return null;
    }
    return _channels.firstWhereOrNull((channel) => channel.id == id);
  }

  String? get activeChannelId => _activeChannelId;
  List<ChatMessage> get activeMessages =>
      List<ChatMessage>.unmodifiable(_messagesByChannel[_activeChannelId] ?? const []);
  List<Member> get activeMembers {
    final id = _activeChannelId;
    if (id == null) {
      return const [];
    }
    final list = _members.values.where((member) => member.channels.contains(id)).toList();
    list.sort((a, b) {
      if (a.deviceId == myId) return -1;
      if (b.deviceId == myId) return 1;
      if (a.online != b.online) return a.online ? -1 : 1;
      return a.callsign.compareTo(b.callsign);
    });
    return list;
  }

  Member? get me {
    final id = myId;
    return id == null ? null : _members[id];
  }

  TacticalStatus get myStatus => me?.status ?? TacticalStatus.inService;
  bool get pttPressed => _pttPressed;
  bool get isTransmitting => _transmitting;
  bool get isBusy => _busyTalker;
  String? get talkerCallsign => _talkerCallsign;
  bool get talkerPriority => _talkerPriority;
  bool get pttPriorityRequested => _pttPriorityRequested;

  /// Il canale è occupato solo se il talker è su quello attivo: una
  /// trasmissione su un altro canale non deve bloccare la nostra pressione.
  bool get _busyTalker {
    final talker = _talkerDeviceId;
    final channelId = _activeChannelId;
    return talker != null &&
        talker != myId &&
        channelId != null &&
        _talkerChannelId == channelId;
  }

  PttLocalState get _localPtt => PttLocalState(
        pressed: _pttPressed,
        transmitting: _transmitting,
        channelId: _pendingChannel,
        priority: _pttPriorityRequested,
      );
  SosEvent? get activeSos => _activeSos;
  bool get sirenMuted => _sirenMuted;
  bool get recordingEnabled => _recordingEnabled;
  bool get locationSharing => _settings.shareLocation;
  LatLng? get ownLocation => _ownLocation;
  DateTime? get ownLocationAt => _ownLocationAt;
  List<RecordingEntry> get recordings => List<RecordingEntry>.unmodifiable(_recordings);

  bool hasChannelKey(String channelId) => _ciphers.containsKey(channelId);
  String? channelKey(String channelId) => _ciphers[channelId]?.keyBase64;

  // ---------------------------------------------------------------------------
  // Boot & pairing
  // ---------------------------------------------------------------------------

  Future<void> bootstrap() async {
    _booting = true;
    _notify();
    try {
      _settings = await _storage.loadSettings();
      _recordingEnabled = _settings.recordingEnabled;
      _session = await _storage.loadSession();
      if (_session != null) {
        _api = ApiClient(
          baseUrl: _session!.server.baseUrl,
          token: _session!.token,
        );
        await _loadKeys();
        await _startConnection();
      }
    } catch (error) {
      _setNotice('Avvio non riuscito: $error');
    } finally {
      _booting = false;
      _bootstrapped = true;
      _notify();
    }
  }

  Future<bool> pair({required String baseUrl, required String code}) async {
    _pairing = true;
    _pairError = null;
    _notify();
    try {
      final normalized = normalizeBaseUrl(baseUrl);
      final api = ApiClient(baseUrl: normalized);
      final result = await api.pair(
        code: code,
        deviceName: Platform.isIOS ? 'iPhone' : 'Android device',
      );
      api.token = result.token;
      final session = Session(
        token: result.token,
        device: result.device,
        server: result.server,
      );
      await _storage.saveSession(session);
      _session = session;
      _api = api;
      _channels = result.channels;
      _joined
        ..clear()
        ..addAll(result.device.channels);
      await _loadKeys();
      await _startConnection();
      _pairing = false;
      _notify();
      return true;
    } catch (error) {
      _pairing = false;
      _pairError = humanizeApiError(error);
      _notify();
      return false;
    }
  }

  Future<void> retryConnection() async {
    if (_session == null) {
      return;
    }
    _setNotice('Riconnessione al relay…');
    await _startConnection();
  }

  Future<void> logout() async {
    await _relay.close();
    await _location.stop();
    await _background.stop();
    await _audio.stopSiren();
    await _audio.stopCapture();
    await _pushSubscription?.cancel();
    _pushSubscription = null;
    await _storage.clearSession();

    _session = null;
    _api = null;
    _authenticated = false;
    _connection = RelayConnectionState.disconnected;
    _channels = <TacticalChannel>[];
    _members.clear();
    _messagesByChannel.clear();
    _ciphers.clear();
    _unread.clear();
    _joined.clear();
    _activeChannelId = null;
    _activeSos = null;
    _sirenMuted = false;
    _recordings = <RecordingEntry>[];
    _ownLocation = null;
    _ownLocationAt = null;
    _talkerDeviceId = null;
    _talkerCallsign = null;
    _talkerChannelId = null;
    _talkerPriority = false;
    _pttPressed = false;
    _transmitting = false;
    _pendingChannel = null;
    _pushRegistered = false;
    _notice = null;
    _audio.clearPlayback();
    _notify();
  }

  Future<void> _loadKeys() async {
    final keys = await _storage.loadChannelKeys();
    for (final entry in keys.entries) {
      try {
        _ciphers[entry.key] = ChannelCipher(entry.value);
      } catch (error) {
        debugPrint('Chiave canale non valida ${entry.key}: $error');
      }
    }
  }

  Future<void> _startConnection() async {
    final session = _session;
    if (session == null) {
      return;
    }
    if (!_audioReady) {
      try {
        await _audio.init();
        _audioReady = true;
      } catch (error) {
        _audioReady = false;
        debugPrint('Audio non inizializzato: $error');
      }
    }
    await _relay.connect(baseUrl: session.server.baseUrl, token: session.token);
  }

  // ---------------------------------------------------------------------------
  // WebSocket events
  // ---------------------------------------------------------------------------

  void _handleRelayState(RelayConnectionState state) {
    _connection = state;
    if (state == RelayConnectionState.disconnected ||
        state == RelayConnectionState.reconnecting) {
      _authenticated = false;
      _talkerDeviceId = null;
      _talkerCallsign = null;
      _talkerChannelId = null;
      _talkerPriority = false;
      _audio.clearPlayback();
      if (_transmitting || _pttPressed) {
        unawaited(_stopLocalTransmit(notify: false));
      }
    }
    _notify();
  }

  void _handleEvent(Map<String, dynamic> message) {
    if (_disposed) {
      return;
    }
    final type = message['type']?.toString();
    switch (type) {
      case 'auth_ok':
        _handleAuthOk(message);
        break;
      case 'channel_joined':
        _handleChannelJoined(message);
        break;
      case 'channel_created':
        final json = message['channel'];
        if (json is Map<String, dynamic>) {
          final channel = TacticalChannel.fromJson(json);
          if (!_channels.any((candidate) => candidate.id == channel.id)) {
            _channels = [..._channels, channel];
            _notify();
          }
        }
        break;
      case 'presence':
        _handlePresence(message);
        break;
      case 'location':
        _handleLocation(message);
        break;
      case 'status':
        _handleStatusEvent(message);
        break;
      case 'ptt_start':
        _handlePttStart(message);
        break;
      case 'ptt_end':
        _handlePttEnd(message);
        break;
      case 'ptt_denied':
        _handlePttDenied(message);
        break;
      case 'audio':
        _enqueueAudio(message);
        break;
      case 'message':
        _enqueueMessage(message);
        break;
      case 'sos':
        _handleSos(message);
        break;
      case 'sos_ack':
        _handleSosAck(message);
        break;
      case 'sos_resolved':
        _handleSosResolved(message);
        break;
      case 'error':
        _handleServerError(message);
        break;
      case '__socket_error':
        if (_authenticated) {
          _setNotice('Connessione al relay interrotta. Riconnessione…');
        }
        break;
    }
  }

  void _handleAuthOk(Map<String, dynamic> message) {
    if (_session == null) {
      return;
    }
    _authenticated = true;
    _notice = null;
    final deviceJson = message['device'];
    if (deviceJson is Map<String, dynamic>) {
      final updated = DeviceProfile.fromJson(deviceJson);
      _session = _session!.copyWith(device: updated);
      unawaited(_storage.saveSession(_session!));
    }
    _channels = (message['channels'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TacticalChannel.fromJson)
        .toList();
    _members
      ..clear()
      ..addEntries(
        (message['members'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map((json) {
          final member = Member.fromJson(json);
          return MapEntry(member.deviceId, member);
        }),
      );
    final deviceChannels = _session!.device.channels;
    _joined
      ..clear()
      ..addAll(deviceChannels);
    final active = (message['activeSos'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SosEvent.fromJson)
        .where((event) => event.isActive)
        .firstOrNull;
    _activeSos = active;
    _notify();
    unawaited(_postAuth());
  }

  Future<void> _postAuth() async {
    if (Platform.isAndroid) {
      try {
        await Permission.notification.request();
      } catch (error) {
        debugPrint('Permesso notifiche non richiesto: $error');
      }
    }
    await _registerPush();
    if (_session == null || _disposed) {
      return;
    }
    await _background.start();
    await _selectInitialChannel();
    if (_session == null || _disposed) {
      return;
    }
    if (_settings.shareLocation) {
      unawaited(_startLocation());
    }
    _notify();
  }

  void _handleChannelJoined(Map<String, dynamic> message) {
    final channelJson = message['channel'];
    if (channelJson is Map<String, dynamic>) {
      final channel = TacticalChannel.fromJson(channelJson);
      final index = _channels.indexWhere((candidate) => candidate.id == channel.id);
      if (index >= 0) {
        _channels[index] = channel;
      } else {
        _channels = [..._channels, channel];
      }
      _joined.add(channel.id);
    }
    _applyMembers(message['members']);
    final channelId = channelJson is Map<String, dynamic>
        ? channelJson['id']?.toString()
        : null;
    if (channelId != null) {
      _unread[channelId] = 0;
      final stored = (message['messages'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(StoredMessage.fromJson)
          .toList();
      _messageChain = _messageChain.then((_) => _replaceHistory(channelId, stored));
    }
    _notify();
  }

  void _applyMembers(dynamic raw) {
    for (final json in (raw as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>()) {
      final member = Member.fromJson(json);
      _members[member.deviceId] = member;
    }
  }

  void _handlePresence(Map<String, dynamic> message) {
    final json = message['member'];
    if (json is! Map<String, dynamic>) {
      return;
    }
    final member = Member.fromJson(json);
    _members[member.deviceId] = member;
    _notify();
  }

  void _handleLocation(Map<String, dynamic> message) {
    final deviceId = message['deviceId']?.toString();
    final lat = (message['lat'] as num?)?.toDouble();
    final lng = (message['lng'] as num?)?.toDouble();
    if (deviceId == null || lat == null || lng == null) {
      return;
    }
    final existing = _members[deviceId];
    if (existing == null) {
      return;
    }
    final point = LatLng(lat, lng);
    final at = DateTime.tryParse((message['at'] ?? '').toString()) ?? DateTime.now();
    _members[deviceId] = existing.copyWith(
      location: point,
      lastSeenAt: at,
      online: true,
      battery: (message['battery'] as num?)?.toInt(),
    );
    if (deviceId == myId) {
      _ownLocation = point;
      _ownLocationAt = at;
    }
    _notify();
  }

  void _handleStatusEvent(Map<String, dynamic> message) {
    final deviceId = message['deviceId']?.toString();
    if (deviceId == null) {
      return;
    }
    final existing = _members[deviceId];
    if (existing == null) {
      return;
    }
    _members[deviceId] = existing.copyWith(
      status: TacticalStatus.fromCode(message['status']?.toString()),
    );
    _notify();
  }

  void _handlePttStart(Map<String, dynamic> message) {
    final channelId = message['channelId']?.toString();
    final talker = message['talker'];
    final talkerMap = talker is Map<String, dynamic> ? talker : const <String, dynamic>{};
    final talkerDeviceId = talkerMap['deviceId']?.toString();
    final outcome = applyPttStart(
      local: _localPtt,
      myDeviceId: myId,
      activeChannelId: _activeChannelId,
      eventChannelId: channelId,
      talkerDeviceId: talkerDeviceId,
    );
    if (!outcome.relevant) {
      // Trasmissione su un altro canale: la stazione locale non cambia.
      return;
    }
    _talkerDeviceId = talkerDeviceId;
    _talkerCallsign = talkerMap['callsign']?.toString();
    _talkerChannelId = channelId;
    _talkerPriority = message['priority'] == true;
    _applyPttOutcome(outcome);
    if (_transmitting) {
      unawaited(_startCapture());
      unawaited(WakelockPlus.enable());
      unawaited(HapticFeedback.mediumImpact());
    }
    _notify();
  }

  Future<void> _startCapture() async {
    try {
      await _audio.startCapture(
        onFrame: _queueOutgoingPcm,
        onLevel: (value) {
          level.value = value.clamp(0.0, 1.0);
        },
      );
      if (!_transmitting) {
        await _audio.stopCapture();
      }
    } catch (error) {
      _setNotice('Microfono non avviato: $error');
      final channel = _pendingChannel ?? _activeChannelId;
      if (channel != null && isConnected) {
        _relay.send({'type': 'ptt_end', 'channelId': channel});
      }
      await _stopLocalTransmit();
    }
  }

  void _handlePttEnd(Map<String, dynamic> message) {
    final channelId = message['channelId']?.toString();
    final deviceId = message['deviceId']?.toString();
    final outcome = applyPttEnd(
      local: _localPtt,
      myDeviceId: myId,
      activeChannelId: _activeChannelId,
      eventChannelId: channelId,
      eventDeviceId: deviceId,
    );
    if (!outcome.relevant) {
      // Fine trasmissione su un altro canale: pressione e talker restano.
      return;
    }
    _talkerDeviceId = null;
    _talkerCallsign = null;
    _talkerChannelId = null;
    _talkerPriority = false;
    _applyPttOutcome(outcome);
    _notify();
  }

  /// Applica alla stazione locale l'esito di un evento PTT: invia l'eventuale
  /// `ptt_end` correttivo, ferma la cattura e allinea lo stato.
  void _applyPttOutcome(PttEventOutcome outcome) {
    final sendEndFor = outcome.sendEndFor;
    if (sendEndFor != null) {
      _relay.send({'type': 'ptt_end', 'channelId': sendEndFor});
    }
    if (outcome.stopCapture) {
      unawaited(_stopLocalTransmit(notify: false));
    }
    _pttPressed = outcome.local.pressed;
    _transmitting = outcome.local.transmitting;
    _pendingChannel = outcome.local.channelId;
    _pttPriorityRequested = outcome.local.priority;
    if (!_pttPressed && !_transmitting) {
      level.value = 0;
    }
  }

  void _handlePttDenied(Map<String, dynamic> message) {
    final talker = message['talker'];
    final talkerMap = talker is Map<String, dynamic> ? talker : const <String, dynamic>{};
    _talkerDeviceId = talkerMap['deviceId']?.toString();
    _talkerCallsign = talkerMap['callsign']?.toString();
    _talkerChannelId = message['channelId']?.toString();
    unawaited(_stopLocalTransmit(notify: false));
    _setNotice(
      'Canale occupato${_talkerCallsign != null ? ' da ${_talkerCallsign!}' : ''}. Attendi il fine trasmissione.',
    );
  }

  void _handleServerError(Map<String, dynamic> message) {
    final code = message['code']?.toString() ?? 'error';
    if (code == 'not_transmitting' || code == 'rate_limited') {
      return;
    }
    _setNotice(message['message']?.toString() ?? 'Errore del relay.');
  }

  void _enqueueAudio(Map<String, dynamic> message) {
    _audioChain = _audioChain.then((_) async {
      try {
        await _processAudio(message);
      } catch (error) {
        debugPrint('Audio remoto scartato: $error');
      }
    });
  }

  Future<void> _processAudio(Map<String, dynamic> message) async {
    final channelId = message['channelId']?.toString();
    if (channelId == null || channelId != _activeChannelId) {
      return;
    }
    final cipher = _ciphers[channelId];
    final envelopeJson = message['envelope'];
    if (cipher == null || envelopeJson is! Map<String, dynamic>) {
      return;
    }
    final pcm = await cipher.decryptBytes(EncryptedEnvelope.fromJson(envelopeJson));
    _audio.enqueuePlayback(pcm);
    level.value = max(level.value, AudioService.estimateLevel(pcm));
    if (_recordingEnabled) {
      unawaited(_recorder.append(pcm));
    }
  }

  void _enqueueMessage(Map<String, dynamic> message) {
    _messageChain = _messageChain.then((_) async {
      try {
        await _processMessage(message);
      } catch (error) {
        debugPrint('Messaggio scartato: $error');
      }
    });
  }

  Future<void> _processMessage(Map<String, dynamic> message) async {
    final json = message['message'];
    if (json is! Map<String, dynamic>) {
      return;
    }
    final stored = StoredMessage.fromJson(json);
    final chat = await _decryptStored(stored);
    final list = _messagesByChannel.putIfAbsent(stored.channelId, () => <ChatMessage>[]);
    if (list.any((candidate) => candidate.id == chat.id)) {
      return;
    }
    list.add(chat);
    list.sort((a, b) => a.sentAt.compareTo(b.sentAt));
    if (list.length > 200) {
      list.removeRange(0, list.length - 200);
    }
    if (stored.channelId != _activeChannelId) {
      _unread[stored.channelId] = (_unread[stored.channelId] ?? 0) + 1;
    }
    _notify();
  }

  Future<void> _replaceHistory(String channelId, List<StoredMessage> stored) async {
    final decrypted = <ChatMessage>[];
    for (final message in stored) {
      decrypted.add(await _decryptStored(message));
    }
    final existing = _messagesByChannel[channelId] ?? <ChatMessage>[];
    final byId = <String, ChatMessage>{
      for (final message in decrypted) message.id: message,
      for (final message in existing) message.id: message,
    };
    final merged = byId.values.toList()..sort((a, b) => a.sentAt.compareTo(b.sentAt));
    if (merged.length > 200) {
      merged.removeRange(0, merged.length - 200);
    }
    _messagesByChannel[channelId] = merged;
    _notify();
  }

  Future<ChatMessage> _decryptStored(StoredMessage stored) async {
    final cipher = _ciphers[stored.channelId];
    if (cipher == null) {
      return ChatMessage(
        id: stored.id,
        channelId: stored.channelId,
        fromDeviceId: stored.fromDeviceId,
        fromCallsign: stored.fromCallsign,
        sentAt: stored.sentAt,
        text: '',
        isMine: stored.fromDeviceId == myId,
        decryptFailed: true,
      );
    }
    try {
      final clear = await cipher.decryptText(stored.envelope);
      var text = clear;
      try {
        final decoded = jsonDecode(clear);
        if (decoded is Map<String, dynamic> && decoded['text'] is String) {
          text = decoded['text'] as String;
        }
      } catch (_) {
        /* legacy plaintext payload */
      }
      return ChatMessage(
        id: stored.id,
        channelId: stored.channelId,
        fromDeviceId: stored.fromDeviceId,
        fromCallsign: stored.fromCallsign,
        sentAt: stored.sentAt,
        text: text,
        isMine: stored.fromDeviceId == myId,
      );
    } catch (_) {
      return ChatMessage(
        id: stored.id,
        channelId: stored.channelId,
        fromDeviceId: stored.fromDeviceId,
        fromCallsign: stored.fromCallsign,
        sentAt: stored.sentAt,
        text: '',
        isMine: stored.fromDeviceId == myId,
        decryptFailed: true,
      );
    }
  }

  void _handleSos(Map<String, dynamic> message) {
    final json = message['event'];
    if (json is! Map<String, dynamic>) {
      return;
    }
    final event = SosEvent.fromJson(json);
    if (!event.isActive) {
      return;
    }
    _activeSos = event;
    _sirenMuted = false;
    unawaited(_audio.startSiren());
    unawaited(HapticFeedback.heavyImpact());
    _setNotice('SOS di ${event.callsign}. Posizione e acknowledge disponibili.');
  }

  void _handleSosAck(Map<String, dynamic> message) {
    final sosId = message['sosId']?.toString();
    final deviceId = message['deviceId']?.toString();
    final active = _activeSos;
    if (active == null || sosId == null || active.id != sosId) {
      return;
    }
    final acknowledged = [...active.acknowledgedBy];
    if (deviceId != null && !acknowledged.contains(deviceId)) {
      acknowledged.add(deviceId);
    }
    _activeSos = active.copyWith(acknowledgedBy: acknowledged);
    _notify();
  }

  void _handleSosResolved(Map<String, dynamic> message) {
    final sosId = message['sosId']?.toString();
    if (_activeSos != null && _activeSos!.id == sosId) {
      _activeSos = null;
      unawaited(_audio.stopSiren());
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Channels & keys
  // ---------------------------------------------------------------------------

  Future<void> _selectInitialChannel() async {
    final preferred = _settings.lastChannelId;
    TacticalChannel? target = _channels.firstWhereOrNull((channel) => channel.id == preferred);
    target ??= _channels.firstWhereOrNull((channel) => _joined.contains(channel.id));
    target ??= _channels.isNotEmpty ? _channels.first : null;
    if (target == null) {
      return;
    }
    _activeChannelId = target.id;
    _joined.add(target.id);
    _unread[target.id] = 0;
    _settings = _settings.copyWith(lastChannelId: target.id);
    await _storage.saveSettings(_settings);
    if (isConnected) {
      _relay.send({'type': 'join_channel', 'channelId': target.id});
    }
    if (_recordingEnabled) {
      await _recorder.stop();
      await _recorder.start(target.name);
    }
    _notify();
  }

  Future<void> selectChannel(String channelId) async {
    final channel = _channels.firstWhereOrNull((candidate) => candidate.id == channelId);
    if (channel == null) {
      return;
    }
    if (_pttPressed || _transmitting) {
      await endPtt();
    }
    _activeChannelId = channelId;
    _unread[channelId] = 0;
    _settings = _settings.copyWith(lastChannelId: channelId);
    unawaited(_storage.saveSettings(_settings));
    if (isConnected) {
      _relay.send({'type': 'join_channel', 'channelId': channelId});
    }
    if (_recordingEnabled) {
      await _recorder.stop();
      await _recorder.start(channel.name);
    }
    _notify();
  }

  Future<TacticalChannel?> createChannel({
    required String name,
    required String frequency,
  }) async {
    final api = _api;
    if (api == null) {
      _setNotice('Relay non configurato.');
      return null;
    }
    try {
      final channel = await api.createChannel(name: name, frequency: frequency);
      if (!_channels.any((candidate) => candidate.id == channel.id)) {
        _channels = [..._channels, channel];
      }
      await generateChannelKey(channel.id);
      _joined.add(channel.id);
      if (isConnected) {
        _relay.send({'type': 'join_channel', 'channelId': channel.id});
      }
      await selectChannel(channel.id);
      return channel;
    } catch (error) {
      _setNotice(humanizeApiError(error));
      return null;
    }
  }

  Future<String> generateChannelKey(String channelId) async {
    final key = ChannelCipher.generateKey();
    _ciphers[channelId] = ChannelCipher(key);
    await _storage.saveChannelKey(channelId, key);
    _notify();
    return key;
  }

  Future<void> importChannelInvite(ChannelInvite invite) async {
    _ciphers[invite.channelId] = ChannelCipher(invite.key);
    await _storage.saveChannelKey(invite.channelId, invite.key);
    if (!_channels.any((channel) => channel.id == invite.channelId)) {
      _channels = [
        ..._channels,
        TacticalChannel(
          id: invite.channelId,
          name: invite.name,
          frequency: invite.frequency,
        ),
      ];
    }
    _joined.add(invite.channelId);
    if (isConnected) {
      _relay.send({'type': 'join_channel', 'channelId': invite.channelId});
    }
    await selectChannel(invite.channelId);
    _setNotice('Chiave importata per ${invite.name}.');
  }

  String? buildChannelInvitePayload({String? channelId}) {
    final id = channelId ?? _activeChannelId;
    if (id == null) {
      return null;
    }
    final channel = _channels.firstWhereOrNull((candidate) => candidate.id == id);
    final key = _ciphers[id]?.keyBase64;
    if (channel == null || key == null) {
      return null;
    }
    return jsonEncode({
      'v': 1,
      'kind': 'tactical-radio-channel',
      'baseUrl': _session?.server.baseUrl,
      'channelId': channel.id,
      'name': channel.name,
      'frequency': channel.frequency,
      'key': key,
    });
  }

  // ---------------------------------------------------------------------------
  // PTT & audio
  // ---------------------------------------------------------------------------

  Future<void> beginPtt({bool priority = false}) async {
    final channelId = _activeChannelId;
    if (_pttPressed || _transmitting) {
      return;
    }
    if (!isConnected || channelId == null) {
      _setNotice('Relay non connesso.');
      return;
    }
    if (!hasChannelKey(channelId)) {
      _setNotice('Imposta la chiave del canale prima di trasmettere.');
      return;
    }
    if (_busyTalker && !(priority && isCommander)) {
      _setNotice(
        'Canale occupato${_talkerCallsign != null ? ' da ${_talkerCallsign!}' : ''}.',
      );
      return;
    }
    if (!_audioReady) {
      _setNotice('Audio non disponibile su questo dispositivo.');
      return;
    }
    // Mark the intent before the permission prompt so a release during the
    // prompt still cancels the transmission instead of leaving it stuck open.
    _pttPressed = true;
    _pendingChannel = channelId;
    _pttPriorityRequested = priority;
    _notify();
    final allowed = await _audio.ensureMicPermission();
    if (!_pttPressed) {
      return;
    }
    if (!allowed) {
      _pttPressed = false;
      _pendingChannel = null;
      _pttPriorityRequested = false;
      _notify();
      _setNotice('Autorizza il microfono per trasmettere.');
      return;
    }
    if (!isConnected) {
      _pttPressed = false;
      _pendingChannel = null;
      _pttPriorityRequested = false;
      _notify();
      _setNotice('Connessione persa.');
      return;
    }
    _relay.send({
      'type': 'ptt_start',
      'channelId': channelId,
      'priority': priority,
    });
  }

  Future<void> endPtt() async {
    if (!_pttPressed && !_transmitting) {
      return;
    }
    final channel = _pendingChannel ?? _activeChannelId;
    _pttPressed = false;
    if (channel != null && isConnected) {
      _relay.send({'type': 'ptt_end', 'channelId': channel});
    }
    await _stopLocalTransmit();
  }

  Future<void> _stopLocalTransmit({bool notify = true}) async {
    _pttPressed = false;
    _transmitting = false;
    _pendingChannel = null;
    _pttPriorityRequested = false;
    level.value = 0;
    try {
      await _audio.stopCapture();
    } catch (_) {
      /* ignore */
    }
    unawaited(WakelockPlus.disable());
    if (notify) {
      _notify();
    }
  }

  void _queueOutgoingPcm(Uint8List pcm) {
    _txChain = _txChain.then((_) async {
      try {
        await _sendPcm(pcm);
      } catch (error) {
        debugPrint('Invio audio fallito: $error');
      }
    });
  }

  Future<void> _sendPcm(Uint8List pcm) async {
    final channelId = _activeChannelId;
    final cipher = channelId == null ? null : _ciphers[channelId];
    if (!_transmitting || channelId == null || cipher == null) {
      return;
    }
    final envelope = await cipher.encryptBytes(pcm);
    if (!_transmitting || !isConnected) {
      return;
    }
    _relay.send({
      'type': 'audio',
      'channelId': channelId,
      'seq': _audioSeq++,
      'envelope': envelope.toJson(),
    });
    if (_recordingEnabled) {
      unawaited(_recorder.append(pcm));
    }
  }

  // ---------------------------------------------------------------------------
  // Messages & status
  // ---------------------------------------------------------------------------

  Future<bool> sendChatMessage(String text) async {
    final channelId = _activeChannelId;
    final cipher = channelId == null ? null : _ciphers[channelId];
    if (!isConnected || channelId == null) {
      _setNotice('Relay non connesso.');
      return false;
    }
    if (cipher == null) {
      _setNotice('Serve la chiave del canale per inviare messaggi.');
      return false;
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final envelope = await cipher.encryptText(
      jsonEncode({
        'text': trimmed,
        'at': DateTime.now().toIso8601String(),
      }),
    );
    final sent = _relay.send({
      'type': 'message',
      'channelId': channelId,
      'envelope': envelope.toJson(),
    });
    if (!sent) {
      _setNotice('Invio non riuscito.');
    }
    return sent;
  }

  void setStatus(TacticalStatus status) {
    final id = myId;
    if (id != null) {
      final current = _members[id];
      if (current != null) {
        _members[id] = current.copyWith(status: status);
      }
    }
    if (isConnected) {
      _relay.send({'type': 'status', 'status': status.code});
    }
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Location
  // ---------------------------------------------------------------------------

  Future<void> _startLocation() async {
    if (!_settings.shareLocation) {
      return;
    }
    final allowed = await _location.ensurePermission();
    if (!allowed) {
      _setNotice('Posizione non condivisa: autorizzazione mancante.');
      return;
    }
    await _location.start(_onPosition);
  }

  void _onPosition(Position position) {
    final point = LatLng(position.latitude, position.longitude);
    _ownLocation = point;
    _ownLocationAt = DateTime.now();
    if (isConnected) {
      _relay.send({
        'type': 'location',
        'lat': position.latitude,
        'lng': position.longitude,
        if (position.accuracy > 0) 'accuracy': position.accuracy,
        if (position.speed >= 0) 'speed': position.speed,
        if (position.heading >= 0) 'heading': position.heading,
      });
    }
    final id = myId;
    if (id != null) {
      final current = _members[id];
      if (current != null) {
        _members[id] = current.copyWith(
          location: point,
          lastSeenAt: DateTime.now(),
          online: true,
        );
      }
    }
    _notify();
  }

  Future<void> setLocationSharing(bool enabled) async {
    _settings = _settings.copyWith(shareLocation: enabled);
    await _storage.saveSettings(_settings);
    if (enabled) {
      await _startLocation();
    } else {
      await _location.stop();
    }
    _notify();
  }

  Future<void> sendLocationNow() async {
    final position = await _location.current();
    if (position == null) {
      _setNotice('Posizione non disponibile.');
      return;
    }
    _onPosition(position);
    _setNotice('Posizione aggiornata.');
  }

  // ---------------------------------------------------------------------------
  // SOS
  // ---------------------------------------------------------------------------

  Future<SosEvent?> triggerSos({String? message}) async {
    final session = _session;
    final api = _api;
    if (session == null || api == null) {
      return null;
    }
    final trimmedMessage = message?.trim();
    final position = await _location.current();
    final lat = position?.latitude;
    final lng = position?.longitude;
    final accuracy = position?.accuracy;
    SosEvent? event;
    if (isConnected) {
      event = SosEvent(
        id: const Uuid().v4(),
        deviceId: myId ?? '',
        callsign: callsign,
        createdAt: DateTime.now(),
        status: 'active',
        acknowledgedBy: const [],
        lat: lat,
        lng: lng,
        message: (trimmedMessage == null || trimmedMessage.isEmpty) ? null : trimmedMessage,
      );
      _relay.send({
        'type': 'sos',
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        if (accuracy != null) 'accuracy': accuracy,
        if (trimmedMessage != null && trimmedMessage.isNotEmpty) 'message': trimmedMessage,
      });
    } else {
      try {
        event = await api.sendSos(
          lat: lat,
          lng: lng,
          accuracy: accuracy,
          message: trimmedMessage,
        );
      } catch (error) {
        _setNotice('SOS non inviato: ${humanizeApiError(error)}');
        return null;
      }
    }
    _activeSos = event;
    _sirenMuted = false;
    unawaited(_audio.startSiren());
    unawaited(HapticFeedback.heavyImpact());
    _notify();
    return event;
  }

  void acknowledgeSos() {
    final event = _activeSos;
    final id = myId;
    if (event == null || id == null) {
      return;
    }
    if (isConnected) {
      _relay.send({'type': 'sos_ack', 'sosId': event.id});
    }
    final acknowledged = [...event.acknowledgedBy];
    if (!acknowledged.contains(id)) {
      acknowledged.add(id);
    }
    _activeSos = event.copyWith(acknowledgedBy: acknowledged);
    _notify();
  }

  void resolveSos() {
    final event = _activeSos;
    if (event == null || !isConnected) {
      return;
    }
    if (event.deviceId == myId || isCommander) {
      _relay.send({'type': 'sos_resolve', 'sosId': event.id});
    } else {
      _setNotice('Solo il creatore o un comandante può chiudere il SOS.');
    }
  }

  void silenceSiren() {
    _sirenMuted = true;
    unawaited(_audio.stopSiren());
    _notify();
  }

  Future<bool> openSosSms({String? message}) async {
    final phone = _settings.sosContactPhone.trim();
    if (phone.isEmpty) {
      _setNotice('Configura il contatto SOS nelle impostazioni.');
      return false;
    }
    final point = _ownLocation ?? _activeSos?.point;
    final body = <String>[
      'SOS',
      callsign,
      if (message != null && message.trim().isNotEmpty) message.trim(),
      if (point != null)
        'https://maps.google.com/?q=${point.latitude.toStringAsFixed(6)},${point.longitude.toStringAsFixed(6)}',
      formatDateTime(DateTime.now()),
    ].join(' · ');
    final uri = Uri(
      scheme: 'sms',
      path: phone,
      queryParameters: {'body': body},
    );
    try {
      return await launchUrl(uri);
    } catch (error) {
      _setNotice('Impossibile aprire gli SMS: $error');
      return false;
    }
  }

  Future<void> updateSosContact({required String name, required String phone}) async {
    _settings = _settings.copyWith(
      sosContactName: name.trim(),
      sosContactPhone: phone.trim(),
    );
    await _storage.saveSettings(_settings);
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Recording
  // ---------------------------------------------------------------------------

  Future<void> setRecordingEnabled(bool enabled) async {
    _recordingEnabled = enabled;
    _settings = _settings.copyWith(recordingEnabled: enabled);
    await _storage.saveSettings(_settings);
    if (enabled) {
      final channel = activeChannel;
      if (channel != null) {
        await _recorder.start(channel.name);
      }
    } else {
      await _recorder.stop();
    }
    await loadRecordings();
    _notify();
  }

  Future<void> loadRecordings() async {
    _recordings = await _recorder.list();
    _notify();
  }

  Future<void> deleteRecording(RecordingEntry entry) async {
    await _recorder.delete(entry);
    await loadRecordings();
  }

  // ---------------------------------------------------------------------------
  // Push
  // ---------------------------------------------------------------------------

  Future<void> _registerPush() async {
    final api = _api;
    if (!_firebaseReady || _pushRegistered || api == null) {
      return;
    }
    _pushSubscription ??= _push.listenForeground(_onPushMessage);
    final token = await _push.register(api);
    _pushRegistered = token != null;
    if (_pushRegistered) {
      _notify();
    }
  }

  void _onPushMessage(RemoteMessage message) {
    if (_authenticated) {
      return;
    }
    final type = message.data['type'];
    if (type == 'sos') {
      _setNotice('Allarme SOS ricevuto. Apri l\'app per vedere la posizione.');
    } else {
      _setNotice('Nuovo traffico cifrato ricevuto.');
    }
  }

  // ---------------------------------------------------------------------------
  // Lifecycle & utilities
  // ---------------------------------------------------------------------------

  Future<void> onAppPaused() async {
    if (_pttPressed || _transmitting) {
      await endPtt();
    }
  }

  Future<void> onAppResumed() async {
    if (_session == null) {
      return;
    }
    if (!isConnected) {
      await _startConnection();
    }
  }

  void clearNotice() {
    _notice = null;
    _notify();
  }

  void _setNotice(String value) {
    _notice = value;
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _levelTimer.cancel();
    unawaited(_relayEventsSub.cancel());
    unawaited(_relayStatesSub.cancel());
    final pushSubscription = _pushSubscription;
    if (pushSubscription != null) {
      unawaited(pushSubscription.cancel());
    }
    unawaited(_relay.dispose());
    unawaited(_audio.dispose());
    unawaited(_location.stop());
    unawaited(_recorder.stop());
    unawaited(_background.stop());
    level.dispose();
    super.dispose();
  }
}
