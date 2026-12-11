import 'package:material_ui/material_ui.dart';
import 'screens/main_screen.dart';

void main() {
  runApp(const CsiMonitorApp());
}

class CsiMonitorApp extends StatelessWidget {
  const CsiMonitorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CSI Monitor',

      debugShowCheckedModeBanner: false,

      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF101827),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4ADE80),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),

      home: const MainScreen(),
    );
  }
}