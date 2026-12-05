import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../data/mock_data.dart';
import '../models/activity_model.dart';
import '../models/device_model.dart';
import '../models/sensor_model.dart';
import '../models/sensor_reading_model.dart';
import '../models/sensor_test_result_model.dart';
import '../models/water_quality_model.dart';
import '../services/firebase_iot_service.dart';
import '../services/simulation_service.dart';
import '../services/storage_service.dart';

class SensorSimulationProvider with ChangeNotifier {
  final SimulationService _simulationService = SimulationService();
  final IotBackendService? iotService;
  final List<StreamSubscription<dynamic>> _iotSubscriptions = [];

  late DeviceModel _device;
  late List<SensorModel> _sensors;
  late List<ActivityModel> _activities;
  late List<SensorTestResultModel> _testHistory;

  bool _isMonitoring = true;
  int _updateInterval = 4; // seconds (3 to 5s)
  bool _isInletPumpOn = true;
  bool _isOutletPumpOn = true;
  bool _pumpStateDirty = false;
  bool _isUvLampOn = true;
  bool _uvLampStateDirty = false;
  Timer? _simulationTimer;

  // Real ESP32 / Firebase IoT state
  Esp32DeviceState? _esp32DeviceState;
  String? _firebaseError;
  List<WifiNetworkItem> _scannedWifiNetworks = const [];
  bool _isScanningWifi = false;
  WifiSwitchStatus? _wifiSwitchStatus;

  // Stream/callback for important notification events (SnackBar)
  final StreamController<String> _notificationStreamController =
      StreamController<String>.broadcast();
  Stream<String> get notificationEvents => _notificationStreamController.stream;

  SensorSimulationProvider({this.iotService}) {
    _initData();
    _loadSavedSettings();
    _initIotConnection();
    _startTimer();
  }

  void _initData() {
    _device = MockData.initialDevice;
    _sensors = MockData.initialSensors;
    _activities = MockData.initialActivities;
    _testHistory = MockData.initialTestHistory;
  }

  Future<void> _loadSavedSettings() async {
    _updateInterval = await StorageService.getUpdateInterval();
    final savedInletPump = await StorageService.getPumpState(isInlet: true);
    final savedOutletPump = await StorageService.getPumpState(isInlet: false);
    final savedUvLamp = await StorageService.getUvLampState();
    if (!_pumpStateDirty) {
      _isInletPumpOn = savedInletPump;
      _isOutletPumpOn = savedOutletPump;
    }
    if (!_uvLampStateDirty) {
      _isUvLampOn = savedUvLamp;
    }
    final thresholds = await StorageService.getCustomThresholds();
    updateSensorThreshold('SEN-IN-OUT-TURB', 0.0, thresholds['turbidityOutlet'] ?? 5.0);
    updateSensorThreshold('SEN-IN-OUT-PH', thresholds['phMin'] ?? 6.5, thresholds['phMax'] ?? 8.5);
    updateSensorThreshold('SEN-IN-PH', thresholds['phMin'] ?? 6.5, thresholds['phMax'] ?? 8.5);
    updateSensorThreshold('SEN-IN-FLOW', thresholds['flowMin'] ?? 15.0, thresholds['flowMax'] ?? 25.0);
    notifyListeners();
  }

  // Getters
  DeviceModel get device => _device;
  List<SensorModel> get sensors => _sensors;
  List<ActivityModel> get activities => _activities;
  List<SensorTestResultModel> get testHistory => _testHistory;
  bool get isMonitoring => _isMonitoring;
  int get updateInterval => _updateInterval;
  bool get isInletPumpOn => _isInletPumpOn;
  bool get isOutletPumpOn => _isOutletPumpOn;
  bool get isUvLampOn => _isUvLampOn;
  bool get hasIotBackend => iotService != null;
  Esp32DeviceState? get esp32DeviceState => _esp32DeviceState;
  bool get isEsp32Online =>
      _esp32DeviceState?.isFreshAt(DateTime.now().millisecondsSinceEpoch) ??
      false;
  String? get firebaseError => _firebaseError;
  List<WifiNetworkItem> get scannedWifiNetworks => _scannedWifiNetworks;
  bool get isScanningWifi => _isScanningWifi;
  WifiSwitchStatus? get wifiSwitchStatus => _wifiSwitchStatus;
  DemoScenario get currentScenario => _simulationService.activeScenario;

  void _initIotConnection() {
    final service = iotService;
    if (service == null) return;

    _iotSubscriptions.add(
      service.pumpControlsStream.listen((state) {
        final changed =
            _isInletPumpOn != state.pump1 || _isOutletPumpOn != state.pump2;
        _pumpStateDirty = true;
        _isInletPumpOn = state.pump1;
        _isOutletPumpOn = state.pump2;
        StorageService.savePumpState(isInlet: true, isOn: state.pump1);
        StorageService.savePumpState(isInlet: false, isOn: state.pump2);
        if (changed) {
          notifyListeners();
        }
      }),
    );

    _iotSubscriptions.add(
      service.deviceStateStream.listen((espState) {
        _esp32DeviceState = espState;
        _firebaseError = null;
        final online =
            espState.isFreshAt(DateTime.now().millisecondsSinceEpoch);
        _device = _device.copyWith(
          deviceId: espState.deviceId,
          status: online
              ? DeviceConnectionStatus.online
              : DeviceConnectionStatus.offline,
          ipAddress: espState.ip,
          wifiSsid: espState.ssid,
          wifiRssi: espState.rssi,
          firmwareVersion: espState.firmware,
          uptime: Duration(seconds: espState.uptimeSec),
          lastSync: espState.lastSeenMs > 0
              ? DateTime.fromMillisecondsSinceEpoch(espState.lastSeenMs)
              : DateTime.now(),
        );
        notifyListeners();
      }),
    );

    _iotSubscriptions.add(
      service.wifiScanStream.listen((scanState) {
        _scannedWifiNetworks = scanState.networks;
        _isScanningWifi = false;
        notifyListeners();
      }),
    );

    _iotSubscriptions.add(
      service.wifiSwitchStatusStream.listen((status) {
        _wifiSwitchStatus = status;
        notifyListeners();
      }),
    );

    _iotSubscriptions.add(
      service.errorStream.listen((errMsg) {
        _firebaseError = errMsg;
        _isScanningWifi = false;
        notifyListeners();
      }),
    );

    service.initialize();
  }

  Future<void> requestEsp32WifiScan() async {
    final service = iotService;
    if (service == null) return;
    _isScanningWifi = true;
    _firebaseError = null;
    notifyListeners();
    try {
      await service.requestWifiScan();
    } catch (e) {
      _isScanningWifi = false;
      _firebaseError = e.toString();
      notifyListeners();
    }
  }

  Future<bool> sendEsp32WifiConfig({
    required String ssid,
    required String password,
  }) async {
    final service = iotService;
    if (service == null) return false;
    _firebaseError = null;
    try {
      await service.sendWifiConfig(ssid: ssid, password: password);
      _addActivity(
        title: 'Kirim Konfigurasi Wi-Fi ESP32',
        description: 'Mengirim target Wi-Fi "$ssid" ke ESP32 melalui Firebase.',
        type: ActivityType.info,
      );
      notifyListeners();
      return true;
    } catch (e) {
      _firebaseError = e.toString();
      notifyListeners();
      return false;
    }
  }

  List<SensorModel> get inletSensors =>
      _sensors.where((s) => s.location == SensorLocation.inlet).toList();

  List<SensorModel> get outletSensors =>
      _sensors.where((s) => s.location == SensorLocation.outlet).toList();

  int get totalSensorsCount => _sensors.length; // 7

  int get normalSensorsCount =>
      _sensors.where((s) => s.status == SensorStatus.normal).length;

  int get warningSensorsCount =>
      _sensors.where((s) => s.status == SensorStatus.warning).length;

  int get errorOrOfflineSensorsCount => _sensors
      .where((s) => s.status == SensorStatus.critical || s.status == SensorStatus.offline)
      .length;

  int get unreadActivitiesCount =>
      _activities.where((a) => !a.isRead).length;

  WaterQualityComparison get waterQualityComparison {
    final turbIn = _getSensorValue(SensorType.turbidityInlet, fallback: 85.0);
    final turbOut = _getSensorValue(SensorType.turbidityOutlet, fallback: 3.0);
    final phIn = _getSensorValue(SensorType.phInlet, fallback: 6.3);
    final phOut = _getSensorValue(SensorType.phOutlet, fallback: 7.0);
    final tempIn = _getSensorValue(SensorType.temperatureInlet, fallback: 27.0);
    final tempOut = _getSensorValue(SensorType.temperatureOutlet, fallback: 28.0);
    final flow = _getSensorValue(SensorType.flowRateInlet, fallback: 20.0);

    return WaterQualityComparison(
      turbidityInlet: turbIn,
      turbidityOutlet: turbOut,
      phInlet: phIn,
      phOutlet: phOut,
      tempInlet: tempIn,
      tempOutlet: tempOut,
      flowRate: flow,
    );
  }

  double _getSensorValue(SensorType type, {required double fallback}) {
    try {
      return _sensors.firstWhere((s) => s.type == type).currentValue;
    } catch (_) {
      return fallback;
    }
  }

  SensorModel? getSensorById(String id) {
    try {
      return _sensors.firstWhere((s) => s.id == id);
    } catch (_) {
      return null;
    }
  }

  // Timer simulation
  void _startTimer() {
    _simulationTimer?.cancel();
    if (!_isMonitoring) return;

    _simulationTimer = Timer.periodic(Duration(seconds: _updateInterval), (timer) {
      _tickSimulation();
    });
  }

  void _tickSimulation() {
    if (!_isMonitoring) return;

    // Track previous status to detect critical transitions for alerts
    final prevCriticalCount = errorOrOfflineSensorsCount;

    _sensors = _simulationService.updateSensors(
      currentSensors: _sensors,
      deviceStatus: _device.status,
    );

    final flowRate = _getSensorValue(SensorType.flowRateInlet, fallback: 20.0);
    _device = _device.copyWith(
      uptime: _device.uptime + Duration(seconds: _updateInterval),
      lastSync: DateTime.now(),
      flowRate: flowRate,
      totalProcessedVolume: _device.totalProcessedVolume +
          ((flowRate / 3600) * _updateInterval),
    );

    // Trigger alert only when status worsens
    if (errorOrOfflineSensorsCount > prevCriticalCount && _device.status != DeviceConnectionStatus.offline) {
      _emitNotification('Perhatian: Terdapat sensor yang membutuhkan tindakan!');
    }

    notifyListeners();
  }

  void startMonitoring() {
    _isMonitoring = true;
    _startTimer();
    _addActivity(
      title: 'Monitoring Dimulai',
      description: 'Telemetri otomatis sensor aktif dengan interval $_updateInterval detik.',
      type: ActivityType.info,
    );
    _emitNotification('Monitoring telemetri otomatis dimulai.');
    notifyListeners();
  }

  void pauseMonitoring() {
    _isMonitoring = false;
    _simulationTimer?.cancel();
    _addActivity(
      title: 'Monitoring Dijeda',
      description: 'Pembaruan otomatis dinonaktifkan. Pengecekan manual tetap berfungsi.',
      type: ActivityType.warning,
    );
    _emitNotification('Monitoring dijeda. Pengecekan manual tetap aktif.');
    notifyListeners();
  }

  void toggleMonitoring() {
    if (_isMonitoring) {
      pauseMonitoring();
    } else {
      startMonitoring();
    }
  }

  void setUpdateInterval(int seconds) {
    _updateInterval = seconds;
    StorageService.saveUpdateInterval(seconds);
    _startTimer();
    notifyListeners();
  }

  /// Updates the ON/OFF state of the inlet water pump.
  void setInletPump(bool isOn) {
    _setPumpState(isInlet: true, isOn: isOn);
  }

  /// Updates the ON/OFF state of the outlet water pump.
  void setOutletPump(bool isOn) {
    _setPumpState(isInlet: false, isOn: isOn);
  }

  void _setPumpState({required bool isInlet, required bool isOn}) {
    final current = isInlet ? _isInletPumpOn : _isOutletPumpOn;
    if (current == isOn) return;

    _pumpStateDirty = true;
    if (isInlet) {
      _isInletPumpOn = isOn;
    } else {
      _isOutletPumpOn = isOn;
    }

    StorageService.savePumpState(isInlet: isInlet, isOn: isOn);

    if (iotService != null) {
      iotService!
          .setPumpState(pumpNumber: isInlet ? 1 : 2, isOn: isOn)
          .catchError((Object err) {
        _firebaseError = err.toString();
        _emitNotification('Gagal mengirim perintah pompa ke Firebase.');
        notifyListeners();
      });
    }

    final pumpName = isInlet ? 'Pompa Inlet' : 'Pompa Outlet';
    final statusLabel = isOn ? 'dinyalakan (ON)' : 'dimatikan (OFF)';
    _addActivity(
      title: '$pumpName ${isOn ? 'Aktif' : 'Nonaktif'}',
      description: '$pumpName telah $statusLabel melalui kontrol dashboard.',
      type: isOn ? ActivityType.success : ActivityType.warning,
    );
    _emitNotification('$pumpName $statusLabel.');
    notifyListeners();
  }

  /// Updates the ON/OFF state of the UV disinfection lamp.
  void setUvLamp(bool isOn) {
    if (_isUvLampOn == isOn) return;

    _uvLampStateDirty = true;
    _isUvLampOn = isOn;

    StorageService.saveUvLampState(isOn: isOn);

    final statusLabel = isOn ? 'dinyalakan (ON)' : 'dimatikan (OFF)';
    _addActivity(
      title: 'Lampu UV ${isOn ? 'Aktif' : 'Nonaktif'}',
      description: 'Lampu UV disinfeksi telah $statusLabel melalui kontrol dashboard.',
      type: isOn ? ActivityType.success : ActivityType.warning,
    );
    _emitNotification('Lampu UV $statusLabel.');
    notifyListeners();
  }

  // Device status simulation
  void setDeviceStatus(DeviceConnectionStatus status) {
    final prevStatus = _device.status;
    _device = _device.copyWith(status: status);

    if (status == DeviceConnectionStatus.offline) {
      _simulationService.setScenario(DemoScenario.esp32Disconnected);
      _addActivity(
        title: 'ESP32 Terputus (Offline)',
        description: 'Koneksi telemetri modul ESP32 terputus. Sensor tidak dapat berkomunikasi.',
        type: ActivityType.critical,
      );
      _emitNotification('Peringatan Kritis: ESP32 Controller Terputus!');
    } else if (status == DeviceConnectionStatus.unstable) {
      _addActivity(
        title: 'Koneksi ESP32 Tidak Stabil',
        description: 'Sinyal telemetri Wi-Fi berfluktuasi (-88 dBm).',
        type: ActivityType.warning,
      );
      _emitNotification('Peringatan: Koneksi Wi-Fi ESP32 tidak stabil.');
    } else {
      _simulationService.setScenario(DemoScenario.normal);
      _addActivity(
        title: 'ESP32 Kembali Online',
        description: 'Komunikasi telemetri modul ESP32 kembali normal.',
        type: ActivityType.success,
      );
      if (prevStatus == DeviceConnectionStatus.offline) {
        _emitNotification('ESP32 Controller kembali Online.');
      }
    }
    _tickSimulation();
    notifyListeners();
  }

  // Check single sensor
  Future<Map<String, dynamic>> checkSensor(String sensorId) async {
    final sensor = getSensorById(sensorId);
    if (sensor == null) {
      return {'status': 'Error', 'result': 'Sensor tidak ditemukan'};
    }
    final result = await _simulationService.checkSensor(sensor);

    _addActivity(
      title: 'Pemeriksaan Sensor: ${sensor.name}',
      description: 'Hasil: ${result['result']}. Latensi: ${result['latency']}, Tegangan: ${result['voltage']}.',
      type: result['result'] == 'Passed' ? ActivityType.success : ActivityType.critical,
      sensorId: sensorId,
    );

    notifyListeners();
    return result;
  }

  // Test single sensor with step callback
  Future<SensorTestResultModel> testSensor(
    String sensorId,
    Function(String step, double progress) onProgress,
  ) async {
    final sensor = getSensorById(sensorId);
    if (sensor == null) {
      throw Exception('Sensor tidak ditemukan');
    }

    final testResult = await _simulationService.testSensor(
      sensor: sensor,
      onProgress: onProgress,
    );

    final index = _sensors.indexWhere((s) => s.id == sensorId);
    if (index != -1) {
      _sensors[index] = _sensors[index].copyWith(
        lastTested: testResult.timestamp,
        lastTestResult: testResult.status.label,
      );
    }

    _testHistory.insert(0, testResult);

    _addActivity(
      title: 'Uji Sensor Selesai: ${sensor.name}',
      description: 'Hasil: ${testResult.status.label}. ${testResult.notes}',
      type: testResult.status == TestStatus.passed
          ? ActivityType.success
          : testResult.status == TestStatus.warning
              ? ActivityType.warning
              : ActivityType.critical,
      sensorId: sensorId,
    );

    notifyListeners();
    return testResult;
  }

  // Test all 7 sensors sequentially
  Future<List<SensorTestResultModel>> testAllSensors(
    Function(int currentIndex, String sensorName, double progress) onProgress,
  ) async {
    final List<SensorTestResultModel> results = [];
    final total = _sensors.length;

    for (int i = 0; i < total; i++) {
      final sensor = _sensors[i];
      onProgress(i, sensor.name, (i / total));

      final testResult = await _simulationService.testSensor(
        sensor: sensor,
        onProgress: (step, prog) {},
      );

      results.add(testResult);

      final idx = _sensors.indexWhere((s) => s.id == sensor.id);
      if (idx != -1) {
        _sensors[idx] = _sensors[idx].copyWith(
          lastTested: testResult.timestamp,
          lastTestResult: testResult.status.label,
        );
      }
    }

    _testHistory.insertAll(0, results);

    final passed = results.where((r) => r.status == TestStatus.passed).length;
    final failed = results.where((r) => r.status == TestStatus.failed).length;

    _addActivity(
      title: 'Pengujian Semua Sensor Selesai',
      description: 'Hasil 7 sensor: $passed Passed, $failed Failed.',
      type: failed > 0 ? ActivityType.warning : ActivityType.success,
    );

    _emitNotification('Pengujian 7 sensor selesai: $passed Lolos, $failed Gagal.');
    notifyListeners();
    return results;
  }

  // Refresh single sensor
  Future<void> refreshSensor(String sensorId) async {
    await Future.delayed(const Duration(milliseconds: 500));
    final index = _sensors.indexWhere((s) => s.id == sensorId);
    if (index != -1) {
      final sensor = _sensors[index];
      final updatedList = _simulationService.updateSensors(
        currentSensors: [sensor],
        deviceStatus: _device.status,
      );
      _sensors[index] = updatedList.first;
      notifyListeners();
    }
  }

  // Refresh all data
  Future<void> refreshAllData() async {
    await Future.delayed(const Duration(milliseconds: 600));
    _tickSimulation();
    _addActivity(
      title: 'Pembaruan Data Sensor',
      description: 'Seluruh pembacaan 7 sensor berhasil diperbarui.',
      type: ActivityType.info,
    );
    _emitNotification('Data seluruh sensor berhasil diperbarui.');
    notifyListeners();
  }

  // Apply Demonstration Scenario
  void applyScenario(DemoScenario scenario) {
    _simulationService.setScenario(scenario);

    if (scenario == DemoScenario.esp32Disconnected) {
      _device = _device.copyWith(status: DeviceConnectionStatus.offline);
    } else {
      if (_device.status == DeviceConnectionStatus.offline) {
        _device = _device.copyWith(status: DeviceConnectionStatus.online);
      }
    }

    _tickSimulation();

    _addActivity(
      title: 'Skenario: ${scenario.title}',
      description: scenario.description,
      type: scenario == DemoScenario.normal ? ActivityType.info : ActivityType.warning,
    );

    _emitNotification('Skenario simulasi aktif: ${scenario.title}');
    notifyListeners();
  }

  void resetScenario() {
    applyScenario(DemoScenario.normal);
  }

  // Reset simulation to baseline
  void resetSimulation() {
    _initData();
    _simulationService.setScenario(DemoScenario.normal);
    _isMonitoring = true;
    _isInletPumpOn = true;
    _isOutletPumpOn = true;
    _pumpStateDirty = true;
    _isUvLampOn = true;
    _uvLampStateDirty = true;
    StorageService.savePumpState(isInlet: true, isOn: true);
    StorageService.savePumpState(isInlet: false, isOn: true);
    StorageService.saveUvLampState(isOn: true);
    _startTimer();
    _addActivity(
      title: 'Simulasi Direset',
      description: 'Nilai dan status seluruh sensor dikembalikan ke konfigurasi awal.',
      type: ActivityType.info,
    );
    _emitNotification('Simulasi berhasil dikembalikan ke kondisi default.');
    notifyListeners();
  }

  // Threshold update
  void updateSensorThreshold(String sensorId, double min, double max) {
    final index = _sensors.indexWhere((s) => s.id == sensorId);
    if (index != -1) {
      _sensors[index] = _sensors[index].copyWith(
        minThreshold: min,
        maxThreshold: max,
      );
      _tickSimulation();
      notifyListeners();
    }
  }

  // Activities management
  void _addActivity({
    required String title,
    required String description,
    required ActivityType type,
    String? sensorId,
  }) {
    _activities.insert(
      0,
      ActivityModel(
        id: 'ACT-${DateTime.now().millisecondsSinceEpoch % 10000}',
        title: title,
        description: description,
        sensorId: sensorId,
        timestamp: DateTime.now(),
        type: type,
        isRead: false,
      ),
    );
    if (_activities.length > 25) {
      _activities.removeLast();
    }
  }

  void markActivityRead(String id) {
    final index = _activities.indexWhere((a) => a.id == id);
    if (index != -1) {
      _activities[index] = _activities[index].copyWith(isRead: true);
      notifyListeners();
    }
  }

  void markAllActivitiesRead() {
    _activities = _activities.map((a) => a.copyWith(isRead: true)).toList();
    notifyListeners();
  }

  void clearActivities() {
    _activities.clear();
    notifyListeners();
  }

  void _emitNotification(String message) {
    if (!_notificationStreamController.isClosed) {
      _notificationStreamController.add(message);
    }
  }

  @override
  void dispose() {
    _simulationTimer?.cancel();
    for (final sub in _iotSubscriptions) {
      sub.cancel();
    }
    _iotSubscriptions.clear();
    iotService?.dispose();
    _notificationStreamController.close();
    super.dispose();
  }
}
