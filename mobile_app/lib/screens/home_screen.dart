import 'dart:async';
import 'package:material_ui/material_ui.dart';

import '../models/csi_result.dart';
import '../services/api_service.dart';
import '../services/websocket_service.dart';
import '../widgets/status_card.dart';
import '../widgets/probability_bar.dart';
import '../widgets/occupancy_chart.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService apiService = ApiService();
  final WebSocketService webSocketService = WebSocketService();

  CsiResult? result;

  bool isLoading = true;
  bool isConnected = false;
  bool isConnecting = false;
  bool isDataLive = false;

  String? errorMessage;

  StreamSubscription<CsiResult>? subscription;

  Timer? reconnectTimer;
  Timer? watchdogTimer;

  DateTime? lastReceivedAt;

  int connectionGeneration = 0;

  // 앱 최초 실행
  @override
  void initState() {
    super.initState();

    initialize();

    // 3초마다 연결 상태 확인
    reconnectTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) {
        if (!isConnected && !isConnecting) {
          unawaited(connectWebSocket());
        }
      },
    );

    // 1초마다 데이터 최신성 확인
    watchdogTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => checkDataFreshness(),
    );
  }

  Future<void> initialize() async {
    await fetchStatus();

    if (!mounted) return;

    await connectWebSocket();
  }

  // REST API 최신 데이터 조회
  Future<void> fetchStatus() async {
    try {
      final data = await apiService.getStatus();

      if (!mounted) return;

      setState(() {
        if (result == null || data.id >= result!.id) {
          result = data;
        }

        isLoading = false;
        errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = e.toString();
      });
    }
  }

  // 이전 구독 정리
  Future<void> cancelSubscription() async {
    final oldSubscription = subscription;
    subscription = null;

    if (oldSubscription == null) return;

    try {
      await oldSubscription.cancel().timeout(
        const Duration(seconds: 2),
      );
    } catch (e) {
      debugPrint('[Home] 구독 종료 실패: $e');
    }
  }

  // WebSocket 연결
  Future<void> connectWebSocket() async {
    if (!mounted || isConnecting || isConnected) return;

    isConnecting = true;

    final generation = ++connectionGeneration;

    debugPrint('[Home] WebSocket 연결 시도');

    try {
      await cancelSubscription();

      if (!mounted) return;

      await webSocketService.connect();

      if (!mounted || generation != connectionGeneration) {
        await webSocketService.disconnect();
        return;
      }

      setState(() {
        isConnected = true;
        isDataLive = false;
        lastReceivedAt = DateTime.now();
      });

      subscription = webSocketService.stream.listen(
        (data) {
          if (!mounted ||
              generation != connectionGeneration) {
            return;
          }

          setState(() {
            if (result == null || data.id >= result!.id) {
              result = data;
            }

            lastReceivedAt = DateTime.now();
            isConnected = true;
            isLoading = false;
            errorMessage = null;

            isDataLive = isRecentData(result!);
          });
        },

        onError: (Object error) {
          debugPrint('[Home] WebSocket 오류: $error');
          handleDisconnect(generation);
        },

        onDone: () {
          debugPrint('[Home] WebSocket 연결 종료 감지');
          handleDisconnect(generation);
        },

        cancelOnError: true,
      );

      debugPrint('[Home] WebSocket 구독 성공');

    } catch (e) {
      debugPrint('[Home] 연결 실패: $e');

      handleDisconnect(generation);

    } finally {
      isConnecting = false;
    }
  }

  // 연결 끊김 처리
  void handleDisconnect(int generation) {
    if (!mounted ||
        generation != connectionGeneration) {
      return;
    }

    connectionGeneration++;

    setState(() {
      isConnected = false;
      isDataLive = false;
      lastReceivedAt = null;
    });

    debugPrint('[Home] 자동 재접속 대기 중');
  }

  // 분석 결과가 최근 15초 이내인지 확인
  bool isRecentData(CsiResult data) {
    final age = DateTime.now().difference(
      data.timestamp,
    );

    return !age.isNegative &&
        age <= const Duration(seconds: 15);
  }

  // 데이터 수신 상태 감시
  void checkDataFreshness() {
    if (!mounted || !isConnected) return;

    final live = result != null &&
        isRecentData(result!);

    if (live != isDataLive) {
      setState(() {
        isDataLive = live;
      });
    }

    final receivedAt = lastReceivedAt;

    if (receivedAt == null) return;

    final elapsed = DateTime.now().difference(
      receivedAt,
    );

    // 30초 동안 메시지가 없으면 연결 재설정
    if (elapsed >= const Duration(seconds: 30)) {
      debugPrint('[Home] 데이터 수신 시간 초과');

      handleDisconnect(connectionGeneration);
    }
  }

  // 화면 종료 시 자원 정리
  @override
  void dispose() {
    connectionGeneration++;

    reconnectTimer?.cancel();
    watchdogTimer?.cancel();

    unawaited(cancelSubscription());
    unawaited(webSocketService.disconnect());

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101827),

      appBar: AppBar(
        backgroundColor: const Color(0xFF101827),

        title: const Text(
          'CSI Monitor',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),

        actions: [
          IconButton(
            onPressed: fetchStatus,
            icon: const Icon(Icons.refresh),
            tooltip: '새로고침',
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

    // 수신된 데이터가 없는 경우
    if (result == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.cloud_off,
                size: 64,
                color: Colors.redAccent,
              ),

              const SizedBox(height: 16),

              const Text('서버 데이터를 기다리는 중입니다.'),

              const SizedBox(height: 12),

              Text(
                errorMessage ?? '데이터 수신 대기 중',
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 24),

              ElevatedButton(
                onPressed: fetchStatus,
                child: const Text('다시 조회'),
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

        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              // WebSocket 연결 상태
              Row(
                children: [
                  Icon(
                    Icons.circle,
                    size: 10,
                    color: isConnected
                        ? const Color(0xFF4ADE80)
                        : Colors.redAccent,
                  ),

                  const SizedBox(width: 8),

                  Expanded(
                    child: Text(
                      isConnected
                          ? 'WebSocket Connected'
                          : 'Disconnected - Reconnecting',
                      style: TextStyle(
                        color: isConnected
                            ? const Color(0xFF4ADE80)
                            : Colors.redAccent,
                        fontSize: 13,
                      ),
                    ),
                  ),

                  if (isConnected)
                    Text(
                      isDataLive ? 'LIVE' : 'STALE',
                      style: TextStyle(
                        color: isDataLive
                            ? const Color(0xFF4ADE80)
                            : Colors.orangeAccent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 20),

              // 현재 재실 상태
              StatusCard(result: result!),

              const SizedBox(height: 20),

              // 상태별 분류 확률
              ProbabilityBar(result: result!),

              const SizedBox(height: 20),

              const OccupancyChart(),

              const SizedBox(height: 20),

              Center(
                child: Text(
                  isConnected && isDataLive
                      ? 'WiFi CSI Monitoring System'
                      : '마지막으로 수신한 데이터 표시 중',
                  style: const TextStyle(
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
}