import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:monitoring_air_mobile/main.dart';
import 'package:monitoring_air_mobile/models/sensor_model.dart';
import 'package:monitoring_air_mobile/models/sensor_reading_model.dart';
import 'package:monitoring_air_mobile/models/sensor_test_result_model.dart';
import 'package:monitoring_air_mobile/models/device_model.dart';
import 'package:monitoring_air_mobile/services/simulation_service.dart';
import 'package:monitoring_air_mobile/providers/sensor_simulation_provider.dart';
import 'package:monitoring_air_mobile/screens/dashboard_screen.dart';
import 'package:monitoring_air_mobile/screens/inlet_monitoring_screen.dart';
import 'package:monitoring_air_mobile/screens/outlet_monitoring_screen.dart';
import 'package:monitoring_air_mobile/screens/main_navigation_shell.dart';
import 'package:monitoring_air_mobile/screens/splash_screen.dart';
import 'package:monitoring_air_mobile/core/constants/app_colors.dart';
import 'package:monitoring_air_mobile/widgets/app_bar_header.dart';
import 'package:monitoring_air_mobile/widgets/app_logo.dart';
import 'package:monitoring_air_mobile/widgets/esp32_wifi_sheet.dart';
import 'package:monitoring_air_mobile/widgets/floating_pill_nav_bar.dart';
import 'package:monitoring_air_mobile/widgets/iot_filter_3d_viewer.dart';
import 'package:monitoring_air_mobile/widgets/monitoring_chart_card.dart';
import 'package:monitoring_air_mobile/widgets/pump_control_card.dart';
import 'package:monitoring_air_mobile/widgets/sensor_group_gauge_card.dart';
import 'package:monitoring_air_mobile/widgets/sensor_mini_chart.dart';
import 'package:monitoring_air_mobile/widgets/sensor_radial_arc_gauge.dart';
import 'package:monitoring_air_mobile/widgets/settings_bottom_sheet.dart';
import 'package:monitoring_air_mobile/widgets/statistics_card.dart';
import 'package:monitoring_air_mobile/widgets/uv_lamp_control_card.dart';

void main() {
  testWidgets('AquaMonitorApp navigation shell and floating pill smoke test', (WidgetTester tester) async {
    final provider = SensorSimulationProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const AquaMonitorApp(showSplash: false),
      ),
    );

    // Initial frame
    await tester.pump(const Duration(milliseconds: 100));

    // Verify Main Shell & Floating Pill Nav is rendered
    expect(find.byType(MainNavigationShell), findsOneWidget);
    expect(find.byType(FloatingPillNavBar), findsOneWidget);
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.descendant(
          of: find.byType(DashboardScreen),
          matching: find.byType(AppBarHeader),
        ),
        matching: find.text('Dashboard Monitoring'),
      ),
      findsOneWidget,
    );
    expect(find.text('Dashboard Monitoring'), findsOneWidget);
    expect(find.text('AquaMonitor'), findsNothing);
    expect(find.text('AquaMonitor • IoT Water Treatment System'), findsNothing);
    expect(find.text('Auto-Sync'), findsNothing);
    expect(find.text('Paused'), findsNothing);
    expect(find.byType(StatisticsCard), findsNothing);
    expect(find.text('Total Sensor'), findsNothing);

    // Tap 'Inlet' tab on floating pill
    await tester.tap(find.text('Inlet'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(InletMonitoringScreen), findsOneWidget);
    expect(find.text('Jalur Inlet (Air Baku)'), findsOneWidget);
    expect(find.text('Air baku sungai sebelum proses filtrasi multimedia'), findsNothing);

    // Tap 'Outlet' tab on floating pill
    await tester.tap(find.text('Outlet'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(OutletMonitoringScreen), findsOneWidget);
    expect(find.text('Jalur Outlet (Air Hasil)'), findsOneWidget);
    expect(find.text('Hasil penyaringan multimedia & disinfeksi UV'), findsNothing);

    provider.dispose();
  });

  testWidgets('Inlet and Outlet monitoring screens display only gauge charts without trend charts', (WidgetTester tester) async {
    final provider = SensorSimulationProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const AquaMonitorApp(showSplash: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Dashboard does not display MonitoringChartCard
    expect(
      find.descendant(
        of: find.byType(DashboardScreen),
        matching: find.byType(MonitoringChartCard),
      ),
      findsNothing,
    );

    // Navigate to Inlet Monitoring screen
    await tester.tap(find.text('Inlet'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.descendant(
        of: find.byType(InletMonitoringScreen),
        matching: find.byType(SensorRadialArcGauge),
      ),
      findsNWidgets(4),
    );
    expect(
      find.descendant(
        of: find.byType(InletMonitoringScreen),
        matching: find.byType(SensorMiniChart),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(InletMonitoringScreen),
        matching: find.text('Tren'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(InletMonitoringScreen),
        matching: find.text('Gauge'),
      ),
      findsNothing,
    );

    // Navigate to Outlet Monitoring screen
    await tester.tap(find.text('Outlet'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.descendant(
        of: find.byType(OutletMonitoringScreen),
        matching: find.byType(SensorRadialArcGauge),
      ),
      findsNWidgets(3),
    );
    expect(
      find.descendant(
        of: find.byType(OutletMonitoringScreen),
        matching: find.byType(SensorMiniChart),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(OutletMonitoringScreen),
        matching: find.text('Tren'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(OutletMonitoringScreen),
        matching: find.text('Gauge'),
      ),
      findsNothing,
    );

    provider.dispose();
  });

  test('SensorSimulationProvider initializes with 7 sensors (4 inlet, 3 outlet)', () {
    final provider = SensorSimulationProvider();

    expect(provider.sensors.length, 7);
    expect(provider.inletSensors.length, 4);
    expect(provider.outletSensors.length, 3);

    // Verify baseline values
    final turbInlet = provider.inletSensors.firstWhere((s) => s.type == SensorType.turbidityInlet);
    final turbOutlet = provider.outletSensors.firstWhere((s) => s.type == SensorType.turbidityOutlet);
    expect(turbInlet.currentValue, 85.0);
    expect(turbOutlet.currentValue, 3.0);

    // Verify water quality comparison metrics
    final quality = provider.waterQualityComparison;
    expect(quality.turbidityReductionPercent, greaterThan(95.0));

    provider.dispose();
  });

  test('Demonstration scenario alters sensor states predictably', () {
    final provider = SensorSimulationProvider();

    // High turbidity scenario
    provider.applyScenario(DemoScenario.highTurbidity);
    final turbInlet = provider.inletSensors.firstWhere((s) => s.type == SensorType.turbidityInlet);
    expect(turbInlet.currentValue, greaterThanOrEqualTo(140.0));
    expect(turbInlet.status, SensorStatus.critical);

    // Sensor offline scenario
    provider.applyScenario(DemoScenario.sensorOffline);
    final offlineSensors = provider.sensors.where((s) => s.status == SensorStatus.offline);
    expect(offlineSensors.isNotEmpty, isTrue);

    // Device offline scenario
    provider.setDeviceStatus(DeviceConnectionStatus.offline);
    expect(provider.device.status, DeviceConnectionStatus.offline);

    // Reset back to normal
    provider.resetScenario();
    expect(provider.currentScenario, DemoScenario.normal);

    provider.dispose();
  });

  test('Sensor test routine executes and returns valid diagnostics', () async {
    final provider = SensorSimulationProvider();
    final sensor = provider.sensors.first;

    final result = await provider.testSensor(sensor.id, (step, progress) {});
    expect(result.sensorId, sensor.id);
    expect(result.latencyMs, greaterThan(0));
    expect(result.voltage, greaterThan(0.0));
    expect(result.status, TestStatus.passed);

    provider.dispose();
  });

  testWidgets('Dashboard renders 2 side-by-side water pump control cards with working ON/OFF switches', (WidgetTester tester) async {
    final provider = SensorSimulationProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const AquaMonitorApp(showSplash: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(PumpControlCard), findsNWidgets(2));
    expect(find.text('Pompa Inlet'), findsOneWidget);
    expect(find.text('Pompa Outlet'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PumpControlCard),
        matching: find.byIcon(Icons.heat_pump_rounded),
      ),
      findsNWidgets(2),
    );
    expect(
      find.descendant(
        of: find.byType(PumpControlCard),
        matching: find.text('Aktif • ON'),
      ),
      findsNWidgets(2),
    );

    // Verify both cards sit side by side on the same row
    final inletRect = tester.getRect(find.widgetWithText(PumpControlCard, 'Pompa Inlet'));
    final outletRect = tester.getRect(find.widgetWithText(PumpControlCard, 'Pompa Outlet'));
    expect(inletRect.top, closeTo(outletRect.top, 1.0));
    expect(inletRect.right, lessThan(outletRect.left));

    // Toggle Pompa Inlet OFF via its Switch
    final inletSwitch = find.descendant(
      of: find.widgetWithText(PumpControlCard, 'Pompa Inlet'),
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(inletSwitch);
    await tester.tap(inletSwitch);
    await tester.pumpAndSettle();

    expect(provider.isInletPumpOn, isFalse);
    expect(provider.isOutletPumpOn, isTrue);
    expect(
      find.descendant(
        of: find.byType(PumpControlCard),
        matching: find.text('Mati • OFF'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(PumpControlCard),
        matching: find.text('Aktif • ON'),
      ),
      findsOneWidget,
    );

    // Toggle Pompa Outlet OFF via its Switch
    final outletSwitch = find.descendant(
      of: find.widgetWithText(PumpControlCard, 'Pompa Outlet'),
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(outletSwitch);
    await tester.tap(outletSwitch);
    await tester.pumpAndSettle();

    expect(provider.isInletPumpOn, isFalse);
    expect(provider.isOutletPumpOn, isFalse);
    expect(
      find.descendant(
        of: find.byType(PumpControlCard),
        matching: find.text('Mati • OFF'),
      ),
      findsNWidgets(2),
    );

    // Toggle Pompa Inlet back ON
    await tester.tap(inletSwitch);
    await tester.pumpAndSettle();

    expect(provider.isInletPumpOn, isTrue);
    expect(
      find.descendant(
        of: find.byType(PumpControlCard),
        matching: find.text('Aktif • ON'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(PumpControlCard),
        matching: find.text('Mati • OFF'),
      ),
      findsOneWidget,
    );

    provider.dispose();
  });

  testWidgets('Dashboard renders UV lamp control card below pump cards with working ON/OFF switch', (WidgetTester tester) async {
    final provider = SensorSimulationProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const AquaMonitorApp(showSplash: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(UvLampControlCard), findsOneWidget);
    expect(find.text('Lampu UV'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(UvLampControlCard),
        matching: find.byIcon(Icons.flare_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(UvLampControlCard),
        matching: find.text('Aktif • ON'),
      ),
      findsOneWidget,
    );

    // Verify UV lamp card sits below both Pompa Inlet and Pompa Outlet cards
    final inletRect = tester.getRect(find.widgetWithText(PumpControlCard, 'Pompa Inlet'));
    final outletRect = tester.getRect(find.widgetWithText(PumpControlCard, 'Pompa Outlet'));
    final uvRect = tester.getRect(find.byType(UvLampControlCard));

    expect(uvRect.top, greaterThanOrEqualTo(inletRect.bottom));
    expect(uvRect.top, greaterThanOrEqualTo(outletRect.bottom));

    // Toggle Lampu UV OFF via its Switch
    final uvSwitch = find.descendant(
      of: find.byType(UvLampControlCard),
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(uvSwitch);
    await tester.tap(uvSwitch);
    await tester.pumpAndSettle();

    expect(provider.isUvLampOn, isFalse);
    expect(
      find.descendant(
        of: find.byType(UvLampControlCard),
        matching: find.byIcon(Icons.flare_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(UvLampControlCard),
        matching: find.text('Mati • OFF'),
      ),
      findsOneWidget,
    );
    expect(provider.activities.first.title, 'Lampu UV Nonaktif');

    // Toggle Lampu UV back ON via its Switch
    await tester.tap(uvSwitch);
    await tester.pumpAndSettle();

    expect(provider.isUvLampOn, isTrue);
    expect(
      find.descendant(
        of: find.byType(UvLampControlCard),
        matching: find.text('Aktif • ON'),
      ),
      findsOneWidget,
    );
    expect(provider.activities.first.title, 'Lampu UV Aktif');

    // Verify resetSimulation restores UV lamp to ON
    provider.setUvLamp(false);
    expect(provider.isUvLampOn, isFalse);
    provider.resetSimulation();
    expect(provider.isUvLampOn, isTrue);

    provider.dispose();
  });

  testWidgets('Dashboard Sensor Inlet and Sensor Outlet display numeric sensor values without gauges', (WidgetTester tester) async {
    final provider = SensorSimulationProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const AquaMonitorApp(showSplash: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final inletCard = find.widgetWithText(SensorGroupGaugeCard, 'Sensor Inlet');
    final outletCard = find.widgetWithText(SensorGroupGaugeCard, 'Sensor Outlet');
    expect(inletCard, findsOneWidget);
    expect(outletCard, findsOneWidget);

    // Verify Sensor Inlet sits below UV lamp card and Sensor Outlet sits below Sensor Inlet
    final uvRect = tester.getRect(find.byType(UvLampControlCard));
    final inletRect = tester.getRect(inletCard);
    final outletRect = tester.getRect(outletCard);
    expect(inletRect.top, greaterThanOrEqualTo(uvRect.bottom));
    expect(outletRect.top, greaterThanOrEqualTo(inletRect.bottom));
    expect(outletRect.width, closeTo(inletRect.width, 1.0));

    // Verify neither card displays any gauge widget
    expect(
      find.descendant(of: inletCard, matching: find.byType(SensorRadialArcGauge)),
      findsNothing,
    );
    expect(
      find.descendant(of: outletCard, matching: find.byType(SensorRadialArcGauge)),
      findsNothing,
    );

    // Verify numeric values, labels, colors, font size, and top-left/bottom-right alignment
    final inletTurbLabel = find.descendant(of: inletCard, matching: find.text('Kekeruhan'));
    final inletTurbVal = find.descendant(of: inletCard, matching: find.text('85.0'));
    expect(inletTurbLabel, findsOneWidget);
    final inletTurbText = tester.widget<Text>(inletTurbVal);
    expect(inletTurbText.style?.color, AppColors.rawWater);
    expect(AppColors.rawWater, const Color(0xFF0F766E));
    expect(inletTurbText.style?.fontSize, greaterThanOrEqualTo(22.0));
    expect(
      tester.getRect(inletTurbVal).top,
      greaterThan(tester.getRect(inletTurbLabel).bottom),
    );
    expect(
      tester.getRect(inletTurbVal).right,
      greaterThan(tester.getRect(inletTurbLabel).left),
    );
    expect(find.descendant(of: inletCard, matching: find.text('Derajat pH')), findsOneWidget);
    expect(
      tester.widget<Text>(find.descendant(of: inletCard, matching: find.text('6.30'))).style?.color,
      AppColors.statusNormal,
    );
    expect(find.descendant(of: inletCard, matching: find.text('Debit Air')), findsOneWidget);
    expect(
      tester.widget<Text>(find.descendant(of: inletCard, matching: find.text('20.0'))).style?.color,
      AppColors.accentCyan,
    );
    expect(find.descendant(of: inletCard, matching: find.text('Suhu Air')), findsOneWidget);
    expect(
      tester.widget<Text>(find.descendant(of: inletCard, matching: find.text('27.0'))).style?.color,
      const Color(0xFFF97316),
    );

    // Verify numeric values, labels, and colors in Sensor Outlet
    expect(find.descendant(of: outletCard, matching: find.text('Kekeruhan')), findsOneWidget);
    expect(
      tester.widget<Text>(find.descendant(of: outletCard, matching: find.text('3.0'))).style?.color,
      AppColors.techBlue,
    );
    expect(find.descendant(of: outletCard, matching: find.text('Derajat pH')), findsOneWidget);
    expect(
      tester.widget<Text>(find.descendant(of: outletCard, matching: find.text('7.00'))).style?.color,
      AppColors.statusNormal,
    );
    expect(find.descendant(of: outletCard, matching: find.text('Suhu Air')), findsOneWidget);
    expect(
      tester.widget<Text>(find.descendant(of: outletCard, matching: find.text('28.0'))).style?.color,
      const Color(0xFFF97316),
    );

    provider.dispose();
  });

  testWidgets('Dashboard renders 3D viewer directly above Pompa Inlet and Pompa Outlet cards', (WidgetTester tester) async {
    final provider = SensorSimulationProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const AquaMonitorApp(showSplash: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final viewer = find.byType(IotFilter3dViewer);
    final inletCard = find.widgetWithText(PumpControlCard, 'Pompa Inlet');
    final outletCard = find.widgetWithText(PumpControlCard, 'Pompa Outlet');

    expect(viewer, findsOneWidget);
    expect(find.text('Model 3D Filter Multimedia'), findsNothing);

    final viewerRect = tester.getRect(viewer);
    final inletRect = tester.getRect(inletCard);
    final outletRect = tester.getRect(outletCard);

    expect(viewerRect.bottom, lessThanOrEqualTo(inletRect.top));
    expect(viewerRect.bottom, lessThanOrEqualTo(outletRect.top));

    provider.dispose();
  });

  testWidgets('3D viewer ignores manual pointer gestures and lets dashboard scroll', (WidgetTester tester) async {
    final provider = SensorSimulationProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const AquaMonitorApp(showSplash: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final viewer = find.byType(IotFilter3dViewer);
    final ignorePointerFinder = find.descendant(
      of: viewer,
      matching: find.byType(IgnorePointer),
    );
    expect(ignorePointerFinder, findsOneWidget);
    final ignorePointer = tester.widget<IgnorePointer>(ignorePointerFinder);
    expect(ignorePointer.ignoring, isTrue);

    final scrollViewFinder = find.descendant(
      of: find.byType(DashboardScreen),
      matching: find.byType(SingleChildScrollView),
    );
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: scrollViewFinder,
        matching: find.byType(Scrollable),
      ),
    );
    final initialOffset = scrollable.position.pixels;

    // Dragging vertically on top of the 3D viewer should pass through to scroll the dashboard
    await tester.dragFrom(tester.getCenter(viewer), const Offset(0, -160));
    await tester.pump(const Duration(milliseconds: 200));

    expect(scrollable.position.pixels, greaterThan(initialOffset));

    provider.dispose();
  });

  test('IotFilter3dViewer auto-sweep stays smoothly within 70-degree front arc', () {
    const viewer = IotFilter3dViewer();

    expect(viewer.sweepDegrees, 70.0);
    expect(viewer.minThetaDeg, -35.0);
    expect(viewer.maxThetaDeg, 35.0);
    expect(viewer.initialCameraOrbit, '32deg 74deg 72%');
    expect(viewer.minCameraOrbit, '-35deg auto 45%');
    expect(viewer.maxCameraOrbit, '35deg auto auto');

    // Starts smoothly at initialThetaDeg (32 deg) with zero jump
    final startTheta = IotFilter3dViewer.computeSweepThetaDeg(elapsedMs: 0);
    expect(startTheta, closeTo(32.0, 1e-6));

    // Sample full 16-second cycle every 16ms (~60fps)
    double minObserved = double.infinity;
    double maxObserved = double.negativeInfinity;
    double prevTheta = startTheta;
    double maxStepDelta = 0.0;

    for (var ms = 16; ms <= 16000; ms += 16) {
      final theta = IotFilter3dViewer.computeSweepThetaDeg(
        elapsedMs: ms.toDouble(),
      );
      expect(theta, inInclusiveRange(-35.0, 35.0));
      if (theta < minObserved) minObserved = theta;
      if (theta > maxObserved) maxObserved = theta;
      final delta = (theta - prevTheta).abs();
      if (delta > maxStepDelta) maxStepDelta = delta;
      prevTheta = theta;
    }

    // Covers the full 70-degree range smoothly and gently
    expect(minObserved, closeTo(-35.0, 0.2));
    expect(maxObserved, closeTo(35.0, 0.2));
    expect(maxStepDelta, lessThan(0.25));

    // Generated JS targets the model-viewer element with bounded 70-deg sine sweep
    final script = IotFilter3dViewer.buildAutoSweepScript();
    expect(script, contains('iot-filter-3d-viewer'));
    expect(script, contains('requestAnimationFrame'));
    expect(script, contains('viewer.cameraOrbit'));
    expect(script, contains('-35.000'));
    expect(script, contains('35.000'));
    expect(script, contains('74deg 72%'));
    expect(IotFilter3dViewer.nonInteractiveCss, contains('pointer-events: none'));
  });

  testWidgets('Dashboard shows vertical flow rate and processed volume pills beside 3D viewer', (WidgetTester tester) async {
    final provider = SensorSimulationProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const AquaMonitorApp(showSplash: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final viewer = find.byType(IotFilter3dViewer);
    final debitText = find.descendant(
      of: find.byType(DashboardScreen),
      matching: find.text('Debit'),
    );
    final olahanText = find.descendant(
      of: find.byType(DashboardScreen),
      matching: find.text('Olahan'),
    );

    expect(debitText, findsOneWidget);
    expect(olahanText, findsOneWidget);
    expect(
      find.text('${provider.device.flowRate.toStringAsFixed(1)} L/m'),
      findsOneWidget,
    );
    expect(
      find.text('${provider.device.totalProcessedVolume.toStringAsFixed(0)} L'),
      findsOneWidget,
    );

    final viewerRect = tester.getRect(viewer);
    final leftPillRect = tester.getRect(debitText);
    final rightPillRect = tester.getRect(olahanText);

    // Left pill sits on the left side and right pill sits on the right side of the 3D area
    expect(leftPillRect.left, lessThan(rightPillRect.left));
    expect(leftPillRect.top, greaterThanOrEqualTo(viewerRect.top));
    expect(leftPillRect.bottom, lessThanOrEqualTo(viewerRect.bottom));
    expect(rightPillRect.top, greaterThanOrEqualTo(viewerRect.top));
    expect(rightPillRect.bottom, lessThanOrEqualTo(viewerRect.bottom));

    // Verify vertical pill container proportions (taller than wide)
    final pillContainer = find.ancestor(
      of: debitText,
      matching: find.byWidgetPredicate(
        (w) => w is Container && w.constraints?.maxWidth == 56,
      ),
    );
    expect(pillContainer, findsOneWidget);
    final pillSize = tester.getSize(pillContainer);
    expect(pillSize.height, greaterThan(pillSize.width));

    // Reactive update when low flow rate scenario is applied
    provider.applyScenario(DemoScenario.lowFlowRate);
    await tester.pump();
    expect(
      find.text('${provider.device.flowRate.toStringAsFixed(1)} L/m'),
      findsOneWidget,
    );
    expect(provider.device.flowRate, lessThan(15.0));

    provider.dispose();
  });

  testWidgets('All monitoring screens render floating capsule AppBarHeader without overlapping body', (WidgetTester tester) async {
    final provider = SensorSimulationProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const AquaMonitorApp(showSplash: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    Future<void> verifyFloatingHeader({
      required Type screenType,
      required String expectedTitle,
      required Finder firstContentFinder,
    }) async {
      final screenFinder = find.byType(screenType);
      final scaffold = tester.widget<Scaffold>(
        find.descendant(of: screenFinder, matching: find.byType(Scaffold)),
      );
      expect(scaffold.extendBodyBehindAppBar, isFalse);

      final headerFinder = find.descendant(
        of: screenFinder,
        matching: find.byType(AppBarHeader),
      );
      expect(headerFinder, findsOneWidget);
      expect(
        find.descendant(of: headerFinder, matching: find.byType(AppBar)),
        findsNothing,
      );
      expect(
        find.descendant(of: headerFinder, matching: find.text(expectedTitle)),
        findsOneWidget,
      );
      final logoFinder = find.descendant(
        of: headerFinder,
        matching: find.byType(AppLogo),
      );
      expect(logoFinder, findsOneWidget);
      final logoWidget = tester.widget<AppLogo>(logoFinder);
      expect(logoWidget.showBadge, isFalse);
      expect(logoWidget.size, 40);
      expect(
        find.descendant(
          of: logoFinder,
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );

      final capsuleMaterialFinder = find.descendant(
        of: headerFinder,
        matching: find.byWidgetPredicate(
          (w) => w is Material && w.shape is StadiumBorder,
        ),
      );
      expect(capsuleMaterialFinder, findsOneWidget);

      final screenWidth = tester.getSize(screenFinder).width;
      final capsuleRect = tester.getRect(capsuleMaterialFinder);
      expect(capsuleRect.left, greaterThanOrEqualTo(16.0));
      expect(capsuleRect.right, lessThanOrEqualTo(screenWidth - 16.0));
      expect(capsuleRect.height, closeTo(AppBarHeader.capsuleHeight, 0.5));

      final headerRect = tester.getRect(headerFinder);
      final contentRect = tester.getRect(firstContentFinder);
      expect(contentRect.top, greaterThanOrEqualTo(headerRect.bottom));
    }

    // 1. Dashboard floating capsule header
    await verifyFloatingHeader(
      screenType: DashboardScreen,
      expectedTitle: 'Dashboard Monitoring',
      firstContentFinder: find.byType(IotFilter3dViewer),
    );

    // Settings button inside floating capsule opens SettingsBottomSheet with AppLogo
    await tester.tap(
      find.descendant(
        of: find.descendant(
          of: find.byType(DashboardScreen),
          matching: find.byType(AppBarHeader),
        ),
        matching: find.byIcon(Icons.tune_rounded),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SettingsBottomSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SettingsBottomSheet),
        matching: find.byType(AppLogo),
      ),
      findsOneWidget,
    );
    Navigator.of(tester.element(find.byType(SettingsBottomSheet))).pop();
    await tester.pumpAndSettle();

    // Wi-Fi button inside floating capsule opens Esp32WifiSheet with AppLogo
    await tester.tap(
      find.descendant(
        of: find.descendant(
          of: find.byType(DashboardScreen),
          matching: find.byType(AppBarHeader),
        ),
        matching: find.byIcon(Icons.wifi_rounded),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Esp32WifiSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Esp32WifiSheet),
        matching: find.byType(AppLogo),
      ),
      findsOneWidget,
    );
    Navigator.of(tester.element(find.byType(Esp32WifiSheet))).pop();
    await tester.pumpAndSettle();

    // 2. Inlet floating capsule header
    await tester.tap(find.text('Inlet'));
    await tester.pump(const Duration(milliseconds: 300));
    await verifyFloatingHeader(
      screenType: InletMonitoringScreen,
      expectedTitle: 'Inlet Monitoring',
      firstContentFinder: find.text('Jalur Inlet (Air Baku)'),
    );

    // 3. Outlet floating capsule header
    await tester.tap(find.text('Outlet'));
    await tester.pump(const Duration(milliseconds: 300));
    await verifyFloatingHeader(
      screenType: OutletMonitoringScreen,
      expectedTitle: 'Outlet Monitoring',
      firstContentFinder: find.text('Jalur Outlet (Air Hasil)'),
    );

    provider.dispose();
  });

  testWidgets('AquaMonitorApp starts with animated SplashScreen and navigates to Dashboard after completion', (WidgetTester tester) async {
    final provider = SensorSimulationProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const AquaMonitorApp(),
      ),
    );

    // Initially on SplashScreen
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byType(MainNavigationShell), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SplashScreen),
        matching: find.byType(AppLogo),
      ),
      findsOneWidget,
    );

    // Mid-animation frame renders text & logo cleanly
    await tester.pump(const Duration(milliseconds: 1800));
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('AquaMonitor'), findsOneWidget);
    expect(find.text('IoT Water Treatment System'), findsOneWidget);

    // Complete remaining splash duration (2600ms) + hold (220ms) + fade transition (420ms)
    await tester.pump(const Duration(milliseconds: 1050));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SplashScreen), findsNothing);
    expect(find.byType(MainNavigationShell), findsOneWidget);
    expect(find.byType(DashboardScreen), findsOneWidget);

    provider.dispose();
  });
}
