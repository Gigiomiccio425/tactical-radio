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

  factory AppSettings.defaults() => const AppSettings();

  factory AppSettings.fromJson(Map<String, dynamic> json) {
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
    );
  }
}
