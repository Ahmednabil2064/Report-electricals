import 'package:material_ui/material_ui.dart';

import 'models/models.dart';
import 'screens/daily_reports_screen.dart';
import 'screens/employee_evaluation_screen.dart';
import 'screens/equipment_history_screen.dart';
import 'screens/master_data_screen.dart';
import 'services/database_service.dart';
import 'widgets/common_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CementMaintApp());
}

class CementMaintApp extends StatelessWidget {
  const CementMaintApp({super.key});

  @override
  Widget build(BuildContext context) {
    final baseTheme = ThemeData(
      useMaterial3: true,
      fontFamily: 'Cairo',
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.accent,
        surface: AppColors.surface,
      ),
      scaffoldBackgroundColor: AppColors.bg,
    );

    return MaterialApp(
      title: 'REPORT',
      debugShowCheckedModeBanner: false,
      theme: baseTheme,
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  bool _initializing = true;
  String? _initError;

  List<EquipmentItem> _equipmentList = [];
  List<Employee> _employees = [];
  int _refreshToken = 0;

  @override
  void initState() {
    super.initState();
    _loadMasterData();
  }

  Future<void> _loadMasterData() async {
    try {
      final eq = await DatabaseService.instance.getAllEquipment();
      final emp = await DatabaseService.instance.getAllEmployees();
      if (!mounted) return;
      setState(() {
        _equipmentList = eq;
        _employees = emp;
        _initializing = false;
        _initError = null;
        _refreshToken++;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _initError = '$e';
      });
    }
  }

  void _onReportsChanged() {
    setState(() => _refreshToken++);
  }

  @override
  Widget build(BuildContext context) {
    if (_initializing) {
      return Scaffold(
        backgroundColor: AppColors.primary,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Image.asset(
                  'assets/images/report_logo.png',
                  width: 84,
                  height: 84,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'ELECTRICAL MAINTENANCE REPORTS',
                style: TextStyle(
                  color: Color(0xFFFCD34D),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'REPORT',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Loading equipment tags & staff directory...',
                style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13),
              ),
              const SizedBox(height: 20),
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Color(0xFFFCD34D),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_initError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 42, color: Colors.red),
                const SizedBox(height: 12),
                Text('Database initialization failed:\n$_initError', textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: _loadMasterData, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      );
    }

    final screens = [
      DailyReportsScreen(
        equipmentList: _equipmentList,
        employees: _employees,
        onDataChanged: _onReportsChanged,
      ),
      EquipmentHistoryScreen(
        equipmentList: _equipmentList,
        refreshToken: _refreshToken,
      ),
      EmployeeEvaluationScreen(
        employees: _employees,
        refreshToken: _refreshToken,
      ),
      MasterDataScreen(
        equipmentList: _equipmentList,
        employees: _employees,
        onMasterDataUpdated: _loadMasterData,
      ),
    ];

    return Scaffold(
      body: Column(
        children: [
          Expanded(child: IndexedStack(
        index: _selectedIndex,
        children: screens,
      )),
          Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 3), color: AppColors.primaryDark, child: const Text('Developed by Eng.AhmedNabil', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w600))),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.primary.withValues(alpha: 0.14),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.edit_note_outlined),
            selectedIcon: Icon(Icons.edit_note, color: AppColors.primary),
            label: 'Daily Log',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history, color: AppColors.primary),
            label: 'Equipment',
          ),
          NavigationDestination(
            icon: Icon(Icons.analytics_outlined),
            selectedIcon: Icon(Icons.analytics, color: AppColors.primary),
            label: 'Evaluation',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people, color: AppColors.primary),
            label: 'Data',
          ),
        ],
      ),
    );
  }
}
