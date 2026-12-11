class SecurityStatus {
  final String roomId;
  final String mode;
  final DateTime updatedAt;
  final DateTime? exitDeadline;
  final double remainingSeconds;
  final bool calibrationRequired;

  SecurityStatus({
    required this.roomId,
    required this.mode,
    required this.updatedAt,
    required this.exitDeadline,
    required this.remainingSeconds,
    required this.calibrationRequired,
  });

  factory SecurityStatus.fromJson(Map<String, dynamic> json) {
    return SecurityStatus(
      roomId: json['room_id'],
      mode: json['mode'],

      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        ((json['updated_at'] as num) * 1000).round(),
      ),

      exitDeadline: json['exit_deadline'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              ((json['exit_deadline'] as num) * 1000).round(),
            ),

      remainingSeconds:
          (json['remaining_seconds'] as num).toDouble(),

      calibrationRequired:
          json['calibration_required'] as bool,
    );
  }

  bool get isDisarmed => mode == 'DISARMED';

  bool get isExitDelay => mode == 'EXIT_DELAY';

  bool get isCalibrating => mode == 'CALIBRATING';

  bool get isArmed => mode == 'ARMED';

  bool get isAlert => mode == 'ALERT';

  String get modeLabel {
    switch (mode) {
      case 'DISARMED':
        return '경비 모드 OFF';

      case 'EXIT_DELAY':
        return calibrationRequired
            ? '환경 보정 대기'
            : '외출 대기 중';

      case 'CALIBRATING':
        return '환경 캘리브레이션 중';

      case 'ARMED':
        return '경비 모드 ON';

      case 'ALERT':
        return '침입 의심 감지';

      default:
        return '알 수 없는 상태';
    }
  }
}