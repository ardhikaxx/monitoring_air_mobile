import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'core/constants/app_theme.dart';
import 'providers/sensor_simulation_provider.dart';
import 'screens/main_navigation_shell.dart';
import 'screens/splash_screen.dart';
import 'services/firebase_iot_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Indonesian locale formatting
  await initializeDateFormatting('id_ID', null);

  IotBackendService? iotService;
  try {
    await Firebase.initializeApp();
    iotService = FirebaseIotService();
  } catch (e) {
    debugPrint('Firebase initialization error: $e');
  }

  // Set clean system UI overlay style
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  runApp(
    ChangeNotifierProvider(
      create: (_) => SensorSimulationProvider(iotService: iotService),
      child: const AquaMonitorApp(),
    ),
  );
}

class AquaMonitorApp extends StatelessWidget {
  final bool showSplash;

  const AquaMonitorApp({
    super.key,
    this.showSplash = true,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AquaMonitor – IoT Water Treatment',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: showSplash ? const SplashScreen() : const MainNavigationShell(),
    );
  }
}
