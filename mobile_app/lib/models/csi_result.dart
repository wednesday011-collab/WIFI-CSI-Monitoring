class CsiResult {
  final int id;
  final String deviceId;
  final String roomId;
  final DateTime timestamp;
  final String state;
  final double confidence;
  final double probEmpty;
  final double probStill;
  final double probWalk;
  final bool occupied;

  CsiResult({
    required this.id,
    required this.deviceId,
    required this.roomId,
    required this.timestamp,
    required this.state,
    required this.confidence,
    required this.probEmpty,
    required this.probStill,
    required this.probWalk,
    required this.occupied,
  });

  // 서버의 JSON 데이터를 Dart 객체로 변환
  factory CsiResult.fromJson(Map<String, dynamic> json) {
    return CsiResult(
      id: json['id'],
      deviceId: json['device_id'],
      roomId: json['room_id'],
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        ((json['timestamp'] as num) * 1000).round(),
      ),
      state: json['state'],
      confidence: (json['confidence'] as num).toDouble(),
      probEmpty: (json['prob_empty'] as num).toDouble(),
      probStill: (json['prob_still'] as num).toDouble(),
      probWalk: (json['prob_walk'] as num).toDouble(),
      occupied: json['occupied'] ??
          (json['state'] == 'still' || json['state'] == 'walk'),
    );
  }

  // 상태를 한글로 변환
  String get stateLabel {
    switch (state) {
      case 'empty':
        return '공실';
      case 'still':
        return '정적 재실';
      case 'walk':
        return '움직임 감지';
      default:
        return '알 수 없음';
    }
  }

  // 신뢰도를 백분율로 변환
  double get confidencePercent => confidence * 100;
}