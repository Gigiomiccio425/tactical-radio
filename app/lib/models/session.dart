class ServerEndpoint {
  const ServerEndpoint({
    required this.name,
    required this.version,
    required this.baseUrl,
  });

  final String name;
  final String version;
  final String baseUrl;

  factory ServerEndpoint.fromJson(Map<String, dynamic> json, {required String baseUrl}) {
    return ServerEndpoint(
      name: (json['name'] ?? 'Tactical Relay').toString(),
      version: (json['version'] ?? '1.0.0').toString(),
      baseUrl: baseUrl,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'version': version,
        'baseUrl': baseUrl,
      };
}

class DeviceProfile {
  const DeviceProfile({
    required this.id,
    required this.callsign,
    required this.role,
    required this.channels,
  });

  final String id;
  final String callsign;
  final String role;
  final List<String> channels;

  bool get isCommander => role == 'commander';
  bool get isDispatcher => role == 'dispatcher';
  bool get isDispatch => isCommander || isDispatcher;

  factory DeviceProfile.fromJson(Map<String, dynamic> json) {
    return DeviceProfile(
      id: (json['id'] ?? '').toString(),
      callsign: (json['callsign'] ?? '').toString(),
      role: (json['role'] ?? 'operator').toString(),
      channels: (json['channels'] as List<dynamic>? ?? const [])
          .map((value) => value.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'callsign': callsign,
        'role': role,
        'channels': channels,
      };
}

class Session {
  const Session({
    required this.token,
    required this.device,
    required this.server,
  });

  final String token;
  final DeviceProfile device;
  final ServerEndpoint server;

  factory Session.fromJson(Map<String, dynamic> json) {
    final serverJson = (json['server'] as Map<String, dynamic>? ?? const {});
    return Session(
      token: (json['token'] ?? '').toString(),
      device: DeviceProfile.fromJson(
        (json['device'] as Map<String, dynamic>? ?? const {}),
      ),
      server: ServerEndpoint.fromJson(
        serverJson,
        baseUrl: (serverJson['baseUrl'] ?? '').toString(),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        'device': device.toJson(),
        'server': server.toJson(),
      };

  Session copyWith({
    DeviceProfile? device,
    ServerEndpoint? server,
  }) {
    return Session(
      token: token,
      device: device ?? this.device,
      server: server ?? this.server,
    );
  }
}
