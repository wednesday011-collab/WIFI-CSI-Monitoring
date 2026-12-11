import 'package:material_ui/material_ui.dart';
import '../models/csi_result.dart';

class ProbabilityBar extends StatelessWidget {
  final CsiResult result;

  const ProbabilityBar({
    super.key,
    required this.result,
  });

  // 개별 확률 표시 위젯
  Widget buildBar(
    String label,
    double probability,
    Color color,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
            ),
            Text(
              '${(probability * 100).toStringAsFixed(1)}%',
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: probability.clamp(0.0, 1.0).toDouble(),
            minHeight: 8,
            backgroundColor: const Color(0xFF334155),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '상태별 분류 확률',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 24),

          buildBar(
            '공실 (Empty)',
            result.probEmpty,
            const Color(0xFF94A3B8),
          ),

          const SizedBox(height: 20),

          buildBar(
            '정적 재실 (Still)',
            result.probStill,
            const Color(0xFF4ADE80),
          ),

          const SizedBox(height: 20),

          buildBar(
            '움직임 (Walk)',
            result.probWalk,
            const Color(0xFFFBBF24),
          ),
        ],
      ),
    );
  }
}