class OccupancyBucket {
  final String label;
  final double occupiedMinutes;
  final double emptyMinutes;
  final double monitoredMinutes;

  OccupancyBucket({
    required this.label,
    required this.occupiedMinutes,
    required this.emptyMinutes,
    required this.monitoredMinutes,
  });

  factory OccupancyBucket.fromJson(
    Map<String, dynamic> json,
  ) {
    return OccupancyBucket(
      label: json['label'],
      occupiedMinutes:
          (json['occupied_minutes'] as num).toDouble(),
      emptyMinutes:
          (json['empty_minutes'] as num).toDouble(),
      monitoredMinutes:
          (json['monitored_minutes'] as num).toDouble(),
    );
  }
}


class OccupancyStats {
  final String roomId;
  final String period;

  final double totalOccupiedSeconds;
  final double totalEmptySeconds;
  final double totalMonitoredSeconds;
  final double totalUnmonitoredSeconds;

  final double? occupancyRate;

  final List<OccupancyBucket> buckets;

  OccupancyStats({
    required this.roomId,
    required this.period,
    required this.totalOccupiedSeconds,
    required this.totalEmptySeconds,
    required this.totalMonitoredSeconds,
    required this.totalUnmonitoredSeconds,
    required this.occupancyRate,
    required this.buckets,
  });

  factory OccupancyStats.fromJson(
    Map<String, dynamic> json,
  ) {
    return OccupancyStats(
      roomId: json['room_id'],
      period: json['period'],

      totalOccupiedSeconds:
          (json['total_occupied_seconds'] as num).toDouble(),

      totalEmptySeconds:
          (json['total_empty_seconds'] as num).toDouble(),

      totalMonitoredSeconds:
          (json['total_monitored_seconds'] as num).toDouble(),

      totalUnmonitoredSeconds:
          (json['total_unmonitored_seconds'] as num).toDouble(),

      occupancyRate:
          (json['occupancy_rate'] as num?)?.toDouble(),

      buckets: (json['buckets'] as List)
          .map((item) => OccupancyBucket.fromJson(item))
          .toList(),
    );
  }
}