import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../models/csi_result.dart';

class StatusCard extends StatelessWidget {
  final CsiResult result;

  const StatusCard({
    super.key,
    required this.result,
  });

  // 상태별 색상
  Color get statusColor {
    switch (result.state) {
      case 'empty':
        return const Color(0xFF94A3B8);
      case 'still':
        return const Color(0xFF4ADE80);
      case 'walk':
        return const Color(0xFFFBBF24);
      default:
        return Colors.grey;
    }
  }

  // 상태별 아이콘
  IconData get statusIcon {
    switch (result.state) {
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

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          // 공간 정보
          Row(
            children: [
              const Icon(
                Icons.home_outlined,
                color: Colors.white70,
              ),
              const SizedBox(width: 8),
              Text(
                result.roomId,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // 상태 아이콘
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              statusIcon,
              size: 52,
              color: statusColor,
            ),
          ),

          const SizedBox(height: 16),

          // 현재 상태
          Text(
            result.stateLabel,
            style: TextStyle(
              color: statusColor,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            result.state.toUpperCase(),
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 14,
            ),
          ),

          const SizedBox(height: 28),

          // 분류 신뢰도
          Row(
            mainAxisAlignment:
                MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '분류 신뢰도',
                style: TextStyle(color: Colors.white70),
              ),
              Text(
                '${result.confidencePercent.toStringAsFixed(1)}%',
                style: TextStyle(
                  color: statusColor,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // 신뢰도 진행 바
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: result.confidence.clamp(0.0, 1.0).toDouble(),
              minHeight: 8,
              backgroundColor: const Color(0xFF334155),
              valueColor: AlwaysStoppedAnimation<Color>(
                statusColor,
              ),
            ),
          ),

          const SizedBox(height: 20),

          // 마지막 업데이트 시간
          Text(
            '마지막 업데이트: '
            '${DateFormat('HH:mm:ss').format(result.timestamp)}',
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}