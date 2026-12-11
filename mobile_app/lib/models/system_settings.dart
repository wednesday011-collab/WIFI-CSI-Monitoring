class SystemSettings {
  final String roomId;
  final String roomName;

  final int exitDelaySeconds;
  final int calibrationSeconds;
  final int intrusionThreshold;

  final DateTime? updatedAt;

  const SystemSettings({
    required this.roomId,
    required this.roomName,
    required this.exitDelaySeconds,
    required this.calibrationSeconds,
    required this.intrusionThreshold,
    this.updatedAt,
  });

  // 서버 JSON 데이터를 Dart 객체로 변환
  factory SystemSettings.fromJson(
    Map<String, dynamic> json,
  ) {
    final timestamp =
        (json['updated_at'] as num?)?.toDouble() ?? 0.0;

    return SystemSettings(
      roomId: json['room_id'] as String,
      roomName: json['room_name'] as String,

      exitDelaySeconds:
          json['exit_delay_seconds'] as int,

      calibrationSeconds:
          json['calibration_seconds'] as int,

      intrusionThreshold:
          json['intrusion_threshold'] as int,

      updatedAt: timestamp > 0
          ? DateTime.fromMillisecondsSinceEpoch(
              (timestamp * 1000).round(),
              isUtc: true,
            )
          : null,
    );
  }

  // Dart 객체를 서버 요청용 JSON으로 변환
  Map<String, dynamic> toJson() {
    return {
      'room_name': roomName,
      'exit_delay_seconds': exitDelaySeconds,
      'calibration_seconds': calibrationSeconds,
      'intrusion_threshold': intrusionThreshold,
    };
  }

  // 기존 설정을 유지하면서 일부 값 변경
  SystemSettings copyWith({
    String? roomName,
    int? exitDelaySeconds,
    int? calibrationSeconds,
    int? intrusionThreshold,
  }) {
    return SystemSettings(
      roomId: roomId,
      roomName: roomName ?? this.roomName,

      exitDelaySeconds:
          exitDelaySeconds ?? this.exitDelaySeconds,

      calibrationSeconds:
          calibrationSeconds ?? this.calibrationSeconds,

      intrusionThreshold:
          intrusionThreshold ?? this.intrusionThreshold,

      updatedAt: updatedAt,
    );
  }
}