import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';

import '../models/occupancy_stats.dart';
import '../services/api_service.dart';


class OccupancyChart extends StatefulWidget {
  const OccupancyChart({super.key});

  @override
  State<OccupancyChart> createState() =>
      _OccupancyChartState();
}


class _OccupancyChartState extends State<OccupancyChart> {

  final ApiService apiService = ApiService();

  OccupancyStats? stats;

  String period = 'today';

  bool isLoading = true;
  bool isFetching = false;

  String? errorMessage;

  Timer? refreshTimer;

  static const green = Color(0xFF4ADE80);
  static const gray = Color(0xFF64748B);


  @override
  void initState() {
    super.initState();

    fetchStatistics();

    refreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => fetchStatistics(),
    );
  }


  Future<void> fetchStatistics() async {

    if (isFetching || !mounted) return;

    isFetching = true;

    final requestedPeriod = period;

    try {

      final data = await apiService.getOccupancy(
        period: requestedPeriod,
      );

      if (!mounted || period != requestedPeriod) return;

      setState(() {
        stats = data;
        isLoading = false;
        errorMessage = null;
      });

    } catch (e) {

      if (!mounted || period != requestedPeriod) return;

      setState(() {
        isLoading = false;
        errorMessage = e.toString();
      });

    } finally {

      isFetching = false;

      if (mounted && period != requestedPeriod) {
        unawaited(fetchStatistics());
      }
    }
  }


  void changePeriod(String newPeriod) {

    if (period == newPeriod) return;

    setState(() {
      period = newPeriod;
      stats = null;
      isLoading = true;
      errorMessage = null;
    });

    fetchStatistics();
  }


  String formatDuration(double seconds) {

    final totalSeconds = seconds.floor();

    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final remaining = totalSeconds % 60;

    if (hours > 0) {
      return '$hours시간 $minutes분';
    }

    if (minutes > 0) {
      return '$minutes분 $remaining초';
    }

    return '$remaining초';
  }


  @override
  void dispose() {
    refreshTimer?.cancel();
    super.dispose();
  }


  Widget buildPeriodButton(
    String label,
    String value,
  ) {

    final selected = period == value;

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: TextButton(
          onPressed: () => changePeriod(value),

          style: TextButton.styleFrom(
            backgroundColor: selected
                ? green.withAlpha(35)
                : Colors.transparent,

            foregroundColor: selected
                ? green
                : Colors.white54,

            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),

          child: Text(label),
        ),
      ),
    );
  }


  Widget buildChart(OccupancyStats data) {

    final isToday = period == 'today';

    final divisor = isToday ? 1.0 : 60.0;

    final maxY = isToday ? 60.0 : 24.0;

    return SizedBox(
      height: 220,

      child: BarChart(
        BarChartData(

          minY: 0,
          maxY: maxY,

          alignment: BarChartAlignment.spaceAround,

          borderData: FlBorderData(show: false),

          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: isToday ? 15 : 6,

            getDrawingHorizontalLine: (value) {
              return FlLine(
                color: Colors.white12,
                strokeWidth: 1,
                dashArray: [4, 4],
              );
            },
          ),

          titlesData: FlTitlesData(

            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),

            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),

            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 42,
                interval: isToday ? 15 : 6,

                getTitlesWidget: (value, meta) {

                  final unit = isToday ? 'm' : 'h';

                  return Text(
                    '${value.toInt()}$unit',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 10,
                    ),
                  );
                },
              ),
            ),

            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                interval: 1,

                getTitlesWidget: (value, meta) {

                  final index = value.toInt();

                  if (index < 0 ||
                      index >= data.buckets.length) {
                    return const SizedBox.shrink();
                  }

                  if (isToday && index % 4 != 0) {
                    return const SizedBox.shrink();
                  }

                  final label = data.buckets[index].label;

                  return Padding(
                    padding: const EdgeInsets.only(top: 8),

                    child: Text(
                      isToday ? label.substring(0, 2) : label,

                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 10,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          barGroups: List.generate(
            data.buckets.length,
            (index) {

              final bucket = data.buckets[index];

              final occupied =
                  bucket.occupiedMinutes / divisor;

              final empty =
                  bucket.emptyMinutes / divisor;

              final monitored = occupied + empty;

              return BarChartGroupData(
                x: index,

                barRods: [
                  BarChartRodData(
                    toY: monitored,

                    width: isToday ? 7 : 20,

                    color: green,

                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(3),
                    ),

                    rodStackItems: [
                      if (occupied > 0)
                        BarChartRodStackItem(
                          0,
                          occupied,
                          green,
                        ),

                      if (empty > 0)
                        BarChartRodStackItem(
                          occupied,
                          monitored,
                          gray,
                        ),
                    ],
                  ),
                ],
              );
            },
          ),

          barTouchData: BarTouchData(
            enabled: true,

            touchTooltipData: BarTouchTooltipData(

              getTooltipItem: (
                group,
                groupIndex,
                rod,
                rodIndex,
              ) {

                final bucket =
                    data.buckets[group.x];

                return BarTooltipItem(
                  '${bucket.label}\n'
                  '재실: ${bucket.occupiedMinutes.toStringAsFixed(1)}분\n'
                  '공실: ${bucket.emptyMinutes.toStringAsFixed(1)}분',

                  const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }


  Widget buildLegend(
    Color color,
    String label,
  ) {

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [

        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),

        const SizedBox(width: 6),

        Text(
          label,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 12,
          ),
        ),
      ],
    );
  }


  Widget buildStatistics() {

    if (isLoading) {
      return const SizedBox(
        height: 220,
        child: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (stats == null) {
      return SizedBox(
        height: 220,
        child: Center(
          child: Text(
            errorMessage ?? '통계 데이터가 없습니다.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final data = stats!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [

        if (errorMessage != null)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              '갱신 실패 · 마지막 통계 표시 중',
              style: TextStyle(
                color: Colors.orangeAccent,
                fontSize: 12,
              ),
            ),
          ),

        Row(
          children: [

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [

                  const Text(
                    '총 재실 시간',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    formatDuration(
                      data.totalOccupiedSeconds,
                    ),
                    style: const TextStyle(
                      color: green,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [

                  const Text(
                    '측정 시간 대비 재실률',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    data.occupancyRate == null
                        ? '-'
                        : '${data.occupancyRate!.toStringAsFixed(1)}%',

                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        buildChart(data),

        const SizedBox(height: 12),

        Wrap(
          alignment: WrapAlignment.center,
          spacing: 20,
          runSpacing: 8,
          children: [
            buildLegend(green, '재실'),
            buildLegend(gray, '공실'),
            buildLegend(Colors.white12, '미측정 / 미경과'),
          ],
        ),

        const SizedBox(height: 16),

        const Divider(color: Colors.white12),

        const SizedBox(height: 8),

        Text(
          '총 측정 시간: '
          '${formatDuration(data.totalMonitoredSeconds)}',

          style: const TextStyle(
            color: Colors.white54,
            fontSize: 12,
          ),
        ),

        const SizedBox(height: 6),

        Text(
          '미측정 시간: '
          '${formatDuration(data.totalUnmonitoredSeconds)}',

          style: const TextStyle(
            color: Colors.white54,
            fontSize: 12,
          ),
        ),
      ],
    );
  }


  @override
  Widget build(BuildContext context) {

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(20),

      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(20),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [

          const Row(
            children: [

              Icon(
                Icons.bar_chart,
                color: green,
              ),

              SizedBox(width: 8),

              Text(
                '재실 시간 통계',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF101827),
              borderRadius: BorderRadius.circular(12),
            ),

            child: Row(
              children: [
                buildPeriodButton('오늘', 'today'),
                buildPeriodButton('최근 7일', 'week'),
              ],
            ),
          ),

          const SizedBox(height: 24),

          buildStatistics(),
        ],
      ),
    );
  }
}