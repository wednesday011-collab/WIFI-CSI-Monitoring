import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'history_screen.dart';
import 'security_screen.dart';
import 'settings_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int selectedIndex = 0;

  final List<Widget> screens = const [
    HomeScreen(),
    HistoryScreen(),
    SecurityScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: screens,
      ),

      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        backgroundColor: const Color(0xFF1E293B),
        indicatorColor: const Color(0xFF153D35),
        height: 72,

        onDestinationSelected: (int index) {
          setState(() {
            selectedIndex = index;
          });
        },

        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(
              Icons.home,
              color: Color(0xFF4ADE80),
            ),
            label: '홈',
          ),

          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(
              Icons.history,
              color: Color(0xFF4ADE80),
            ),
            label: '이력',
          ),

          NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            selectedIcon: Icon(
              Icons.shield,
              color: Color(0xFF4ADE80),
            ),
            label: '경비',
          ),

          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(
              Icons.settings,
              color: Color(0xFF4ADE80),
            ),
            label: '설정',
          ),
        ],
      ),
    );
  }
}