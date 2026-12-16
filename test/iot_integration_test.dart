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

class FakeIotBackendService implements IotBackendService {
  final _pumpCtrl = StreamController<PumpControlState>.broadcast();
  final _deviceCtrl = StreamController<Esp32DeviceState>.broadcast();
  final _scanCtrl = StreamController<WifiScanState>.broadcast();
  final _wifiStatusCtrl = StreamController<WifiSwitchStatus>.broadcast();
  final _errorCtrl = StreamController<String>.broadcast();

  final List<Map<String, dynamic>> pumpCommands = [];
  int scanRequestCount = 0;
  final List<Map<String, String>> wifiConfigsSent = [];

  @override
  Stream<PumpControlState> get pumpControlsStream => _pumpCtrl.stream;

  @override
  Stream<Esp32DeviceState> get deviceStateStream => _deviceCtrl.stream;

  @override
  Stream<WifiScanState> get wifiScanStream => _scanCtrl.stream;

  @override
  Stream<WifiSwitchStatus> get wifiSwitchStatusStream => _wifiStatusCtrl.stream;

  @override
  Stream<String> get errorStream => _errorCtrl.stream;

  void emitPumps(bool p1, bool p2) {
    _pumpCtrl.add(PumpControlState(pump1: p1, pump2: p2));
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

  @override
  Future<void> initialize() async {}

  @override
  Future<void> setPumpState({
    required int pumpNumber,
    required bool isOn,
  }) async {
    pumpCommands.add({'pump': pumpNumber, 'isOn': isOn});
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
    _scanCtrl.close();
    _wifiStatusCtrl.close();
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
}
