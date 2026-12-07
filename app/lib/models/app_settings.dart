class AppSettings {
  const AppSettings({
    this.lastChannelId,
    this.lastChatChannelId,
    this.openChannelId,
    this.sosContactName = '',
    this.sosContactPhone = '',
    this.recordingEnabled = false,
    this.shareLocation = true,
    this.radioSfx = true,
    this.mapStyle = 'dark',
    this.offlineMaps = false,
    this.outputMuted = false,
    this.volume = 1,
    this.squelch = 0.02,
    this.rogerBeep = true,
    this.sideTone = true,
    this.pttHold = true,
    this.notificationsEnabled = true,
    this.lockChannel = false,
  });

  final String? lastChannelId;
  final String? lastChatChannelId;

  /// Canale tenuto aperto in ascolto continuo, anche fuori dalla schermata
  /// radio e mentre si opera su un altro canale.
  final String? openChannelId;
  final String sosContactName;
  final String sosContactPhone;
  final bool recordingEnabled;
  final bool shareLocation;
  final bool radioSfx;

  /// Stile mappa: dark, satellite o topo.
  final String mapStyle;

  /// Usa solo le tessere già scaricate (nessuna richiesta di rete).
  final bool offlineMaps;

  /// Altoparlante muto: l'audio in arrivo non viene riprodotto.
  final bool outputMuted;

  /// Volume di uscita 0..1.
  final double volume;

  /// Soglia squelch 0..1: sotto questo livello il segnale è considerato
  /// rumore di fondo e non viene riprodotto.
  final double squelch;

  /// Roger beep di fine trasmissione.
  final bool rogerBeep;

  /// Tono laterale in trasmissione (sidetone).
  final bool sideTone;

  /// true = PTT a pressione continua; false = PTT a scatto.
  final bool pttHold;

  /// Notifiche di sistema per SOS e traffico.
  final bool notificationsEnabled;

  /// Blocca il cambio canale dalla ghiera (utile durante un turno).
  final bool lockChannel;

  factory AppSettings.defaults() => const AppSettings();

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    double numOr(String key, double fallback) {
      final value = json[key];
      if (value is num) {
        return value.toDouble().clamp(0.0, 1.0);
      }
      return fallback;
    }

    return AppSettings(
      lastChannelId: json['lastChannelId']?.toString(),
      lastChatChannelId: json['lastChatChannelId']?.toString(),
      openChannelId: json['openChannelId']?.toString(),
      sosContactName: (json['sosContactName'] ?? '').toString(),
      sosContactPhone: (json['sosContactPhone'] ?? '').toString(),
      recordingEnabled: json['recordingEnabled'] == true,
      shareLocation: json['shareLocation'] != false,
      radioSfx: json['radioSfx'] != false,
      mapStyle: (json['mapStyle'] ?? 'dark').toString(),
      offlineMaps: json['offlineMaps'] == true,
      outputMuted: json['outputMuted'] == true,
      volume: numOr('volume', 1),
      squelch: numOr('squelch', 0.02),
      rogerBeep: json['rogerBeep'] != false,
      sideTone: json['sideTone'] != false,
      pttHold: json['pttHold'] != false,
      notificationsEnabled: json['notificationsEnabled'] != false,
      lockChannel: json['lockChannel'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    if (lastChannelId != null) 'lastChannelId': lastChannelId,
    if (lastChatChannelId != null) 'lastChatChannelId': lastChatChannelId,
    if (openChannelId != null) 'openChannelId': openChannelId,
    'sosContactName': sosContactName,
    'sosContactPhone': sosContactPhone,
    'recordingEnabled': recordingEnabled,
    'shareLocation': shareLocation,
    'radioSfx': radioSfx,
    'mapStyle': mapStyle,
    'offlineMaps': offlineMaps,
    'outputMuted': outputMuted,
    'volume': volume,
    'squelch': squelch,
    'rogerBeep': rogerBeep,
    'sideTone': sideTone,
    'pttHold': pttHold,
    'notificationsEnabled': notificationsEnabled,
    'lockChannel': lockChannel,
  };

  AppSettings copyWith({
    String? lastChannelId,
    String? lastChatChannelId,
    String? openChannelId,
    bool clearOpenChannelId = false,
    String? sosContactName,
    String? sosContactPhone,
    bool? recordingEnabled,
    bool? shareLocation,
    bool? radioSfx,
    String? mapStyle,
    bool? offlineMaps,
    bool? outputMuted,
    double? volume,
    double? squelch,
    bool? rogerBeep,
    bool? sideTone,
    bool? pttHold,
    bool? notificationsEnabled,
    bool? lockChannel,
  }) {
    return AppSettings(
      lastChannelId: lastChannelId ?? this.lastChannelId,
      lastChatChannelId: lastChatChannelId ?? this.lastChatChannelId,
      openChannelId: clearOpenChannelId
          ? null
          : (openChannelId ?? this.openChannelId),
      sosContactName: sosContactName ?? this.sosContactName,
      sosContactPhone: sosContactPhone ?? this.sosContactPhone,
      recordingEnabled: recordingEnabled ?? this.recordingEnabled,
      shareLocation: shareLocation ?? this.shareLocation,
      radioSfx: radioSfx ?? this.radioSfx,
      mapStyle: mapStyle ?? this.mapStyle,
      offlineMaps: offlineMaps ?? this.offlineMaps,
      outputMuted: outputMuted ?? this.outputMuted,
      volume: volume ?? this.volume,
      squelch: squelch ?? this.squelch,
      rogerBeep: rogerBeep ?? this.rogerBeep,
      sideTone: sideTone ?? this.sideTone,
      pttHold: pttHold ?? this.pttHold,
      notificationsEnabled:
          notificationsEnabled ?? this.notificationsEnabled,
      lockChannel: lockChannel ?? this.lockChannel,
    );
  }
}
