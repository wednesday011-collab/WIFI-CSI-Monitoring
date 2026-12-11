class SecurityEvent {
  final int id;
  final String roomId;
  final String deviceId;
  final DateTime timestamp;
  final String eventType;
  final String state;
  final double confidence;
  final String message;

  SecurityEvent({
    required this.id,
    required this.roomId,
    required this.deviceId,
    required this.timestamp,
    required this.eventType,
    required this.state,
    required this.confidence,
    required this.message,
  });

  factory SecurityEvent.fromJson(Map<String, dynamic> json) {
    return SecurityEvent(
      id: json['id'] as int,
      roomId: json['room_id'] as String,
      deviceId: json['device_id'] as String,
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        ((json['timestamp'] as num) * 1000).round(),
      ),
      eventType: json['event_type'] as String,
      state: json['state'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      message: json['message'] as String,
    );
  }

  String get eventLabel {
    switch (eventType) {
      case 'INTRUSION':
        return '침입 의심 감지';
      default:
        return eventType;
    }
  }

  String get confidencePercent {
    return '${(confidence * 100).toStringAsFixed(1)}%';
  }
}