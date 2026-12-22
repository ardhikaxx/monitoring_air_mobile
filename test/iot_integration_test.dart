import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:monitoring_air_mobile/models/device_model.dart';
import 'package:monitoring_air_mobile/models/sensor_reading_model.dart';
import 'package:monitoring_air_mobile/providers/sensor_simulation_provider.dart';
import 'package:monitoring_air_mobile/services/esp32_wifi_provisioning_service.dart';
import 'package:monitoring_air_mobile/services/firebase_iot_service.dart';
import 'package:monitoring_air_mobile/widgets/app_bar_header.dart';
import 'package:monitoring_air_mobile/widgets/esp32_wifi_sheet.dart';
import 'package:monitoring_air_mobile/widgets/sensor_mini_chart.dart';

class FakeIotBackendService implements IotBackendService {
  final _pumpCtrl = StreamController<PumpControlState>.broadcast();
  final _deviceCtrl = StreamController<Esp32DeviceState>.broadcast();
  final _sensorCtrl = StreamController<FirebaseSensorSnapshot>.broadcast();
  final _scanCtrl = StreamController<WifiScanState>.broadcast();
  final _wifiStatusCtrl = StreamController<WifiSwitchStatus>.broadcast();
  final _connectedCtrl = StreamController<bool>.broadcast();
  final _timeOffsetCtrl = StreamController<int>.broadcast();
  final _errorCtrl = StreamController<String>.broadcast();

  final List<Map<String, dynamic>> pumpCommands = [];
  final List<bool> uvCommands = [];
  bool failPumpWrites = false;
  bool failUvWrites = false;
  Completer<void>? pendingPumpWriteCompleter;
  int scanRequestCount = 0;
  int wifiResetCount = 0;
  FirebaseSensorSnapshot? latestSnapshotToFetch;
  final List<Map<String, String>> wifiConfigsSent = [];

  @override
  Stream<PumpControlState> get pumpControlsStream => _pumpCtrl.stream;

  @override
  Stream<Esp32DeviceState> get deviceStateStream => _deviceCtrl.stream;

  @override
  Stream<FirebaseSensorSnapshot> get sensorStream => _sensorCtrl.stream;

  @override
  Future<FirebaseSensorSnapshot?> fetchLatestSensorsOnce() async =>
      latestSnapshotToFetch;

  @override
  Future<void> setUvLampState({required bool isOn}) async {
    uvCommands.add(isOn);
    if (failUvWrites) {
      throw Exception('permission-denied');
    }
  }

  @override
  Future<void> requestWifiReset() async {
    wifiResetCount++;
  }

  @override
  Stream<WifiScanState> get wifiScanStream => _scanCtrl.stream;

  @override
  Stream<WifiSwitchStatus> get wifiSwitchStatusStream => _wifiStatusCtrl.stream;

  @override
  Stream<bool> get backendConnectedStream => _connectedCtrl.stream;

  @override
  Stream<int> get serverTimeOffsetStream => _timeOffsetCtrl.stream;

  @override
  Stream<String> get errorStream => _errorCtrl.stream;

  void emitBackendConnected(bool connected) {
    _connectedCtrl.add(connected);
  }

  void emitServerTimeOffset(int offsetMs) {
    _timeOffsetCtrl.add(offsetMs);
  }

  void emitPumps(bool p1, bool p2, {bool uv = false}) {
    _pumpCtrl.add(PumpControlState(pump1: p1, pump2: p2, uv: uv));
  }

  void emitSensors(FirebaseSensorSnapshot snapshot) {
    _sensorCtrl.add(snapshot);
  }

  void emitDevice(Esp32DeviceState state) {
    _deviceCtrl.add(state);
  }

  void emitWifiScan(List<WifiNetworkItem> networks) {
    _scanCtrl.add(
      WifiScanState(
        networks: networks,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  void emitWifiSwitchStatus(WifiSwitchStatus status) {
    _wifiStatusCtrl.add(status);
  }

  void emitError(String message) {
    _errorCtrl.add(message);
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<void> setPumpState({
    required int pumpNumber,
    required bool isOn,
  }) async {
    pumpCommands.add({'pump': pumpNumber, 'isOn': isOn});
    if (pendingPumpWriteCompleter != null) {
      await pendingPumpWriteCompleter!.future;
    }
    if (failPumpWrites) {
      throw Exception('network error');
    }
  }

  @override
  Future<void> requestWifiScan() async {
    scanRequestCount++;
  }

  @override
  Future<void> sendWifiConfig({
    required String ssid,
    required String password,
  }) async {
    wifiConfigsSent.add({'ssid': ssid, 'password': password});
  }

  @override
  void dispose() {
    _pumpCtrl.close();
    _deviceCtrl.close();
    _sensorCtrl.close();
    _scanCtrl.close();
    _wifiStatusCtrl.close();
    _connectedCtrl.close();
    _timeOffsetCtrl.close();
    _errorCtrl.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('SensorSimulationProvider syncs only Pompa 1 and Pompa 2 with IoT backend', () async {
    final fakeBackend = FakeIotBackendService();
    final provider = SensorSimulationProvider(iotService: fakeBackend);

    // Toggle Pompa Inlet (Pompa 1 / P16) OFF -> sends pump 1 command
    provider.setInletPump(false);
    expect(provider.isInletPumpOn, isFalse);
    expect(fakeBackend.pumpCommands.last, {'pump': 1, 'isOn': false});

    // Toggle Pompa Outlet (Pompa 2 / P17) OFF -> sends pump 2 command
    provider.setOutletPump(false);
    expect(provider.isOutletPumpOn, isFalse);
    expect(fakeBackend.pumpCommands.last, {'pump': 2, 'isOn': false});

    // Toggle UV Lamp -> must NOT send any command to ESP32 pump backend
    final countBeforeUv = fakeBackend.pumpCommands.length;
    provider.setUvLamp(false);
    expect(fakeBackend.pumpCommands.length, countBeforeUv);

    // Remote Firebase stream updates pump states
    fakeBackend.emitPumps(true, false);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.isInletPumpOn, isTrue);
    expect(provider.isOutletPumpOn, isFalse);

    // Remote device heartbeat updates ESP32 online status & Wi-Fi metadata
    fakeBackend.emitDevice(
      Esp32DeviceState(
        online: true,
        deviceId: 'ESP32-DOIT-POMPA',
        ssid: 'WifiRumah',
        ip: '192.168.1.88',
        rssi: -58,
        uptimeSec: 320,
        pump1Actual: true,
        pump2Actual: false,
        firmware: '2.0.0',
        lastSeenMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.isEsp32Online, isTrue);
    expect(provider.device.wifiSsid, 'WifiRumah');
    expect(provider.device.ipAddress, '192.168.1.88');

    // Wi-Fi scan & config via Firebase backend
    await provider.requestEsp32WifiScan();
    expect(fakeBackend.scanRequestCount, 1);
    expect(provider.isScanningWifi, isTrue);

    fakeBackend.emitWifiScan([
      const WifiNetworkItem(ssid: 'WifiKantor', rssi: -52, secure: true),
      const WifiNetworkItem(ssid: 'Tamu', rssi: -74, secure: false),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.isScanningWifi, isFalse);
    expect(provider.scannedWifiNetworks.length, 2);

    final sent = await provider.sendEsp32WifiConfig(
      ssid: 'WifiKantor',
      password: 'rahasia123',
    );
    expect(sent, isTrue);
    expect(fakeBackend.wifiConfigsSent.last, {
      'ssid': 'WifiKantor',
      'password': 'rahasia123',
    });

    provider.dispose();
  });

  test('Esp32WifiProvisioningService parses status, scans Wi-Fi, and posts credentials', () async {
    final mockClient = MockClient((request) async {
      if (request.url.path == '/api/status') {
        return http.Response(
          jsonEncode({
            'deviceId': 'ESP32-DOIT-POMPA',
            'firmware': '2.0.0',
            'mode': 'AP_SETUP',
            'apSsid': 'AquaMonitor-ESP32-Setup',
            'apIp': '192.168.4.1',
            'connected': false,
            'ssid': '',
            'ip': '0.0.0.0',
            'rssi': -100,
            'pump1': false,
            'pump2': false,
            'lastError': '',
          }),
          200,
        );
      }
      if (request.url.path == '/api/scan') {
        return http.Response(
          jsonEncode({
            'networks': [
              {'ssid': 'Indihome_2.4G', 'rssi': -49, 'secure': true},
              {'ssid': 'Hotspot_Free', 'rssi': -70, 'secure': false},
            ],
          }),
          200,
        );
      }
      if (request.url.path == '/api/wifi' && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['ssid'], 'Indihome_2.4G');
        expect(body['password'], 'pass1234');
        return http.Response(
          jsonEncode({'ok': true, 'message': 'Menghubungkan ke Indihome_2.4G...'}),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final service = Esp32WifiProvisioningService(client: mockClient);

    final status = await service.fetchStatus();
    expect(status.deviceId, 'ESP32-DOIT-POMPA');
    expect(status.mode, 'AP_SETUP');
    expect(status.connected, isFalse);

    final nets = await service.scanNearbyWifi();
    expect(nets.length, 2);
    expect(nets.first.ssid, 'Indihome_2.4G');
    expect(nets.first.secure, isTrue);

    final res = await service.configureWifi(
      ssid: 'Indihome_2.4G',
      password: 'pass1234',
    );
    expect(res.ok, isTrue);
    expect(res.message, contains('Indihome_2.4G'));

    service.dispose();
  });

  testWidgets('AppBarHeader Wi-Fi button opens Esp32WifiSheet and allows Firebase Wi-Fi configuration', (WidgetTester tester) async {
    final fakeBackend = FakeIotBackendService();
    final provider = SensorSimulationProvider(iotService: fakeBackend);

    // Emit online ESP32 state so sheet opens on Firebase Online tab
    fakeBackend.emitDevice(
      Esp32DeviceState(
        online: true,
        deviceId: 'ESP32-DOIT-POMPA',
        ssid: 'WifiAwal',
        ip: '192.168.1.25',
        rssi: -61,
        uptimeSec: 60,
        pump1Actual: false,
        pump2Actual: false,
        firmware: '2.0.0',
        lastSeenMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            appBar: AppBarHeader(title: 'Dashboard Monitoring'),
            body: SizedBox(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap Wi-Fi icon button in AppBarHeader
    await tester.tap(find.byIcon(Icons.wifi_rounded));
    await tester.pumpAndSettle();

    expect(find.byType(Esp32WifiSheet), findsOneWidget);
    expect(find.text('Pengaturan Wi-Fi ESP32'), findsOneWidget);

    // Tap scan Wi-Fi button
    await tester.tap(find.text('Scan Wi-Fi Sekitar via ESP32'));
    await tester.pump();
    expect(fakeBackend.scanRequestCount, 1);

    // Simulate ESP32 returning nearby Wi-Fi networks
    fakeBackend.emitWifiScan([
      const WifiNetworkItem(ssid: 'WifiBaru_IoT', rssi: -55, secure: true),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('WifiBaru_IoT'), findsOneWidget);
    await tester.tap(find.text('WifiBaru_IoT'));
    await tester.pumpAndSettle();

    // Enter password and submit
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password Wi-Fi'),
      'sandibaru99',
    );
    await tester.ensureVisible(
      find.text('Simpan & Hubungkan ESP32 ke Wi-Fi'),
    );
    await tester.tap(find.text('Simpan & Hubungkan ESP32 ke Wi-Fi'));
    await tester.pumpAndSettle();

    expect(fakeBackend.wifiConfigsSent.length, 1);
    expect(fakeBackend.wifiConfigsSent.last['ssid'], 'WifiBaru_IoT');
    expect(fakeBackend.wifiConfigsSent.last['password'], 'sandibaru99');

    provider.dispose();
  });

  test('Dummy inlet and outlet sensors remain active when ESP32 Firebase state is offline', () async {
    final fakeBackend = FakeIotBackendService();
    final provider = SensorSimulationProvider(iotService: fakeBackend);

    fakeBackend.emitDevice(
      const Esp32DeviceState(
        online: false,
        deviceId: 'ESP32-DOIT-POMPA',
        ssid: '',
        ip: '0.0.0.0',
        rssi: -100,
        uptimeSec: 0,
        pump1Actual: false,
        pump2Actual: false,
        firmware: '2.0.0',
        lastSeenMs: 0,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.isEsp32Online, isFalse);
    expect(provider.device.status, DeviceConnectionStatus.offline);

    // Refresh simulated sensor telemetry while ESP32 is offline
    await provider.refreshAllData();

    expect(provider.inletSensors.length, 4);
    expect(provider.outletSensors.length, 3);
    for (final sensor in provider.sensors) {
      expect(sensor.status, isNot(SensorStatus.offline));
      expect(sensor.currentValue, greaterThan(0.0));
    }

    provider.dispose();
  });

  test('Realtime Firebase sensor stream updates all sensors, statuses, flow, volume, and UV control', () async {
    final fakeBackend = FakeIotBackendService();
    final provider = SensorSimulationProvider(iotService: fakeBackend);

    // Toggle UV Lamp sends command to Firebase controls/uv
    provider.setUvLamp(false);
    expect(fakeBackend.uvCommands.last, isFalse);

    // Remote Firebase stream updates pump1, pump2, and uv
    fakeBackend.emitPumps(true, false, uv: true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.isInletPumpOn, isTrue);
    expect(provider.isOutletPumpOn, isFalse);
    expect(provider.isUvLampOn, isTrue);

    // Remote Firebase sensor snapshot with partial connected hardware
    // (only DS18B20 Inlet + Flow connected; other sensors not_detected)
    fakeBackend.emitSensors(
      FirebaseSensorSnapshot(
        inletTurbidity: 0.0,
        inletTurbidityVoltage: 0.05,
        inletPh: 0.0,
        inletPhVoltage: 0.04,
        inletTemperature: 29.4,
        inletFlowRate: 3.6,
        inletTotalVolume: 12.5,
        inletTurbidityStatus: 'not_detected',
        inletPhStatus: 'not_detected',
        inletTemperatureStatus: 'normal',
        inletFlowStatus: 'normal',
        outletTurbidity: 0.0,
        outletPh: 0.0,
        outletTemperature: 0.0,
        outletTurbidityStatus: 'not_detected',
        outletPhStatus: 'not_detected',
        outletTemperatureStatus: 'not_detected',
        lastUpdateMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.hasRealtimeSensorData, isTrue);
    expect(provider.getSensorById('SEN-IN-TEMP')?.currentValue, closeTo(29.4, 0.01));
    expect(provider.getSensorById('SEN-IN-TEMP')?.status, SensorStatus.normal);
    expect(provider.getSensorById('SEN-IN-TEMP')?.readings.length, 1);

    expect(provider.getSensorById('SEN-IN-FLOW')?.currentValue, closeTo(3.6, 0.01));
    expect(provider.device.flowRate, closeTo(3.6, 0.01));
    expect(provider.device.totalProcessedVolume, closeTo(12.5, 0.01));

    // Unconnected sensors must be marked offline with 0.0 (no fake values)
    expect(provider.getSensorById('SEN-IN-TURB')?.status, SensorStatus.offline);
    expect(provider.getSensorById('SEN-IN-TURB')?.currentValue, 0.0);
    expect(provider.getSensorById('SEN-IN-OUT-TEMP')?.status, SensorStatus.offline);

    // Water quality comparison safely avoids bogus reduction when turbidity is offline
    expect(provider.waterQualityComparison.isTurbidityValid, isFalse);
    expect(provider.waterQualityComparison.turbidityReductionPercent, 0.0);

    // Wi-Fi reset forwards to IoT backend
    final resetOk = await provider.requestEsp32WifiReset();
    expect(resetOk, isTrue);
    expect(fakeBackend.wifiResetCount, 1);

    provider.dispose();
  });

  test('Sensor /sensors 401 error persists across device heartbeats until real sensors arrive', () async {
    final fakeBackend = FakeIotBackendService();
    final provider = SensorSimulationProvider(iotService: fakeBackend);

    fakeBackend.emitError(
      'Akses node /sensors ditolak (permission-denied). Tambahkan izin "sensors" di Firebase Console > Realtime Database > Rules.',
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.firebaseError, contains('/sensors'));

    // Healthy /device heartbeat with sensorsHttpCode 401 must NOT erase the /sensors error
    fakeBackend.emitDevice(
      Esp32DeviceState(
        online: true,
        deviceId: 'ESP32-32S-DOIT-38PIN',
        ssid: 'BPN-BONDOWOSO',
        ip: '192.168.1.236',
        rssi: -65,
        uptimeSec: 120,
        pump1Actual: false,
        pump2Actual: false,
        uvActual: false,
        sensorsHttpCode: 401,
        firmware: '3.2.0',
        lastSeenMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.firebaseError, contains('401'));

    // Once real /sensors data arrives, error clears
    fakeBackend.emitSensors(
      FirebaseSensorSnapshot(
        inletTurbidity: 12.0,
        inletPh: 7.1,
        inletTemperature: 28.0,
        inletFlowRate: 2.5,
        inletTotalVolume: 5.0,
        inletTurbidityStatus: 'normal',
        inletPhStatus: 'normal',
        inletTemperatureStatus: 'normal',
        inletFlowStatus: 'normal',
        outletTurbidity: 2.0,
        outletPh: 7.2,
        outletTemperature: 27.8,
        outletTurbidityStatus: 'normal',
        outletPhStatus: 'normal',
        outletTemperatureStatus: 'normal',
        lastUpdateMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.firebaseError, isNull);

    provider.dispose();
  });

  testWidgets('SensorMiniChart renders cleanly with a single realtime reading', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SensorMiniChart(
            readings: [
              SensorReadingModel(
                timestamp: DateTime.now(),
                value: 28.5,
                status: SensorStatus.normal,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(SensorMiniChart), findsOneWidget);
    expect(find.text('Tren Pembacaan'), findsOneWidget);
  });

  test('Actuator sync tracks serverTimeOffset, in-flight guard, rollback, and fail-safe', () async {
    final fakeBackend = FakeIotBackendService();
    final provider = SensorSimulationProvider(iotService: fakeBackend);
    final notifications = <String>[];
    final notifSub = provider.notificationEvents.listen(notifications.add);

    // 1. Clock skew: phone is 60s ahead of Firebase server, so offset is -60000ms.
    final serverNow = DateTime.now().millisecondsSinceEpoch - 60000;
    fakeBackend.emitDevice(
      Esp32DeviceState(
        online: true,
        deviceId: 'ESP32-32S-DOIT-38PIN',
        ssid: 'BPN-BONDOWOSO',
        ip: '192.168.1.243',
        rssi: -61,
        uptimeSec: 100,
        pump1Actual: true,
        pump2Actual: true,
        uvActual: true,
        sseConnected: true,
        controlsReady: true,
        failSafeActive: false,
        freeHeap: 112000,
        firmware: '3.3.0',
        lastSeenMs: serverNow - 3000,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    // Before offset arrives, stale relative to skewed phone clock
    expect(provider.isEsp32Online, isFalse);

    // After serverTimeOffset arrives, ESP32 is accurately online!
    fakeBackend.emitServerTimeOffset(-60000);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.isEsp32Online, isTrue);
    expect(provider.inletPumpSyncState, ActuatorSyncState.synced);

    // 2. In-flight guard: toggle pump1 OFF while write is pending; stale echo (true) must not flicker back
    fakeBackend.pendingPumpWriteCompleter = Completer<void>();
    fakeBackend.emitBackendConnected(false);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    provider.setInletPump(false);
    expect(provider.isInletPumpOn, isFalse);
    expect(provider.inletPumpSyncState, ActuatorSyncState.waitingFirebase);

    fakeBackend.emitPumps(true, true, uv: true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.isInletPumpOn, isFalse); // guarded while in-flight

    fakeBackend.emitBackendConnected(true);
    fakeBackend.pendingPumpWriteCompleter!.complete();
    fakeBackend.pendingPumpWriteCompleter = null;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.inletPumpSyncState, ActuatorSyncState.waitingEsp32);

    // Once ESP32 confirms pump1Actual=false, sync state returns to synced
    fakeBackend.emitDevice(
      Esp32DeviceState(
        online: true,
        deviceId: 'ESP32-32S-DOIT-38PIN',
        ssid: 'BPN-BONDOWOSO',
        ip: '192.168.1.243',
        rssi: -61,
        uptimeSec: 102,
        pump1Actual: false,
        pump2Actual: true,
        uvActual: true,
        sseConnected: true,
        controlsReady: true,
        failSafeActive: false,
        freeHeap: 112000,
        firmware: '3.3.0',
        lastSeenMs: serverNow - 1000,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.inletPumpSyncState, ActuatorSyncState.synced);

    // 3. Rollback on Firebase write failure for UV lamp
    fakeBackend.failUvWrites = true;
    provider.setUvLamp(false);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(provider.isUvLampOn, isTrue); // rolled back!
    expect(provider.controlError, contains('Lampu UV'));
    expect(notifications.any((m) => m.contains('Gagal mengirim perintah Lampu UV')), isTrue);

    // 4. Fail-safe state surfaces explicitly on provider
    fakeBackend.emitDevice(
      Esp32DeviceState(
        online: true,
        deviceId: 'ESP32-32S-DOIT-38PIN',
        ssid: 'BPN-BONDOWOSO',
        ip: '192.168.1.243',
        rssi: -61,
        uptimeSec: 110,
        pump1Actual: false,
        pump2Actual: false,
        uvActual: false,
        sseConnected: false,
        controlsReady: true,
        failSafeActive: true,
        firmware: '3.3.0',
        lastSeenMs: serverNow,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(provider.isFailSafeActive, isTrue);
    expect(provider.outletPumpSyncState, ActuatorSyncState.failSafe);

    await notifSub.cancel();
    provider.dispose();
  });
}
