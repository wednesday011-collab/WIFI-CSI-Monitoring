import 'csi_result.dart';

class CsiEvent {
  final CsiResult result;
  final String? previousState;
  final DateTime? previousTimestamp;

  CsiEvent({
    required this.result,
    required this.previousState,
    required this.previousTimestamp,
  });

  factory CsiEvent.fromJson(Map<String, dynamic> json) {
    return CsiEvent(
      result: CsiResult.fromJson(json),

      previousState: json['previous_state'] as String?,

      previousTimestamp: json['previous_timestamp'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              ((json['previous_timestamp'] as num) * 1000).round(),
            ),
    );
  }

  bool get isFirstRecord => previousState == null;

  bool get isResumed {
    if (previousTimestamp == null) {
      return false;
    }

    return result.timestamp
            .difference(previousTimestamp!)
            .inMilliseconds >
        10000;
  }

  String stateLabel(String? state) {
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

  String get description {
    if (isFirstRecord) {
      return '최초 측정 시작';
    }

    if (isResumed) {
      return '측정 재개';
    }

    return '${stateLabel(previousState)} → '
        '${stateLabel(result.state)}';
  }
}