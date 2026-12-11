import 'package:material_ui/material_ui.dart';

import '../models/system_settings.dart';
import '../services/api_service.dart';
import '../config/server_config.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() =>
      _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final ApiService apiService = ApiService();

  final TextEditingController roomNameController =
      TextEditingController();

  SystemSettings? settings;

  bool isLoading = true;
  bool isSaving = false;
  bool isConnected = false;
  bool canEdit = false;

  String? errorMessage;

  int exitDelaySeconds = 60;
  int calibrationSeconds = 60;
  int intrusionThreshold = 2;

  static const cardColor = Color(0xFF1E293B);
  static const accentColor = Color(0xFF4ADE80);

  @override
  void initState() {
    super.initState();
    fetchSettings();
  }

  // 서버 설정 조회
  Future<void> fetchSettings() async {
    if (isSaving) return;

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final data = await apiService.getSettings();

      final securityStatus =
          await apiService.getSecurityStatus();

      if (!mounted) return;

      setState(() {
        settings = data;

        roomNameController.text = data.roomName;

        exitDelaySeconds = data.exitDelaySeconds;
        calibrationSeconds = data.calibrationSeconds;
        intrusionThreshold = data.intrusionThreshold;

        canEdit = securityStatus.isDisarmed;

        isConnected = true;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isConnected = false;
        canEdit = false;
        isLoading = false;
        errorMessage = e.toString();
      });
    }
  }

  // 변경된 설정 저장
  Future<void> saveSettings() async {
    final current = settings;

    if (current == null ||
        isSaving ||
        isLoading ||
        !canEdit) {
      return;
    }

    final roomName = roomNameController.text.trim();

    if (roomName.isEmpty || roomName.length > 30) {
      showMessage(
        '공간 이름은 1~30자로 입력해 주세요.',
        isError: true,
      );
      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      final securityStatus =
          await apiService.getSecurityStatus();

      if (!mounted) return;

      if (!securityStatus.isDisarmed) {
        setState(() {
          canEdit = false;
        });

        showMessage(
          '경비 모드를 해제한 후 설정을 변경해 주세요.',
          isError: true,
        );

        return;
      }

      final updatedSettings = current.copyWith(
        roomName: roomName,
        exitDelaySeconds: exitDelaySeconds,
        calibrationSeconds: calibrationSeconds,
        intrusionThreshold: intrusionThreshold,
      );

      final saved =
          await apiService.updateSettings(updatedSettings);

      if (!mounted) return;

      setState(() {
        settings = saved;

        roomNameController.text = saved.roomName;

        exitDelaySeconds = saved.exitDelaySeconds;
        calibrationSeconds = saved.calibrationSeconds;
        intrusionThreshold = saved.intrusionThreshold;

        isConnected = true;
      });

      showMessage('설정이 저장되었습니다.');
    } catch (e) {
      if (!mounted) return;

      showMessage(
        '설정 저장 실패: $e',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // 메시지 출력
  void showMessage(
    String message, {
    bool isError = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError
            ? Colors.red.shade700
            : Colors.green.shade700,
      ),
    );
  }

  @override
  void dispose() {
    roomNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('설정'),
        actions: [
          IconButton(
            onPressed: isLoading || isSaving
                ? null
                : fetchSettings,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : errorMessage != null
              ? buildErrorScreen()
              : buildSettingsScreen(),
    );
  }

  // 설정 화면
  Widget buildSettingsScreen() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 600,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment:
                CrossAxisAlignment.stretch,
            children: [
              buildConnectionStatus(),

              const SizedBox(height: 16),

              buildDeviceCard(),

              const SizedBox(height: 16),

              buildSecurityCard(),

              const SizedBox(height: 16),

              buildServerCard(),

              const SizedBox(height: 24),

              buildSaveButton(),

              const SizedBox(height: 12),

              if (!canEdit)
                const Text(
                  '경비 모드를 해제한 후 새로고침해 주세요.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.amber,
                    fontSize: 13,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // 서버 연결 상태
  Widget buildConnectionStatus() {
    return Row(
      children: [
        Icon(
          isConnected
              ? Icons.check_circle_outline
              : Icons.error_outline,
          color: isConnected
              ? accentColor
              : Colors.redAccent,
          size: 20,
        ),

        const SizedBox(width: 8),

        Text(
          isConnected
              ? '서버 연결 정상 (최근 조회 기준)'
              : '서버 연결 실패',
          style: TextStyle(
            color: isConnected
                ? accentColor
                : Colors.redAccent,
          ),
        ),
      ],
    );
  }

  // 장치 정보 카드
  Widget buildDeviceCard() {
    return buildCard(
      title: '장치 정보',
      icon: Icons.memory,
      children: [
        TextField(
          controller: roomNameController,
          enabled: canEdit && !isSaving,
          maxLength: 30,
          decoration: const InputDecoration(
            labelText: '공간 이름',
            border: OutlineInputBorder(),
          ),
        ),

        const SizedBox(height: 12),

        buildInfoRow(
          '장치 ID',
          'device001',
        ),

        const SizedBox(height: 12),

        buildInfoRow(
          '공간 ID',
          settings?.roomId ?? '-',
        ),
      ],
    );
  }

  // 경비 설정 카드
  Widget buildSecurityCard() {
    return buildCard(
      title: '경비 설정',
      icon: Icons.shield_outlined,
      children: [
        buildSettingRow(
          title: '외출 대기 시간',
          description: '경비 시작 전 외출 준비 시간',
          value: exitDelaySeconds,
          options: [
            10, 30, 60, 90, 120, 180, 300,
          ],
          unit: '초',
          onChanged: (value) {
            setState(() {
              exitDelaySeconds = value;
            });
          },
        ),

        const Divider(height: 28),

        buildSettingRow(
          title: '환경 캘리브레이션',
          description: '공실 CSI 데이터 수집 시간',
          value: calibrationSeconds,
          options: [
            60, 90, 120, 150, 180,
          ],
          unit: '초',
          onChanged: (value) {
            setState(() {
              calibrationSeconds = value;
            });
          },
        ),

        const Divider(height: 28),

        buildSettingRow(
          title: '침입 감지 기준',
          description: '연속 움직임 분석 결과 횟수',
          value: intrusionThreshold,
          options: [
            1, 2, 3, 4, 5,
          ],
          unit: '회',
          onChanged: (value) {
            setState(() {
              intrusionThreshold = value;
            });
          },
        ),

        const SizedBox(height: 16),

        const Text(
          '경비 모드가 해제된 상태에서만 '
          '설정을 변경할 수 있습니다.',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  // 서버 정보 카드
  Widget buildServerCard() {
    return buildCard(
      title: '서버 정보',
      icon: Icons.dns_outlined,
      children: [
        const Text(
          'API 서버 주소',
          style: TextStyle(
            color: Colors.white54,
          ),
        ),

        const SizedBox(height: 8),

        const SelectableText(
          ServerConfig.apiBaseUrl,
        ),

        const SizedBox(height: 16),

        buildInfoRow(
          '통신 방식',
          'HTTPS / WSS',
        ),

        const SizedBox(height: 12),

        buildInfoRow(
          '인증 방식',
          'Basic Authentication',
        ),

        const SizedBox(height: 12),

        buildInfoRow(
          '서버 환경',
          'Microsoft Azure',
        ),

        const SizedBox(height: 12),

        buildInfoRow(
          '마지막 설정 변경',
          formatUpdatedAt(),
        ),
      ],
    );
  }

  String formatUpdatedAt() {
    final updatedAt = settings?.updatedAt;

    if (updatedAt == null) {
      return '기본 설정';
    }

    final date = updatedAt.toLocal();

    String twoDigits(int value) {
      return value.toString().padLeft(2, '0');
    }

    return '${date.year}.'
        '${twoDigits(date.month)}.'
        '${twoDigits(date.day)} '
        '${twoDigits(date.hour)}:'
        '${twoDigits(date.minute)}';
  }

  // 공통 카드
  Widget buildCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),

      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
      ),

      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                color: accentColor,
                size: 26,
              ),

              const SizedBox(width: 10),

              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          const Divider(),

          const SizedBox(height: 12),

          ...children,
        ],
      ),
    );
  }

  // 읽기 전용 정보
  Widget buildInfoRow(
    String label,
    String value,
  ) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white54,
            ),
          ),
        ),

        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }

  // 드롭다운 설정 항목
  Widget buildSettingRow({
    required String title,
    required String description,
    required int value,
    required List<int> options,
    required String unit,
    required ValueChanged<int> onChanged,
  }) {
    final availableOptions = {
      ...options,
      value,
    }.toList()..sort();

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),

              const SizedBox(height: 5),

              Text(
                description,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(width: 12),

        DropdownButton<int>(
          value: value,

          items: availableOptions.map((option) {
            return DropdownMenuItem<int>(
              value: option,
              child: Text('$option$unit'),
            );
          }).toList(),

          onChanged: !canEdit || isSaving
              ? null
              : (newValue) {
                  if (newValue != null) {
                    onChanged(newValue);
                  }
                },
        ),
      ],
    );
  }

  // 설정 저장 버튼
  Widget buildSaveButton() {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: isSaving ||
                isLoading ||
                !canEdit ||
                !isConnected
            ? null
            : saveSettings,

        style: ElevatedButton.styleFrom(
          backgroundColor: accentColor,
          foregroundColor: const Color(0xFF101827),

          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),

        icon: isSaving
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.save_outlined),

        label: Text(
          isSaving ? '저장 중...' : '설정 저장',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // 서버 조회 실패 화면
  Widget buildErrorScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment:
              MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.cloud_off,
              size: 60,
              color: Colors.redAccent,
            ),

            const SizedBox(height: 16),

            const Text(
              '설정 정보를 불러올 수 없습니다.',
              style: TextStyle(fontSize: 18),
            ),

            const SizedBox(height: 8),

            Text(
              errorMessage ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white54,
              ),
            ),

            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: fetchSettings,
              child: const Text('다시 시도'),
            ),
          ],
        ),
      ),
    );
  }
}