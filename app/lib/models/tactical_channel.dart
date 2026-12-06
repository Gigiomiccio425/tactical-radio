class TacticalChannel {
  const TacticalChannel({
    required this.id,
    required this.name,
    required this.frequency,
    this.memberCount = 0,
  });

  final String id;
  final String name;
  final String frequency;
  final int memberCount;

  factory TacticalChannel.fromJson(Map<String, dynamic> json) {
    return TacticalChannel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'CANALE').toString(),
      frequency: (json['frequency'] ?? '---.---').toString(),
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
    );
  }

  TacticalChannel copyWith({int? memberCount}) {
    return TacticalChannel(
      id: id,
      name: name,
      frequency: frequency,
      memberCount: memberCount ?? this.memberCount,
    );
  }
}
