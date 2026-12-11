import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/security_status.dart';
import '../services/api_service.dart';
import '../models/security_event.dart';

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});

  @override
  State<SecurityScreen> createState() =>
      _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  final ApiService apiService = ApiService();

  SecurityStatus? status;

  List<SecurityEvent> securityEvents = [];

  bool isEventsLoading = true;
  bool isEventsFetching = false;

  String? eventsErrorMessage;

  Timer? eventsRefreshTimer;

  bool isLoading = true;
  bool isFetching = false;
  bool isProcessing = false;

  String? errorMessage;

  Timer? refreshTimer;

  static const cardColor = Color(0xFF1E293B);
  static const green = Color(0xFF4ADE80);
  static const yellow = Color(0xFFFBBF24);
  static const gray = Color(0xFF94A3B8);
  static const red = Color(0xFFF87171);

  @override
  void initState() {
    super.initState();

    fetchStatus();
    fetchSecurityEvents();

    refreshTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => fetchStatus(),
    );

    eventsRefreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => fetchSecurityEvents(),
    );
  }

  // 서버 경비 상태 조회
  Future<void> fetchStatus() async {
    if (!mounted || isFetching || isProcessing) {
      return;
    }

    isFetching = true;

    try {
      final data = await apiService.getSecurityStatus();

      if (!mounted || isProcessing) return;

      final becameAlert = data.isAlert && status?.isAlert != true;

      setState(() {
        status = data;
        isLoading = false;
        errorMessage = null;
      });
      if (becameAlert) unawaited(fetchSecurityEvents());
    } catch (e) {
      if (!mounted || isProcessing) return;

      setState(() {
        isLoading = false;
        errorMessage = e.toString();
      });
    } finally {
      isFetching = false;
    }
  }

  // 경비 이벤트 조회
  Future<void> fetchSecurityEvents() async {
    if (!mounted || isEventsFetching) return;
    isEventsFetching = true;
    try {
      final events = await apiService.getSecurityEvents();
      if (!mounted) return;
      setState(() {
        securityEvents = events;
        isEventsLoading = false;
        eventsErrorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isEventsLoading = false;
        eventsErrorMessage = e.toString();
      });
    } finally {
      isEventsFetching = false;
    }
  }

  // 경비 시작 및 해제
  Future<void> toggleSecurity() async {
    if (status == null ||
        isProcessing ||
        isFetching ||
        errorMessage != null) {
      return;
    }

    setState(() {
      isProcessing = true;
    });

    try {
      final SecurityStatus data;

      if (status!.isDisarmed) {
        data = await apiService.startSecurity();
      } else {
        data = await apiService.stopSecurity();
      }

      if (!mounted) return;

      setState(() {
        status = data;
        errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          isProcessing = false;
        });

        unawaited(fetchStatus());
      }
    }
  }

  Color getModeColor(SecurityStatus data) {
    if (data.isDisarmed) return gray;
    if (data.isArmed) return green;
    if (data.isAlert) return red;

    return yellow;
  }

  IconData getModeIcon(SecurityStatus data) {
    if (data.isDisarmed) {
      return Icons.shield_outlined;
    }

    if (data.isExitDelay) {
      return data.calibrationRequired
          ? Icons.tune
          : Icons.timer_outlined;
    }

    if (data.isCalibrating) {
      return Icons.tune;
    }

    if (data.isArmed) {
      return Icons.verified_user;
    }

    if (data.isAlert) {
      return Icons.warning_amber_rounded;
    }

    return Icons.help_outline;
  }

  String getModeDescription(SecurityStatus data) {
    if (data.isDisarmed) {
      return '현재 일반 모니터링 모드입니다.';
    }

    if (data.isExitDelay) {
      return data.calibrationRequired
          ? '환경 캘리브레이션 기능 연결 대기 중'
          : '카운트다운이 끝나기 전에 외출해 주세요.';
    }

    if (data.isCalibrating) {
      return '공실 환경의 CSI 데이터를 수집 중입니다.';
    }

    if (data.isArmed) {
      return '실내 침입 여부를 감시 중입니다.';
    }

    if (data.isAlert) {
      return '비정상적인 움직임이 감지되었습니다.';
    }

    return '서버 상태를 확인해 주세요.';
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    eventsRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('경비 모드'),
        actions: [
          IconButton(
            onPressed: fetchStatus,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: buildBody(),
    );
  }

  Widget buildBody() {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (status == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off,
              size: 48,
              color: gray,
            ),
            const SizedBox(height: 16),
            const Text('경비 서버에 연결할 수 없습니다.'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: fetchStatus,
              child: const Text('다시 시도'),
            ),
          ],
        ),
      );
    }

    final data = status!;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildConnectionStatus(),

              const SizedBox(height: 16),

              buildSecurityCard(data),

              const SizedBox(height: 16),

              buildSystemStatus(data),

              const SizedBox(height: 16),

              buildEventCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildConnectionStatus() {
    final connected = errorMessage == null;

    return Row(
      children: [
        Icon(
          connected
              ? Icons.check_circle
              : Icons.error_outline,
          size: 16,
          color: connected ? green : red,
        ),
        const SizedBox(width: 8),
        Text(
          connected
              ? '서버 연결 정상'
              : '서버 연결 또는 요청 오류',
          style: TextStyle(
            color: connected ? green : red,
          ),
        ),
      ],
    );
  }

  Widget buildSecurityCard(SecurityStatus data) {
    final color = getModeColor(data);

    final totalSeconds = data.exitDeadline
        ?.difference(data.updatedAt)
        .inMilliseconds;

    final remainingRatio = totalSeconds != null && totalSeconds > 0
        ? (data.remainingSeconds * 1000 / totalSeconds)
            .clamp(0.0, 1.0)
            .toDouble()
        : 0.0;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: color.withAlpha(30),
              shape: BoxShape.circle,
            ),
            child: Icon(
              getModeIcon(data),
              color: color,
              size: 52,
            ),
          ),

          const SizedBox(height: 20),

          Text(
            data.modeLabel,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),

          const SizedBox(height: 12),

          if (data.isExitDelay) ...[
            Text(
              '${data.remainingSeconds.ceil()}초',
              style: const TextStyle(
                fontSize: 42,
                fontWeight: FontWeight.bold,
                color: yellow,
              ),
            ),

            const SizedBox(height: 12),

            LinearProgressIndicator(
              value: remainingRatio,
              color: yellow,
              backgroundColor: Colors.white12,
              minHeight: 8,
              borderRadius: BorderRadius.circular(10),
            ),

            const SizedBox(height: 16),
          ],

          Text(
            getModeDescription(data),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white54,
            ),
          ),

          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: isProcessing ||
                      errorMessage != null
                  ? null
                  : toggleSecurity,
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    data.isDisarmed ? green : red,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(12),
                ),
              ),
              child: isProcessing
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      data.isDisarmed
                          ? '외출 및 경비 시작'
                          : '경비 모드 해제',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildSystemStatus(SecurityStatus data) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '경비 시스템 상태',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 20),

          buildStatusRow(
            '경비 상태',
            data.mode,
            getModeColor(data),
          ),

          const Divider(height: 24),

          buildStatusRow(
            '환경 캘리브레이션',
            data.isCalibrating
                ? '진행 중'
                : data.isArmed || data.isAlert
                    ? '완료'
                    : '대기 중',
            data.isArmed || data.isAlert
                ? green
                : gray,
          ),

          const Divider(height: 24),

          buildStatusRow(
            '침입 감지',
            data.isAlert
                ? '침입 의심'
                : data.isArmed
                    ? '활성화'
                    : '비활성화',
            data.isAlert
                ? red
                : data.isArmed
                    ? green
                    : gray,
          ),
        ],
      ),
    );
  }

  Widget buildStatusRow(
    String label,
    String value,
    Color color,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white54,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget buildEventCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('최근 경비 이벤트', style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold,
              )),
              IconButton(
                onPressed: fetchSecurityEvents,
                icon: const Icon(Icons.refresh),
                color: gray,
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isEventsLoading)
            const Center(child: CircularProgressIndicator())
          else if (eventsErrorMessage != null)
            const Center(child: Text(
              '경비 이벤트 조회에 실패했습니다.',
              style: TextStyle(color: red),
            ))
          else if (securityEvents.isEmpty) ...[
            const Center(child: Icon(
              Icons.notifications_off_outlined, color: gray, size: 36,
            )),
            const SizedBox(height: 12),
            const Center(child: Text(
              '기록된 경비 이벤트가 없습니다.',
              style: TextStyle(color: Colors.white54),
            )),
            const SizedBox(height: 12),
          ] else
            ...securityEvents.map((event) => buildEventItem(event)),
        ],
      ),
    );
  }

  Widget buildEventItem(SecurityEvent event) {
    final date = event.timestamp.toLocal();
    final dateText = '${date.year}.'
        '${date.month.toString().padLeft(2, '0')}.'
        '${date.day.toString().padLeft(2, '0')}';
    final timeText = '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}:'
        '${date.second.toString().padLeft(2, '0')}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: red.withAlpha(15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: red.withAlpha(50)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: red, size: 28),
          const SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(event.eventLabel, style: const TextStyle(
                color: red, fontSize: 16, fontWeight: FontWeight.bold,
              )),
              const SizedBox(height: 6),
              Text('$dateText $timeText', style: const TextStyle(
                color: Colors.white54, fontSize: 13,
              )),
              const SizedBox(height: 6),
              Text(event.message, style: const TextStyle(fontSize: 14)),
              const SizedBox(height: 6),
              Text('모델 신뢰도: ${event.confidencePercent}',
                style: const TextStyle(color: gray, fontSize: 13)),
            ],
          )),
        ],
      ),
    );
  }
}
