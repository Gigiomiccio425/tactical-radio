class AppSettings {
  const AppSettings({
    this.lastChannelId,
    this.sosContactName = '',
    this.sosContactPhone = '',
    this.recordingEnabled = false,
    this.shareLocation = true,
  });

  final String? lastChannelId;
  final String sosContactName;
  final String sosContactPhone;
  final bool recordingEnabled;
  final bool shareLocation;

  factory AppSettings.defaults() => const AppSettings();

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      lastChannelId: json['lastChannelId']?.toString(),
      sosContactName: (json['sosContactName'] ?? '').toString(),
      sosContactPhone: (json['sosContactPhone'] ?? '').toString(),
      recordingEnabled: json['recordingEnabled'] == true,
      shareLocation: json['shareLocation'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        if (lastChannelId != null) 'lastChannelId': lastChannelId,
        'sosContactName': sosContactName,
        'sosContactPhone': sosContactPhone,
        'recordingEnabled': recordingEnabled,
        'shareLocation': shareLocation,
      };

  AppSettings copyWith({
    String? lastChannelId,
    String? sosContactName,
    String? sosContactPhone,
    bool? recordingEnabled,
    bool? shareLocation,
  }) {
    return AppSettings(
      lastChannelId: lastChannelId ?? this.lastChannelId,
      sosContactName: sosContactName ?? this.sosContactName,
      sosContactPhone: sosContactPhone ?? this.sosContactPhone,
      recordingEnabled: recordingEnabled ?? this.recordingEnabled,
      shareLocation: shareLocation ?? this.shareLocation,
    );
  }
}
