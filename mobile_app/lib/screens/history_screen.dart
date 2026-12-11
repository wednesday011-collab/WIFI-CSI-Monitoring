import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/csi_event.dart';
import '../services/api_service.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final ApiService apiService = ApiService();

  List<CsiEvent> events = [];

  bool isLoading = true;
  bool isFetching = false;

  String? errorMessage;

  Timer? refreshTimer;

  static const Color cardColor = Color(0xFF1E293B);
  static const Color green = Color(0xFF4ADE80);

  @override
  void initState() {
    super.initState();

    fetchEvents();

    refreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => fetchEvents(),
    );
  }

  Future<void> fetchEvents() async {
    if (isFetching || !mounted) {
      return;
    }

    isFetching = true;

    try {
      final data = await apiService.getEvents(
        limit: 50,
      );

      if (!mounted) return;

      setState(() {
        events = data;
        isLoading = false;
        errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = e.toString();
      });
    } finally {
      isFetching = false;
    }
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    super.dispose();
  }

  Color getStateColor(String state) {
    switch (state) {
      case 'empty':
        return const Color(0xFF94A3B8);

      case 'still':
        return const Color(0xFF4ADE80);

      case 'walk':
        return const Color(0xFFFBBF24);

      default:
        return Colors.white54;
    }
  }

  IconData getStateIcon(String state) {
    switch (state) {
      case 'empty':
        return Icons.meeting_room_outlined;

      case 'still':
        return Icons.person;

      case 'walk':
        return Icons.directions_walk;

      default:
        return Icons.help_outline;
    }
  }

  Widget buildSummaryCard() {
    final latestEvent =
        events.isNotEmpty ? events.first : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),

      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
      ),

      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '조회된 이력',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 13,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  '${events.length}건',
                  style: const TextStyle(
                    color: green,
                    fontSize: 28,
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
                  '최근 기록 상태',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 13,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  latestEvent?.result.stateLabel ?? '-',

                  style: TextStyle(
                    color: latestEvent == null
                        ? Colors.white54
                        : getStateColor(
                            latestEvent.result.state,
                          ),
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildEventCard(CsiEvent event) {
    final result = event.result;
    final color = getStateColor(result.state);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),

      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
      ),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,

            decoration: BoxDecoration(
              color: color.withAlpha(30),
              borderRadius: BorderRadius.circular(12),
            ),

            child: Icon(
              getStateIcon(result.state),
              color: color,
              size: 28,
            ),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.stateLabel,

                  style: TextStyle(
                    color: color,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  event.description,

                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  '신뢰도 '
                  '${result.confidencePercent.toStringAsFixed(1)}%',

                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          Text(
            DateFormat('HH:mm:ss').format(
              result.timestamp.toLocal(),
            ),

            style: const TextStyle(
              color: Colors.white54,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget buildEventList() {
    if (events.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 60),
        child: Center(
          child: Text(
            '저장된 이력이 없습니다.',
            style: TextStyle(color: Colors.white54),
          ),
        ),
      );
    }

    final List<Widget> children = [];

    String? previousDate;

    for (final event in events) {
      final date = DateFormat('yyyy년 MM월 dd일').format(
        event.result.timestamp.toLocal(),
      );

      if (date != previousDate) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(
              top: 16,
              bottom: 12,
            ),

            child: Text(
              date,

              style: const TextStyle(
                color: Colors.white54,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );

        previousDate = date;
      }

      children.add(buildEventCard(event));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget buildBody() {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (errorMessage != null && events.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),

          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: Colors.redAccent,
              ),

              const SizedBox(height: 16),

              Text(
                errorMessage!,
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 16),

              ElevatedButton(
                onPressed: fetchEvents,
                child: const Text('다시 시도'),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 600,
        ),

        child: RefreshIndicator(
          onRefresh: fetchEvents,

          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),

            children: [
              if (errorMessage != null)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                    '갱신 실패 · 마지막 이력 표시 중',
                    style: TextStyle(
                      color: Colors.orangeAccent,
                    ),
                  ),
                ),

              buildSummaryCard(),

              const SizedBox(height: 20),

              const Row(
                children: [
                  Icon(
                    Icons.history,
                    color: green,
                    size: 20,
                  ),

                  SizedBox(width: 8),

                  Text(
                    '최근 상태 변화',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              const Text(
                '최근 50개 기록 · 5초마다 자동 갱신',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                ),
              ),

              buildEventList(),

              const SizedBox(height: 20),

              const Center(
                child: Text(
                  'WiFi CSI Monitoring System',
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('상태 변화 이력'),

        actions: [
          IconButton(
            onPressed: fetchEvents,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: buildBody(),
    );
  }
}