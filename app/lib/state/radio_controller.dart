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

import '../core/channel_colors.dart';
import '../core/format.dart';
import '../models/app_settings.dart';
import '../models/incident.dart';
import '../models/member.dart';
import '../models/message.dart';
import '../models/radio_notice.dart';
import '../models/scanned_payload.dart';
import '../models/session.dart';
import '../models/sos_event.dart';
import '../models/tactical_channel.dart';
import '../services/api_client.dart';
import '../services/audio_service.dart';
import '../services/background_service.dart';
import '../services/crypto_service.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/push_service.dart';
import '../services/recording_service.dart';
import '../services/radio_sfx.dart';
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
      if (_transmitting || isBusy) {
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
  final NotificationService _localNotifications = NotificationService();
  final PushService _push;
  final bool _firebaseReady;

  late final StreamSubscription<Map<String, dynamic>> _relayEventsSub;
  late final StreamSubscription<RelayConnectionState> _relayStatesSub;
  late final Timer _levelTimer;
  StreamSubscription<RemoteMessage>? _pushSubscription;
  StreamSubscription<String?>? _pushTapSub;
  StreamSubscription<String?>? _localTapSub;
  Timer? _scanTimer;
  bool _scanning = false;
  bool _foreground = true;
  int? _pendingTab;

  final ValueNotifier<double> level = ValueNotifier<double>(0);

  Session? _session;
  ApiClient? _api;
  AppSettings _settings = AppSettings.defaults();
  bool _booting = true;
  bool _bootstrapped = false;
  bool _previewMode = false;
  bool _pairing = false;
  String? _pairError;
  String? _notice;
  bool _disposed = false;

  List<TacticalChannel> _channels = <TacticalChannel>[];
  final Map<String, Member> _members = <String, Member>{};
  final Map<String, List<ChatMessage>> _messagesByChannel =
      <String, List<ChatMessage>>{};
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

  /// Talker remoti per canale (PTT full-duplex: possono essere più di uno).
  final Map<String, Map<String, _TalkerInfo>> _talkers =
      <String, Map<String, _TalkerInfo>>{};
  int _audioSeq = 0;
  Future<void> _txChain = Future<void>.value();
  Future<void> _audioChain = Future<void>.value();
  Future<void> _messageChain = Future<void>.value();
  Future<void> _directMessageChain = Future<void>.value();
  Future<void> _directAudioChain = Future<void>.value();

  /// Conversazioni 1:1 indicizzate per dispositivo peer.
  final Map<String, List<DirectChatMessage>> _directMessages =
      <String, List<DirectChatMessage>>{};
  final Map<String, int> _directUnread = <String, int>{};
  String? _activeDirectId;
  bool _directPressed = false;
  bool _directTransmitting = false;
  String? _directPendingPeer;
  String? _directTalkerPeer;
  String? _directTalkerCallsign;

  List<Incident> _incidents = <Incident>[];

  LatLng? _ownLocation;
  DateTime? _ownLocationAt;
  SosEvent? _activeSos;
  bool _sirenMuted = false;
  bool _recordingEnabled = false;
  List<RecordingEntry> _recordings = <RecordingEntry>[];
  List<RadioNotice> _notices = <RadioNotice>[];
  String? _openChannelId;
  String? _lastChatChannelId;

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
  bool get isConnected => _previewMode || (_authenticated && _relay.isConnected);
  bool get previewMode => _previewMode;
  bool get audioReady => _audioReady;
  bool get firebaseReady => _firebaseReady;
  bool get pushRegistered => _pushRegistered;
  bool get isCommander => _session?.device.isCommander ?? false;
  bool get isDispatcher => _session?.device.isDispatcher ?? false;
  bool get canDispatch => isCommander || isDispatcher;
  String get myRole => _session?.device.role ?? 'operator';
  String get myRoleLabel => isCommander
      ? 'COMANDANTE'
      : (isDispatcher ? 'DISPATCHER' : 'OPERATORE');
  String get callsign => _session?.device.callsign ?? '—';
  String? get myId => _session?.device.id;

  List<TacticalChannel> get channels =>
      List<TacticalChannel>.unmodifiable(_channels);

  /// Solo gli operatori online: la mappa, il roster e la squadra mostrano chi
  /// è effettivamente connesso al relay in questo momento.
  List<Member> get members =>
      _members.values.where((member) => member.online).toList(growable: false);

  /// Tutti gli operatori noti, anche offline (per nomi e storico SOS).
  List<Member> get allMembers => _members.values.toList(growable: false);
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
  List<ChatMessage> get activeMessages => List<ChatMessage>.unmodifiable(
    _messagesByChannel[_activeChannelId] ?? const [],
  );

  String? get activeDirectId => _activeDirectId;
  Member? get activeDirectPeer {
    final id = _activeDirectId;
    return id == null
        ? null
        : _members.values.firstWhereOrNull((member) => member.deviceId == id);
  }

  List<DirectChatMessage> directMessagesFor(String peerId) =>
      List<DirectChatMessage>.unmodifiable(
        _directMessages[peerId] ?? const <DirectChatMessage>[],
      );

  int directUnreadFor(String peerId) => _directUnread[peerId] ?? 0;
  int get directUnreadTotal =>
      _directUnread.values.fold(0, (total, value) => total + value);

  List<Incident> get incidents => List<Incident>.unmodifiable(_incidents);
  List<Incident> get activeIncidents =>
      _incidents.where((incident) => incident.isOpen).toList(growable: false);
  Incident? findIncident(String id) {
    for (final incident in _incidents) {
      if (incident.id == id) {
        return incident;
      }
    }
    return null;
  }

  List<Incident> incidentsForDevice(String deviceId) => _incidents
      .where((incident) => incident.assignedDeviceIds.contains(deviceId))
      .toList(growable: false);

  List<Incident> openIncidentsForDevice(String deviceId) =>
      incidentsForDevice(deviceId)
          .where((incident) => incident.isOpen)
          .toList(growable: false);

  bool get directPttPressed => _directPressed;
  bool get directTransmitting => _directTransmitting;
  String? get directPendingPeer => _directPendingPeer;
  bool get directIncoming => _directTalkerPeer != null;
  String? get directTalkerPeerId => _directTalkerPeer;
  String? get directTalkerCallsign => _directTalkerCallsign;
  List<Member> get activeMembers {
    final id = _activeChannelId;
    if (id == null) {
      return const [];
    }
    final list = _members.values
        .where((member) => member.online && member.channels.contains(id))
        .toList();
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

  /// In ricezione: uno o più operatori stanno parlando sul canale attivo.
  /// Il PTT locale resta comunque utilizzabile (full-duplex).
  bool get isBusy => _talkersOn(_activeChannelId).isNotEmpty;
  String? get talkerCallsign => _talkerLabel(_activeChannelId);
  bool get talkerPriority =>
      _talkersOn(_activeChannelId).values.any((talker) => talker.priority);
  bool get pttPriorityRequested => _pttPriorityRequested;

  Map<String, _TalkerInfo> _talkersOn(String? channelId) {
    if (channelId == null) {
      return const <String, _TalkerInfo>{};
    }
    return _talkers[channelId] ?? const <String, _TalkerInfo>{};
  }

  String? _talkerLabel(String? channelId) {
    final talkers = _talkersOn(channelId);
    if (talkers.isEmpty) {
      return null;
    }
    return talkers.values.map((talker) => talker.callsign).join(', ');
  }

  /// Nominativi di chi sta trasmettendo su un canale (esclusi noi stessi).
  List<String> talkersOn(String channelId) =>
      _talkersOn(channelId).values.map((talker) => talker.callsign).toList();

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
  bool get radioSfxEnabled => _settings.radioSfx;
  String get mapStyle => _settings.mapStyle;

  // Controlli del frontale radio -------------------------------------------------
  bool get outputMuted => _settings.outputMuted;
  double get volume => _settings.volume;
  double get squelch => _settings.squelch;
  bool get rogerBeep => _settings.rogerBeep;
  bool get sideTone => _settings.sideTone;
  bool get pttHold => _settings.pttHold;
  bool get offlineMaps => _settings.offlineMaps;
  bool get notificationsEnabled => _settings.notificationsEnabled;
  bool get channelLocked => _settings.lockChannel;
  bool get scanning => _scanning;
  bool get isForeground => _foreground;

  List<RadioNotice> get notices => List<RadioNotice>.unmodifiable(_notices);
  int get unreadNotices => _notices.where((notice) => !notice.read).length;
  int? takePendingTab() {
    final pending = _pendingTab;
    _pendingTab = null;
    return pending;
  }

  /// Canale tenuto aperto: resta in ascolto anche mentre si opera su un altro
  /// canale o si è su un'altra schermata dell'app.
  String? get openChannelId => _openChannelId;
  TacticalChannel? get openChannel =>
      _channels.firstWhereOrNull((channel) => channel.id == _openChannelId);
  bool get channelOpen => _openChannelId != null;
  bool isChannelOpen(String channelId) => _openChannelId == channelId;

  /// Il canale aperto è anche quello attivo: il PTT lavora a scatto, così si
  /// parla senza tenere premuto il pulsante.
  bool get pttToggleMode =>
      _openChannelId != null && _openChannelId == _activeChannelId;

  /// Nominativo in ricezione sul canale aperto quando non è quello attivo.
  String? get monitorTalkerCallsign =>
      _openChannelId == _activeChannelId ? null : _talkerLabel(_openChannelId);

  /// Canale usato dal pulsante posizione: l'ultima chat in cui si è scritto.
  String? get lastChatChannelId => _lastChatChannelId;

  int channelIndex(String channelId) =>
      _channels.indexWhere((channel) => channel.id == channelId);

  Color channelColor(String? channelId) {
    if (channelId == null) {
      return ChannelPalette.fallbackFor('---');
    }
    final index = channelIndex(channelId);
    return index < 0
        ? ChannelPalette.fallbackFor(channelId)
        : ChannelPalette.at(index);
  }

  /// Colore del team dell'operatore: il canale attivo/aperto se condiviso,
  /// altrimenti il primo canale in comune.
  Color colorForMember(Member member) {
    final candidates = <String?>[_activeChannelId, _openChannelId];
    for (final candidate in candidates) {
      if (candidate != null && member.channels.contains(candidate)) {
        return channelColor(candidate);
      }
    }
    if (member.channels.isNotEmpty) {
      return channelColor(member.channels.first);
    }
    return ChannelPalette.fallbackFor(member.deviceId);
  }

  LatLng? get ownLocation => _ownLocation;
  DateTime? get ownLocationAt => _ownLocationAt;
  List<RecordingEntry> get recordings =>
      List<RecordingEntry>.unmodifiable(_recordings);

  bool hasChannelKey(String channelId) => _ciphers.containsKey(channelId);
  String? channelKey(String channelId) => _ciphers[channelId]?.keyBase64;

  /// Stato fittizio per i test di layout (screenshot). Non apre rete, audio o
  /// storage: serve solo a disegnare le schermate con dati realistici.
  @visibleForTesting
  void seedPreview({
    required String myId,
    required String callsign,
    required List<TacticalChannel> channels,
    required List<Member> members,
    String? activeChannelId,
    Map<String, List<ChatMessage>> channelMessages = const {},
    Map<String, List<DirectChatMessage>> directMessages = const {},
    String? activeDirectId,
    String? directTalkerPeerId,
    String? directTalkerCallsign,
    List<Incident> incidents = const [],
    LatLng? ownLocation,
    String role = 'commander',
  }) {
    _session = Session(
      token: 'preview-token',
      device: DeviceProfile(
        id: myId,
        callsign: callsign,
        role: role,
        channels: channels.map((channel) => channel.id).toList(),
      ),
      server: const ServerEndpoint(
        name: 'FIELD DEMO',
        version: '1.7.0',
        baseUrl: 'https://relay.demo',
      ),
    );
    _channels = channels;
    _members
      ..clear()
      ..addEntries(members.map((member) => MapEntry(member.deviceId, member)));
    _joined
      ..clear()
      ..addAll(channels.map((channel) => channel.id));
    _activeChannelId = activeChannelId ?? channels.firstOrNull?.id;
    _lastChatChannelId = _activeChannelId;
    _openChannelId = _activeChannelId;
    _messagesByChannel
      ..clear()
      ..addAll(
        channelMessages.map(
          (key, value) => MapEntry(key, <ChatMessage>[...value]),
        ),
      );
    _directMessages
      ..clear()
      ..addAll(
        directMessages.map(
          (key, value) => MapEntry(key, <DirectChatMessage>[...value]),
        ),
      );
    _activeDirectId = activeDirectId;
    _directTalkerPeer = directTalkerPeerId;
    _directTalkerCallsign = directTalkerCallsign;
    _incidents = <Incident>[...incidents]..sort(_compareIncidents);
    _ownLocation = ownLocation;
    _ownLocationAt = ownLocation == null ? null : DateTime.now();
    _connection = RelayConnectionState.connected;
    _authenticated = true;
    _previewMode = true;
    _booting = false;
    _bootstrapped = true;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Boot & pairing
  // ---------------------------------------------------------------------------

  Future<void> bootstrap() async {
    _booting = true;
    _notify();
    try {
      _settings = await _storage.loadSettings();
      _recordingEnabled = _settings.recordingEnabled;
      _notices = await _storage.loadNotices();
      await _localNotifications.init();
      _localTapSub ??= _localNotifications.taps.listen(_handleNotificationTap);
      _pushTapSub ??= _push.taps.listen(_handleNotificationTap);
      final launchPayload = _localNotifications.takeLaunchPayload();
      if (launchPayload != null) {
        _handleNotificationTap(launchPayload);
      }
      _openChannelId = _settings.openChannelId;
      _lastChatChannelId = _settings.lastChatChannelId;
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
    _previewMode = false;
    _connection = RelayConnectionState.disconnected;
    _channels = <TacticalChannel>[];
    _members.clear();
    _messagesByChannel.clear();
    _directMessages.clear();
    _directUnread.clear();
    _activeDirectId = null;
    _directPressed = false;
    _directTransmitting = false;
    _directPendingPeer = null;
    _directTalkerPeer = null;
    _directTalkerCallsign = null;
    _incidents = <Incident>[];
    _ciphers.clear();
    _unread.clear();
    _joined.clear();
    _activeChannelId = null;
    _activeSos = null;
    _sirenMuted = false;
    _recordings = <RecordingEntry>[];
    _ownLocation = null;
    _ownLocationAt = null;
    _talkers.clear();
    _openChannelId = null;
    _lastChatChannelId = null;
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
    if (_audioReady) {
      _audio.configureOutput(
        muted: _settings.outputMuted,
        volume: _settings.volume,
        squelch: _settings.squelch,
      );
    }
    // Le sessioni create prima della 1.3.0 possono avere un indirizzo http:
    // vengono riallineate a HTTPS (il relay ora parla solo su TLS).
    var baseUrl = session.server.baseUrl;
    try {
      final secure = normalizeBaseUrl(baseUrl);
      if (secure != baseUrl) {
        baseUrl = secure;
        _session = session.copyWith(
          server: ServerEndpoint(
            name: session.server.name,
            version: session.server.version,
            baseUrl: secure,
          ),
        );
        await _storage.saveSession(_session!);
        _api = ApiClient(baseUrl: baseUrl, token: session.token);
      }
    } on FormatException {
      /* sessione legacy non valida: la connessione fallirà con un avviso */
    }
    await _relay.connect(baseUrl: baseUrl, token: session.token);
  }

  // ---------------------------------------------------------------------------
  // WebSocket events
  // ---------------------------------------------------------------------------

  void _handleRelayState(RelayConnectionState state) {
    final wasAuthenticated = _authenticated;
    _connection = state;
    if (state == RelayConnectionState.disconnected ||
        state == RelayConnectionState.reconnecting) {
      _authenticated = false;
      _talkers.clear();
      _audio.clearPlayback();
      if (_transmitting || _pttPressed) {
        unawaited(_stopLocalTransmit(notify: false));
      }
      if (_directPressed || _directTransmitting) {
        unawaited(_stopDirectLocalTransmit(notify: false));
      }
      _directTalkerPeer = null;
      _directTalkerCallsign = null;
      if (wasAuthenticated && state == RelayConnectionState.disconnected) {
        _addNotice(
          kind: RadioNoticeKind.system,
          title: 'Relay non raggiungibile',
          body: 'La radio riproverà la connessione in automatico.',
        );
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
      case 'direct_message':
        _enqueueDirectMessage(message);
        break;
      case 'direct_history':
        _applyDirectHistory(message);
        break;
      case 'direct_ptt_start':
        _handleDirectPttStart(message);
        break;
      case 'direct_ptt_end':
        _handleDirectPttEnd(message);
        break;
      case 'direct_audio':
        _enqueueDirectAudio(message);
        break;
      case 'incident_created':
      case 'incident_updated':
        _applyIncident(message);
        break;
      case 'dispatch_broadcast':
        _handleDispatchBroadcast(message);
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
    _incidents = (message['incidents'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Incident.fromJson)
        .toList();
    _incidents.sort(_compareIncidents);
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
    _sfx(RadioSfx.powerOn);
    if (_settings.notificationsEnabled) {
      unawaited(_localNotifications.requestPermission());
    }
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
    final openId = _openChannelId;
    if (openId != null &&
        _channels.any((channel) => channel.id == openId) &&
        isConnected) {
      _relay.send({'type': 'join_channel', 'channelId': openId});
      _joined.add(openId);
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
      final index = _channels.indexWhere(
        (candidate) => candidate.id == channel.id,
      );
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
      _messageChain = _messageChain.then(
        (_) => _replaceHistory(channelId, stored),
      );
    }
    _notify();
  }

  void _applyMembers(dynamic raw) {
    for (final json
        in (raw as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()) {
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
    final at =
        DateTime.tryParse((message['at'] ?? '').toString()) ?? DateTime.now();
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
    final talkerMap = talker is Map<String, dynamic>
        ? talker
        : const <String, dynamic>{};
    final talkerDeviceId = talkerMap['deviceId']?.toString();
    if (channelId == null || talkerDeviceId == null) {
      return;
    }

    if (talkerDeviceId == myId) {
      // Conferma del relay alla nostra pressione: solo questa tocca il PTT
      // locale, gli altri talker sono flussi audio indipendenti.
      final outcome = applyPttStart(
        local: _localPtt,
        myDeviceId: myId,
        activeChannelId: _activeChannelId,
        eventChannelId: channelId,
        talkerDeviceId: talkerDeviceId,
      );
      if (!outcome.relevant) {
        return;
      }
      _applyPttOutcome(outcome);
      if (_transmitting) {
        unawaited(_startCapture());
        unawaited(WakelockPlus.enable());
        unawaited(HapticFeedback.mediumImpact());
      }
      _notify();
      return;
    }

    final channelTalkers = _talkers.putIfAbsent(
      channelId,
      () => <String, _TalkerInfo>{},
    );
    final isNew = !channelTalkers.containsKey(talkerDeviceId);
    channelTalkers[talkerDeviceId] = _TalkerInfo(
      callsign: talkerMap['callsign']?.toString() ?? 'SCONOSCIUTO',
      priority: message['priority'] == true,
    );
    if (isNew &&
        (channelId == _activeChannelId || channelId == _openChannelId)) {
      _sfx(RadioSfx.rxStart);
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
      if (!_transmitting && !_directTransmitting) {
        await _audio.stopCapture();
      }
    } catch (error) {
      _setNotice('Microfono non avviato: $error');
      final peer = _directPendingPeer;
      if (peer != null && isConnected) {
        _relay.send({'type': 'direct_ptt_end', 'toDeviceId': peer});
      }
      await _stopDirectLocalTransmit(notify: false);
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
    if (channelId != null && deviceId != null) {
      final channelTalkers = _talkers[channelId];
      channelTalkers?.remove(deviceId);
      if (channelTalkers != null && channelTalkers.isEmpty) {
        _talkers.remove(channelId);
      }
    }
    if (deviceId != null && deviceId != myId) {
      _notify();
      return;
    }
    final outcome = applyPttEnd(
      local: _localPtt,
      myDeviceId: myId,
      activeChannelId: _activeChannelId,
      eventChannelId: channelId,
      eventDeviceId: deviceId,
    );
    if (!outcome.relevant) {
      // Fine di un altro operatore: la nostra pressione resta attiva.
      return;
    }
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
    // Compatibilità con relay precedenti che negavano il PTT a canale
    // occupato. I relay nuovi accettano più talker contemporanei.
    final talker = message['talker'];
    final talkerMap = talker is Map<String, dynamic>
        ? talker
        : const <String, dynamic>{};
    final channelId = message['channelId']?.toString();
    final talkerDeviceId = talkerMap['deviceId']?.toString();
    final callsign = talkerMap['callsign']?.toString();
    if (channelId != null && talkerDeviceId != null && callsign != null) {
      _talkers.putIfAbsent(
        channelId,
        () => <String, _TalkerInfo>{},
      )[talkerDeviceId] = _TalkerInfo(
        callsign: callsign,
      );
    }
    _sfx(RadioSfx.error);
    unawaited(_stopLocalTransmit(notify: false));
    _setNotice(
      'Canale occupato${callsign != null ? ' da $callsign' : ''}. Attendi il fine trasmissione.',
    );
  }

  void _handleServerError(Map<String, dynamic> message) {
    final code = message['code']?.toString() ?? 'error';
    if (code == 'not_transmitting' || code == 'rate_limited') {
      return;
    }
    if (code == 'busy' || code == 'offline' || code == 'unknown_device') {
      if (_directPressed || _directTransmitting) {
        unawaited(_stopDirectLocalTransmit(notify: false));
      }
      _setNotice(message['message']?.toString() ?? 'Errore del relay.');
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
    if (channelId == null) {
      return;
    }
    final monitored =
        channelId == _activeChannelId || channelId == _openChannelId;
    if (!monitored) {
      return;
    }
    final envelopeJson = message['envelope'];
    if (envelopeJson is! Map<String, dynamic>) {
      return;
    }
    final pcm = await _decryptAudio(
      EncryptedEnvelope.fromJson(envelopeJson),
      channelId,
    );
    _audio.enqueuePlayback(
      pcm,
      source: message['from']?.toString() ?? 'remote',
    );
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
    final list = _messagesByChannel.putIfAbsent(
      stored.channelId,
      () => <ChatMessage>[],
    );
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
    if (stored.fromDeviceId != myId) {
      final channel = _channels.firstWhereOrNull(
        (candidate) => candidate.id == stored.channelId,
      );
      _addNotice(
        kind: RadioNoticeKind.message,
        title: '${chat.fromCallsign} · ${channel?.name ?? 'CANALE'}',
        body: chat.decryptFailed
            ? 'Messaggio cifrato · chiave mancante'
            : chat.text,
        channelId: stored.channelId,
      );
    } else {
      _notify();
    }
  }

  // ---------------------------------------------------------------------------
  // Dispatch: chiamate, unità e comunicazioni
  // ---------------------------------------------------------------------------

  Future<bool> createIncident({
    required String title,
    required IncidentCategory category,
    required IncidentPriority priority,
    String? summary,
    LatLng? point,
    String? locationLabel,
  }) async {
    if (!canDispatch) {
      _setNotice('Solo la centrale può aprire una chiamata.');
      return false;
    }
    if (!isConnected) {
      _setNotice('Relay non connesso.');
      return false;
    }
    final clean = title.trim();
    if (clean.isEmpty) {
      return false;
    }
    final cleanSummary = summary?.trim();
    final cleanLocation = locationLabel?.trim();
    final sent = _relay.send({
      'type': 'incident_create',
      'title': clean,
      'category': category.code,
      'priority': priority.code,
      if (cleanSummary != null && cleanSummary.isNotEmpty)
        'summary': cleanSummary,
      if (point != null) 'lat': point.latitude,
      if (point != null) 'lng': point.longitude,
      if (cleanLocation != null && cleanLocation.isNotEmpty)
        'locationLabel': cleanLocation,
    });
    if (!sent) {
      _setNotice('Apertura chiamata non riuscita.');
    }
    return sent;
  }

  Future<bool> changeIncidentStatus(
    String incidentId,
    IncidentStatus status,
  ) async {
    return _sendIncidentUpdate(incidentId, status: status);
  }

  Future<bool> setIncidentPriority(
    String incidentId,
    IncidentPriority priority,
  ) async {
    return _sendIncidentUpdate(incidentId, priority: priority);
  }

  Future<bool> _sendIncidentUpdate(
    String incidentId, {
    IncidentStatus? status,
    IncidentPriority? priority,
  }) async {
    if (!canDispatch) {
      _setNotice('Solo la centrale può aggiornare una chiamata.');
      return false;
    }
    if (!isConnected) {
      _setNotice('Relay non connesso.');
      return false;
    }
    final sent = _relay.send({
      'type': 'incident_update',
      'incidentId': incidentId,
      if (status != null) 'status': status.code,
      if (priority != null) 'priority': priority.code,
    });
    if (!sent) {
      _setNotice('Aggiornamento non riuscito.');
    }
    return sent;
  }

  Future<bool> assignIncident(String incidentId, List<String> deviceIds) async {
    if (!canDispatch) {
      _setNotice('Solo la centrale può assegnare le unità.');
      return false;
    }
    if (!isConnected) {
      _setNotice('Relay non connesso.');
      return false;
    }
    final sent = _relay.send({
      'type': 'incident_assign',
      'incidentId': incidentId,
      'deviceIds': deviceIds,
    });
    if (!sent) {
      _setNotice('Assegnazione non riuscita.');
    }
    return sent;
  }

  Future<bool> addIncidentNote(String incidentId, String text) async {
    final clean = text.trim();
    if (clean.isEmpty) {
      return false;
    }
    if (!canDispatch) {
      _setNotice('Solo la centrale può scrivere nella cronologia.');
      return false;
    }
    if (!isConnected) {
      _setNotice('Relay non connesso.');
      return false;
    }
    final sent = _relay.send({
      'type': 'incident_note',
      'incidentId': incidentId,
      'text': clean,
    });
    if (!sent) {
      _setNotice('Nota non inviata.');
    }
    return sent;
  }

  Future<bool> broadcastDispatch(String text) async {
    final clean = text.trim();
    if (clean.length < 2) {
      return false;
    }
    if (!canDispatch) {
      _setNotice('Solo la centrale può trasmettere a tutte le unità.');
      return false;
    }
    if (!isConnected) {
      _setNotice('Relay non connesso.');
      return false;
    }
    final sent = _relay.send({
      'type': 'dispatch_broadcast',
      'text': clean,
    });
    if (!sent) {
      _setNotice('Comunicazione non inviata.');
    }
    return sent;
  }

  /// Invia le coordinate della chiamata a tutte le unità assegnate, in chat
  /// diretta. Restituisce quante unità hanno ricevuto il messaggio.
  Future<int> sendIncidentCoordinates(Incident incident) async {
    final point = incident.point;
    if (point == null || incident.assignedDeviceIds.isEmpty) {
      _setNotice('Nessuna coordinata o unità assegnata.');
      return 0;
    }
    final lat = point.latitude.toStringAsFixed(6);
    final lng = point.longitude.toStringAsFixed(6);
    final text =
        'CHIAMATA ${incident.id} · ${incident.title}\n'
        '${incident.location}\n'
        'https://maps.google.com/?q=$lat,$lng';
    var delivered = 0;
    for (final deviceId in incident.assignedDeviceIds) {
      if (await sendDirectMessage(deviceId, text)) {
        delivered += 1;
      }
    }
    if (delivered > 0) {
      _setNotice('Coordinate inviate a $delivered unità.');
    }
    return delivered;
  }

  void _applyIncident(Map<String, dynamic> message) {
    final json = message['incident'];
    if (json is! Map<String, dynamic>) {
      return;
    }
    final incident = Incident.fromJson(json);
    final index = _incidents.indexWhere((entry) => entry.id == incident.id);
    final before = index >= 0 ? _incidents[index] : null;
    if (index >= 0) {
      _incidents[index] = incident;
    } else {
      _incidents.add(incident);
    }
    _incidents.sort(_compareIncidents);
    final isNew = before == null;
    final wasAssigned =
        before != null &&
        before.isOpen &&
        before.assignedDeviceIds.contains(myId);
    final nowAssigned =
        incident.isOpen && incident.assignedDeviceIds.contains(myId);
    if (isNew && canDispatch) {
      _addNotice(
        kind: RadioNoticeKind.system,
        title: 'NUOVA CHIAMATA · ${incident.id}',
        body: '${incident.title} · ${incident.location}',
        critical: incident.priority == IncidentPriority.p1,
      );
      _setNotice('NUOVA CHIAMATA · ${incident.title}');
      unawaited(HapticFeedback.heavyImpact());
      return;
    }
    if (nowAssigned && !wasAssigned) {
      _addNotice(
        kind: RadioNoticeKind.system,
        title: 'ASSEGNAZIONE · ${incident.id}',
        body: '${incident.title} · ${incident.location}',
        critical: incident.priority == IncidentPriority.p1,
      );
      _setNotice('ASSEGNAZIONE · ${incident.title}');
      unawaited(HapticFeedback.heavyImpact());
      return;
    }
    _notify();
  }

  void _handleDispatchBroadcast(Map<String, dynamic> message) {
    final text = message['text']?.toString().trim() ?? '';
    if (text.isEmpty) {
      return;
    }
    final callsign = message['fromCallsign']?.toString() ?? 'CENTRALE';
    _addNotice(
      kind: RadioNoticeKind.system,
      title: 'COMUNICAZIONE · $callsign',
      body: text,
    );
    _setNotice('$callsign · $text');
  }

  int _compareIncidents(Incident a, Incident b) {
    if (a.isOpen != b.isOpen) {
      return a.isOpen ? -1 : 1;
    }
    final priority = a.priority.index.compareTo(b.priority.index);
    if (priority != 0) {
      return priority;
    }
    return b.createdAt.compareTo(a.createdAt);
  }

  // ---------------------------------------------------------------------------
  // Chat e PTT diretti 1:1
  // ---------------------------------------------------------------------------

  Future<void> openDirectChat(String peerId) async {
    _activeDirectId = peerId;
    _directUnread[peerId] = 0;
    _notify();
    if (isConnected) {
      _relay.send({
        'type': 'direct_history',
        'toDeviceId': peerId,
        'limit': 60,
      });
    }
  }

  void closeDirectChat([String? peerId]) {
    if (peerId != null && _activeDirectId != peerId) {
      return;
    }
    _activeDirectId = null;
    _notify();
  }

  Future<bool> sendDirectMessage(String peerId, String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (!isConnected) {
      _setNotice('Relay non connesso.');
      return false;
    }
    final peer = _members.values.firstWhereOrNull(
      (member) => member.deviceId == peerId,
    );
    if (peer == null) {
      _setNotice('Operatore non trovato.');
      return false;
    }
    final envelope = EncryptedEnvelope.plain(
      utf8.encode(
        jsonEncode({
          'text': trimmed,
          'at': DateTime.now().toIso8601String(),
        }),
      ),
    );
    final sent = _relay.send({
      'type': 'direct_message',
      'toDeviceId': peerId,
      'envelope': envelope.toJson(),
    });
    if (!sent) {
      _setNotice('Invio diretto non riuscito.');
      return false;
    }
    _directUnread[peerId] = 0;
    return true;
  }

  void _enqueueDirectMessage(Map<String, dynamic> message) {
    _directMessageChain = _directMessageChain.then((_) async {
      try {
        await _processDirectMessage(message);
      } catch (error) {
        debugPrint('Messaggio diretto scartato: $error');
      }
    });
  }

  Future<void> _processDirectMessage(Map<String, dynamic> message) async {
    final json = message['message'];
    if (json is! Map<String, dynamic>) {
      return;
    }
    final stored = StoredDirectMessage.fromJson(json);
    final chat = await _decryptDirect(stored);
    final peerId = stored.peerFor(myId);
    if (peerId.isEmpty) {
      return;
    }
    final list = _directMessages.putIfAbsent(
      peerId,
      () => <DirectChatMessage>[],
    );
    if (list.any((candidate) => candidate.id == chat.id)) {
      return;
    }
    list.add(chat);
    list.sort((a, b) => a.sentAt.compareTo(b.sentAt));
    if (list.length > 200) {
      list.removeRange(0, list.length - 200);
    }
    if (!chat.isMine && _activeDirectId != peerId) {
      _directUnread[peerId] = (_directUnread[peerId] ?? 0) + 1;
      _addNotice(
        kind: RadioNoticeKind.message,
        title: '${stored.fromCallsign} · DIRETTO',
        body: chat.decryptFailed
            ? 'Messaggio diretto non leggibile'
            : chat.text,
      );
    } else {
      _notify();
    }
  }

  Future<DirectChatMessage> _decryptDirect(StoredDirectMessage stored) async {
    try {
      if (!stored.envelope.isPlain) {
        throw StateError('Messaggio diretto non cifrato con chiave');
      }
      final clear = utf8.decode(stored.envelope.plainBytes);
      var text = clear;
      try {
        final decoded = jsonDecode(clear);
        if (decoded is Map<String, dynamic> && decoded['text'] is String) {
          text = decoded['text'] as String;
        }
      } catch (_) {
        /* payload legacy in chiaro */
      }
      return DirectChatMessage(
        id: stored.id,
        peerId: stored.peerFor(myId),
        fromDeviceId: stored.fromDeviceId,
        fromCallsign: stored.fromCallsign,
        sentAt: stored.sentAt,
        text: text,
        isMine: stored.fromDeviceId == myId,
      );
    } catch (_) {
      return DirectChatMessage(
        id: stored.id,
        peerId: stored.peerFor(myId),
        fromDeviceId: stored.fromDeviceId,
        fromCallsign: stored.fromCallsign,
        sentAt: stored.sentAt,
        text: '',
        isMine: stored.fromDeviceId == myId,
        decryptFailed: true,
      );
    }
  }

  void _applyDirectHistory(Map<String, dynamic> message) {
    final peerId = message['toDeviceId']?.toString() ??
        message['peerId']?.toString();
    if (peerId == null) {
      return;
    }
    final stored = (message['messages'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(StoredDirectMessage.fromJson)
        .toList();
    _directMessageChain = _directMessageChain.then((_) async {
      final list = _directMessages.putIfAbsent(
        peerId,
        () => <DirectChatMessage>[],
      );
      final known = {for (final item in list) item.id};
      for (final entry in stored) {
        if (known.contains(entry.id)) {
          continue;
        }
        final chat = await _decryptDirect(entry);
        list.add(chat);
        known.add(chat.id);
      }
      list.sort((a, b) => a.sentAt.compareTo(b.sentAt));
      if (list.length > 200) {
        list.removeRange(0, list.length - 200);
      }
      _notify();
    });
  }

  Future<void> beginDirectPtt(String peerId) async {
    if (_directPressed || _directTransmitting) {
      return;
    }
    if (!isConnected) {
      _setNotice('Relay non connesso.');
      return;
    }
    final peer = _members.values.firstWhereOrNull(
      (member) => member.deviceId == peerId,
    );
    if (peer == null || !peer.online) {
      _setNotice('Operatore non in linea.');
      return;
    }
    if (!_audioReady) {
      _setNotice('Audio non disponibile su questo dispositivo.');
      return;
    }
    if (_pttPressed || _transmitting) {
      await endPtt();
    }
    _directPressed = true;
    _directPendingPeer = peerId;
    _notify();
    final allowed = await _audio.ensureMicPermission();
    if (!_directPressed) {
      return;
    }
    if (!allowed) {
      _directPressed = false;
      _directPendingPeer = null;
      _notify();
      _setNotice('Autorizza il microfono per parlare.');
      return;
    }
    if (!isConnected) {
      _directPressed = false;
      _directPendingPeer = null;
      _notify();
      _setNotice('Connessione persa.');
      return;
    }
    _relay.send({
      'type': 'direct_ptt_start',
      'toDeviceId': peerId,
    });
    if (_settings.sideTone) {
      _sfx(RadioSfx.pttPress);
    }
  }

  Future<void> endDirectPtt() async {
    if (!_directPressed && !_directTransmitting) {
      return;
    }
    final wasTransmitting = _directTransmitting;
    final peer = _directPendingPeer;
    _directPressed = false;
    if (peer != null && isConnected) {
      _relay.send({'type': 'direct_ptt_end', 'toDeviceId': peer});
    }
    if (wasTransmitting && _settings.rogerBeep) {
      _sfx(RadioSfx.pttRelease);
    }
    await _stopDirectLocalTransmit();
  }

  Future<void> _stopDirectLocalTransmit({bool notify = true}) async {
    _directPressed = false;
    _directTransmitting = false;
    _directPendingPeer = null;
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

  void _handleDirectPttStart(Map<String, dynamic> message) {
    final from = message['fromDeviceId']?.toString();
    final to = message['toDeviceId']?.toString();
    final callsign = message['callsign']?.toString() ?? 'SCONOSCIUTO';
    if (from == null || to == null) {
      return;
    }
    if (from == myId) {
      if (_directPendingPeer != null && _directPendingPeer != to) {
        return;
      }
      _directPressed = true;
      _directTransmitting = true;
      _directPendingPeer = to;
      _notify();
      unawaited(_startCapture());
      unawaited(WakelockPlus.enable());
      unawaited(HapticFeedback.mediumImpact());
      return;
    }
    if (to != myId) {
      return;
    }
    if (_directTalkerPeer != null && _directTalkerPeer != from) {
      return;
    }
    _directTalkerPeer = from;
    _directTalkerCallsign = callsign;
    _sfx(RadioSfx.rxStart);
    if (_activeDirectId != from) {
      _setNotice('Chiamata diretta da $callsign');
    }
    _notify();
  }

  void _handleDirectPttEnd(Map<String, dynamic> message) {
    final from = message['fromDeviceId']?.toString();
    if (from == null) {
      return;
    }
    if (from == myId) {
      final wasTransmitting = _directTransmitting;
      unawaited(_stopDirectLocalTransmit());
      if (wasTransmitting && _settings.rogerBeep) {
        _sfx(RadioSfx.pttRelease);
      }
      return;
    }
    if (from != _directTalkerPeer) {
      return;
    }
    _directTalkerPeer = null;
    _directTalkerCallsign = null;
    _notify();
  }

  void _enqueueDirectAudio(Map<String, dynamic> message) {
    _directAudioChain = _directAudioChain.then((_) async {
      try {
        await _processDirectAudio(message);
      } catch (error) {
        debugPrint('Audio diretto scartato: $error');
      }
    });
  }

  Future<void> _processDirectAudio(Map<String, dynamic> message) async {
    final from = message['from']?.toString();
    if (from == null || from != _directTalkerPeer) {
      return;
    }
    final envelopeJson = message['envelope'];
    if (envelopeJson is! Map<String, dynamic>) {
      return;
    }
    final envelope = EncryptedEnvelope.fromJson(envelopeJson);
    if (!envelope.isPlain) {
      return;
    }
    final pcm = envelope.plainBytes;
    _audio.enqueuePlayback(pcm, source: from);
    level.value = max(level.value, AudioService.estimateLevel(pcm));
    if (_recordingEnabled) {
      unawaited(_recorder.append(pcm));
    }
  }

  Future<void> _replaceHistory(
    String channelId,
    List<StoredMessage> stored,
  ) async {
    final decrypted = <ChatMessage>[];
    for (final message in stored) {
      decrypted.add(await _decryptStored(message));
    }
    final existing = _messagesByChannel[channelId] ?? <ChatMessage>[];
    final byId = <String, ChatMessage>{
      for (final message in decrypted) message.id: message,
      for (final message in existing) message.id: message,
    };
    final merged = byId.values.toList()
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
    if (merged.length > 200) {
      merged.removeRange(0, merged.length - 200);
    }
    _messagesByChannel[channelId] = merged;
    _notify();
  }

  Future<ChatMessage> _decryptStored(StoredMessage stored) async {
    try {
      final clear = stored.envelope.isPlain
          ? utf8.decode(stored.envelope.plainBytes)
          : await _decryptTextWithCipher(stored);
      var text = clear;
      try {
        final decoded = jsonDecode(clear);
        if (decoded is Map<String, dynamic> && decoded['text'] is String) {
          text = decoded['text'] as String;
        }
      } catch (_) {
        /* payload legacy in chiaro */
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

  Future<String> _decryptTextWithCipher(StoredMessage stored) async {
    final cipher = _ciphers[stored.channelId];
    if (cipher == null) {
      throw StateError('Chiave canale mancante per ${stored.channelId}');
    }
    return cipher.decryptText(stored.envelope);
  }

  Future<Uint8List> _decryptAudio(
    EncryptedEnvelope envelope,
    String channelId,
  ) async {
    if (envelope.isPlain) {
      return envelope.plainBytes;
    }
    final cipher = _ciphers[channelId];
    if (cipher == null) {
      throw StateError('Chiave canale mancante per $channelId');
    }
    return cipher.decryptBytes(envelope);
  }

  /// Canale aperto: senza chiave il payload viaggia in chiaro dentro l'envelope
  /// che il relay inoltra. Con una chiave configurata resta AES-256-GCM.
  Future<EncryptedEnvelope> _encryptPayload(
    List<int> data,
    String channelId,
  ) async {
    final cipher = _ciphers[channelId];
    if (cipher == null) {
      return EncryptedEnvelope.plain(data);
    }
    return cipher.encryptBytes(data);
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
    _sfx(RadioSfx.sos);
    unawaited(_audio.startSiren());
    unawaited(HapticFeedback.heavyImpact());
    _addNotice(
      kind: RadioNoticeKind.sos,
      title: 'SOS · ${event.callsign}',
      body: event.message?.isNotEmpty == true
          ? event.message!
          : 'Richiesta di soccorso ricevuta.',
      system: true,
      critical: true,
    );
    _setNotice(
      'SOS di ${event.callsign}. Posizione e acknowledge disponibili.',
    );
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
      final callsign = _activeSos!.callsign;
      _activeSos = null;
      unawaited(_audio.stopSiren());
      _addNotice(
        kind: RadioNoticeKind.sos,
        title: 'SOS chiuso · $callsign',
        body: 'Allarme gestito dal comando.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Channels & keys
  // ---------------------------------------------------------------------------

  Future<void> _selectInitialChannel() async {
    final preferred = _settings.lastChannelId;
    TacticalChannel? target = _channels.firstWhereOrNull(
      (channel) => channel.id == preferred,
    );
    target ??= _channels.firstWhereOrNull(
      (channel) => _joined.contains(channel.id),
    );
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

  Future<void> selectChannel(
    String channelId, {
    bool keepScanning = false,
  }) async {
    final channel = _channels.firstWhereOrNull(
      (candidate) => candidate.id == channelId,
    );
    if (channel == null) {
      return;
    }
    if (_settings.lockChannel && !keepScanning) {
      _sfx(RadioSfx.error);
      _setNotice('Ghiera canali bloccata. Sbloccala dalle impostazioni.');
      return;
    }
    if (!keepScanning) {
      _stopScan();
    }
    if (_pttPressed || _transmitting) {
      await endPtt();
    }
    _activeChannelId = channelId;
    _unread[channelId] = 0;
    _sfx(RadioSfx.channelSwitch);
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

  /// Apre o chiude il canale tenuto in ascolto continuo.
  Future<void> toggleOpenChannel(String channelId) async {
    final channel = _channels.firstWhereOrNull(
      (candidate) => candidate.id == channelId,
    );
    if (channel == null) {
      return;
    }
    if (_openChannelId == channelId) {
      if (_pendingChannel == channelId && (_pttPressed || _transmitting)) {
        await endPtt();
      }
      _openChannelId = null;
      _settings = _settings.copyWith(clearOpenChannelId: true);
      await _storage.saveSettings(_settings);
      _sfx(RadioSfx.channelSwitch);
      _setNotice('Canale aperto chiuso. ${channel.name} resta nella rete.');
      _notify();
      return;
    }
    _openChannelId = channelId;
    _settings = _settings.copyWith(openChannelId: channelId);
    await _storage.saveSettings(_settings);
    _joined.add(channelId);
    if (isConnected) {
      _relay.send({'type': 'join_channel', 'channelId': channelId});
    }
    _sfx(RadioSfx.channelSwitch);
    _setNotice(
      'Canale aperto: ${channel.name} resta in ascolto anche fuori dalla schermata radio.',
    );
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
      // Canale aperto: nessuna chiave generata, chi è connesso può parlare.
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
    final channel = _channels.firstWhereOrNull(
      (candidate) => candidate.id == id,
    );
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

  /// PTT a scatto del canale aperto: il primo tocco apre il microfono, il
  /// secondo lo chiude. Senza canale aperto resta il push-to-talk classico.
  Future<void> togglePtt({bool priority = false}) async {
    if (_pttPressed || _transmitting) {
      await endPtt();
      return;
    }
    await beginPtt(priority: priority);
  }

  Future<void> beginPtt({bool priority = false}) async {
    final channelId = _activeChannelId;
    if (_pttPressed || _transmitting) {
      return;
    }
    if (_directPressed || _directTransmitting) {
      _setNotice('Chiamata diretta in corso.');
      return;
    }
    if (!isConnected || channelId == null) {
      _setNotice('Relay non connesso.');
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
    if (_settings.sideTone) {
      _sfx(RadioSfx.pttPress);
    }
  }

  Future<void> endPtt() async {
    if (!_pttPressed && !_transmitting) {
      return;
    }
    final wasTransmitting = _transmitting;
    final channel = _pendingChannel ?? _activeChannelId;
    _pttPressed = false;
    if (channel != null && isConnected) {
      _relay.send({'type': 'ptt_end', 'channelId': channel});
    }
    if (wasTransmitting && _settings.rogerBeep) {
      _sfx(RadioSfx.pttRelease);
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
    if (_directTransmitting) {
      final peer = _directPendingPeer;
      if (!isConnected || peer == null) {
        return;
      }
      // La voce diretta usa l'envelope in chiaro: il relay la consegna solo
      // al peer, ma non è cifrata end-to-end come i canali con chiave.
      _relay.send({
        'type': 'direct_audio',
        'toDeviceId': peer,
        'seq': _audioSeq++,
        'envelope': EncryptedEnvelope.plain(pcm).toJson(),
      });
      if (_recordingEnabled) {
        unawaited(_recorder.append(pcm));
      }
      return;
    }
    final channelId = _activeChannelId;
    if (!_transmitting || channelId == null) {
      return;
    }
    final envelope = await _encryptPayload(pcm, channelId);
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

  Future<bool> sendChatMessage(String text, {String? channelId}) async {
    final targetId = channelId ?? _activeChannelId;
    if (!isConnected || targetId == null) {
      _setNotice('Relay non connesso.');
      return false;
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (!_joined.contains(targetId)) {
      _joined.add(targetId);
      _relay.send({'type': 'join_channel', 'channelId': targetId});
    }
    final envelope = await _encryptPayload(
      utf8.encode(
        jsonEncode({'text': trimmed, 'at': DateTime.now().toIso8601String()}),
      ),
      targetId,
    );
    final sent = _relay.send({
      'type': 'message',
      'channelId': targetId,
      'envelope': envelope.toJson(),
    });
    if (!sent) {
      _setNotice('Invio non riuscito.');
      return false;
    }
    _lastChatChannelId = targetId;
    _settings = _settings.copyWith(lastChatChannelId: targetId);
    unawaited(_storage.saveSettings(_settings));
    return true;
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

  /// Invia il fix corrente nella chat dell'ultima conversazione in cui si è
  /// scritto (o nel canale attivo se non si è ancora scritto).
  Future<void> sendLocationNow({bool shareInChat = true}) async {
    final position = await _location.current();
    if (position == null) {
      _setNotice('Posizione non disponibile.');
      return;
    }
    _onPosition(position);
    if (!shareInChat) {
      _setNotice('Posizione aggiornata.');
      return;
    }
    final target = _lastChatChannelId ?? _activeChannelId;
    final channel = _channels.firstWhereOrNull(
      (candidate) => candidate.id == target,
    );
    if (target == null || channel == null) {
      _setNotice(
        'Posizione aggiornata. Apri una chat per condividerla con il team.',
      );
      return;
    }
    final lat = position.latitude.toStringAsFixed(6);
    final lng = position.longitude.toStringAsFixed(6);
    final sent = await sendChatMessage(
      'POSIZIONE $lat, $lng\nhttps://maps.google.com/?q=$lat,$lng',
      channelId: target,
    );
    if (sent) {
      _setNotice('Posizione inviata in chat su ${channel.name}.');
    }
    _notify();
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
        message: (trimmedMessage == null || trimmedMessage.isEmpty)
            ? null
            : trimmedMessage,
      );
      _relay.send({
        'type': 'sos',
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        if (accuracy != null) 'accuracy': accuracy,
        if (trimmedMessage != null && trimmedMessage.isNotEmpty)
          'message': trimmedMessage,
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
    _sfx(RadioSfx.sos);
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
    if (event.deviceId == myId || canDispatch) {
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

  Future<void> updateSosContact({
    required String name,
    required String phone,
  }) async {
    _settings = _settings.copyWith(
      sosContactName: name.trim(),
      sosContactPhone: phone.trim(),
    );
    await _storage.saveSettings(_settings);
    _notify();
  }

  /// Apre la posizione nel navigatore esterno (Google Maps o app predefinita).
  Future<bool> openMapsFor(LatLng? point) async {
    if (point == null) {
      return false;
    }
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${point.latitude},${point.longitude}',
    );
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      _setNotice('Mappa non aperta: $error');
      return false;
    }
  }

  Future<void> setRadioSfx(bool enabled) async {
    _settings = _settings.copyWith(radioSfx: enabled);
    await _storage.saveSettings(_settings);
    if (enabled) {
      _sfx(RadioSfx.pttPress);
    }
    _notify();
  }

  Future<void> setMapStyle(String style) async {
    _settings = _settings.copyWith(mapStyle: style);
    await _storage.saveSettings(_settings);
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Controlli radio e notifiche
  // ---------------------------------------------------------------------------

  Future<void> _saveSettings() async {
    await _storage.saveSettings(_settings);
    _notify();
  }

  Future<void> setOutputMuted(bool muted) async {
    _settings = _settings.copyWith(outputMuted: muted);
    _audio.configureOutput(muted: muted);
    if (!muted) {
      _sfx(RadioSfx.pttPress);
    }
    _setNotice(muted ? 'Altoparlante muto.' : 'Altoparlante attivo.');
    await _saveSettings();
  }

  Future<void> toggleOutputMuted() => setOutputMuted(!outputMuted);

  Future<void> setVolume(double volume) async {
    final value = volume.clamp(0.0, 1.0);
    _settings = _settings.copyWith(volume: value);
    _audio.configureOutput(volume: value);
    await _saveSettings();
  }

  Future<void> setSquelch(double squelch) async {
    final value = squelch.clamp(0.0, 1.0);
    _settings = _settings.copyWith(squelch: value);
    _audio.configureOutput(squelch: value);
    await _saveSettings();
  }

  Future<void> setRogerBeep(bool enabled) async {
    _settings = _settings.copyWith(rogerBeep: enabled);
    await _saveSettings();
  }

  Future<void> setSideTone(bool enabled) async {
    _settings = _settings.copyWith(sideTone: enabled);
    if (enabled) {
      _sfx(RadioSfx.pttPress);
    }
    await _saveSettings();
  }

  Future<void> setPttHold(bool enabled) async {
    _settings = _settings.copyWith(pttHold: enabled);
    _setNotice(
      enabled
          ? 'PTT a pressione continua.'
          : 'PTT a scatto: un tocco per parlare, un altro per chiudere.',
    );
    await _saveSettings();
  }

  Future<void> setOfflineMaps(bool enabled) async {
    _settings = _settings.copyWith(offlineMaps: enabled);
    _setNotice(
      enabled
          ? 'Mappe offline: solo le tessere già scaricate.'
          : 'Mappe online: scarica le tessere dalla rete.',
    );
    await _saveSettings();
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    _settings = _settings.copyWith(notificationsEnabled: enabled);
    if (enabled) {
      await _localNotifications.requestPermission();
    }
    await _saveSettings();
  }

  Future<void> setChannelLock(bool locked) async {
    _settings = _settings.copyWith(lockChannel: locked);
    if (locked) {
      _stopScan();
    }
    _setNotice(locked ? 'Ghiera canali bloccata.' : 'Ghiera canali sbloccata.');
    await _saveSettings();
  }

  void markNoticesRead() {
    if (_notices.every((notice) => notice.read)) {
      return;
    }
    _notices = _notices
        .map((notice) => notice.read ? notice : notice.copyWith(read: true))
        .toList(growable: false);
    unawaited(_storage.saveNotices(_notices));
    _notify();
  }

  Future<void> clearNotices() async {
    _notices = <RadioNotice>[];
    await _storage.saveNotices(_notices);
    await _localNotifications.cancelAll();
    _notify();
  }

  void _addNotice({
    required RadioNoticeKind kind,
    required String title,
    required String body,
    String? channelId,
    bool system = true,
    bool critical = false,
  }) {
    if (_disposed) {
      return;
    }
    final notice = RadioNotice(
      id: const Uuid().v4(),
      title: title,
      body: body,
      at: DateTime.now(),
      kind: kind,
      channelId: channelId,
    );
    _notices = <RadioNotice>[notice, ..._notices];
    if (_notices.length > 100) {
      _notices = _notices.sublist(0, 100);
    }
    unawaited(_storage.saveNotices(_notices));
    if (system && _settings.notificationsEnabled && !_foreground) {
      final payload = kind == RadioNoticeKind.message && channelId != null
          ? 'message|$channelId'
          : kind.name;
      unawaited(
        _localNotifications.show(
          id: DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
          title: title,
          body: body,
          payload: payload,
          critical: critical,
        ),
      );
    }
    _notify();
  }

  void _handleNotificationTap(String? payload) {
    if (_disposed) {
      return;
    }
    if (payload == null || payload.isEmpty) {
      _pendingTab = 0;
      _notify();
      return;
    }
    final parts = payload.split('|');
    final type = parts.first;
    final channelId = parts.length > 1 ? parts[1] : null;
    switch (type) {
      case 'sos':
      case 'sos_resolved':
        _pendingTab = 2;
        break;
      case 'message':
      case 'channel':
        _pendingTab = 4;
        if (channelId != null &&
            _channels.any((channel) => channel.id == channelId)) {
          unawaited(selectChannel(channelId));
        }
        break;
      default:
        _pendingTab = 0;
    }
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Scanner canali
  // ---------------------------------------------------------------------------

  void toggleScan() {
    if (_scanning) {
      _stopScan();
      return;
    }
    if (_channels.length < 2) {
      _setNotice('Servono almeno due canali per avviare la scansione.');
      return;
    }
    if (_settings.lockChannel) {
      _setNotice('Sblocca la ghiera canali per avviare la scansione.');
      return;
    }
    _scanning = true;
    _setNotice('Scansione canali attiva.');
    _scanTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_scanning || _pttPressed || _transmitting || isBusy) {
        return;
      }
      final current = _activeChannelId;
      final index = _channels.indexWhere((channel) => channel.id == current);
      final next = _channels[(index + 1) % _channels.length];
      unawaited(selectChannel(next.id, keepScanning: true));
    });
    _notify();
  }

  void _stopScan() {
    _scanTimer?.cancel();
    _scanTimer = null;
    if (_scanning) {
      _scanning = false;
      _notify();
    }
  }

  Future<void> monitorSquelch() async {
    if (_audioReady) {
      _audio.configureOutput(squelch: 0);
      _sfx(RadioSfx.rxStart);
    }
    _setNotice('Squelch aperto per 6 secondi.');
    await Future<void>.delayed(const Duration(seconds: 6));
    if (_audioReady) {
      _audio.configureOutput(squelch: _settings.squelch);
    }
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
    final type = message.data['type']?.toString();
    if (type == 'sos') {
      _setNotice('Allarme SOS ricevuto. Apri l\'app per vedere la posizione.');
    } else if (type == 'message') {
      _setNotice('Nuovo traffico cifrato ricevuto.');
    }
    if (_authenticated) {
      // Il WebSocket ha già consegnato l'evento: il push è solo un promemoria.
      return;
    }
    _addNotice(
      kind: type == 'sos' ? RadioNoticeKind.sos : RadioNoticeKind.message,
      title: message.notification?.title ?? 'Tactical Radio',
      body: message.notification?.body ?? 'Nuovo traffico sulla rete.',
      channelId: message.data['channelId']?.toString(),
      system: false,
      critical: type == 'sos',
    );
  }

  // ---------------------------------------------------------------------------
  // Lifecycle & utilities
  // ---------------------------------------------------------------------------

  Future<void> onAppPaused() async {
    _foreground = false;
    if (_directPressed || _directTransmitting) {
      await endDirectPtt();
    }
    if (_pttPressed || _transmitting) {
      await endPtt();
    }
    // Il servizio in foreground (Android) e il canale audio (iOS) tengono
    // viva la connessione; il watchdog si occupa del resto.
    await _background.start();
  }

  Future<void> onAppResumed() async {
    _foreground = true;
    if (_session == null) {
      return;
    }
    if (_audioReady) {
      _audio.configureOutput(
        muted: _settings.outputMuted,
        volume: _settings.volume,
        squelch: _settings.squelch,
      );
    }
    if (!isConnected) {
      await _relay.reconnectNow();
    }
    _notify();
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

  void _sfx(RadioSfx effect) {
    if (!_audioReady || !_settings.radioSfx) {
      return;
    }
    unawaited(_audio.playSfx(effect));
  }

  @override
  void dispose() {
    _disposed = true;
    _levelTimer.cancel();
    _scanTimer?.cancel();
    unawaited(_relayEventsSub.cancel());
    unawaited(_relayStatesSub.cancel());
    unawaited(_pushTapSub?.cancel());
    unawaited(_localTapSub?.cancel());
    final pushSubscription = _pushSubscription;
    if (pushSubscription != null) {
      unawaited(pushSubscription.cancel());
    }
    unawaited(_localNotifications.dispose());
    unawaited(_push.dispose());
    unawaited(_relay.dispose());
    unawaited(_audio.dispose());
    unawaited(_location.stop());
    unawaited(_recorder.stop());
    unawaited(_background.stop());
    level.dispose();
    super.dispose();
  }
}

class _TalkerInfo {
  const _TalkerInfo({required this.callsign, this.priority = false});

  final String callsign;
  final bool priority;
}
