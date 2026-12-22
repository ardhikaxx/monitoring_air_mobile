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
  FirebaseSensorSnapshot? _latestSensorSnapshot;
  bool _hasRealtimeSensorData = false;
  bool _isBackendConnected = true;
  int _serverTimeOffsetMs = 0;
  String? _firebaseError;
  String? _sensorsError;
  String? _controlError;
  List<WifiNetworkItem> _scannedWifiNetworks = const [];
  bool _isScanningWifi = false;
  Timer? _wifiScanTimeoutTimer;
  Timer? _controlWatchdogTimer;
  WifiSwitchStatus? _wifiSwitchStatus;

  // Per-actuator command tracking (in-flight write, sequence, timestamp)
  final Map<String, bool> _actuatorInFlight = {
    'pump1': false,
    'pump2': false,
    'uv': false,
  };
  final Map<String, int> _actuatorCommandSeq = {
    'pump1': 0,
    'pump2': 0,
    'uv': 0,
  };
  final Map<String, int> _actuatorCommandAtMs = {
    'pump1': 0,
    'pump2': 0,
    'uv': 0,
  };
  final Map<String, bool> _actuatorTimedOut = {
    'pump1': false,
    'pump2': false,
    'uv': false,
  };

  static const int _controlAckTimeoutMs = 10000;
  static const int _sensorStaleMs = 15000;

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
    if (iotService == null) {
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
  bool get hasRealtimeSensorData => _hasRealtimeSensorData;
  bool get isBackendConnected => _isBackendConnected;
  int get serverNowMs => DateTime.now().millisecondsSinceEpoch + _serverTimeOffsetMs;
  bool get isSensorDataStale {
    if (!_hasRealtimeSensorData || _latestSensorSnapshot == null) return false;
    final lastMs = _latestSensorSnapshot!.lastUpdateMs;
    if (lastMs <= 0) return false;
    return (serverNowMs - lastMs) > _sensorStaleMs;
  }
  bool get isFailSafeActive => _esp32DeviceState?.failSafeActive ?? false;
  FirebaseSensorSnapshot? get latestSensorSnapshot => _latestSensorSnapshot;
  Esp32DeviceState? get esp32DeviceState => _esp32DeviceState;
  bool get isEsp32Online =>
      _esp32DeviceState?.isFreshAt(serverNowMs) ?? false;
  String? get controlError => _controlError;
  String? get firebaseError => _sensorsError ?? _controlError ?? _firebaseError;
  ActuatorSyncState get inletPumpSyncState =>
      _computeActuatorSyncState('pump1', _isInletPumpOn, _esp32DeviceState?.pump1Actual);
  ActuatorSyncState get outletPumpSyncState =>
      _computeActuatorSyncState('pump2', _isOutletPumpOn, _esp32DeviceState?.pump2Actual);
  ActuatorSyncState get uvLampSyncState =>
      _computeActuatorSyncState('uv', _isUvLampOn, _esp32DeviceState?.uvActual);
  List<WifiNetworkItem> get scannedWifiNetworks => _scannedWifiNetworks;
  bool get isScanningWifi => _isScanningWifi;
  WifiSwitchStatus? get wifiSwitchStatus => _wifiSwitchStatus;
  DemoScenario get currentScenario => _simulationService.activeScenario;

  ActuatorSyncState _computeActuatorSyncState(
    String key,
    bool desiredState,
    bool? actualState,
  ) {
    if (iotService == null) return ActuatorSyncState.synced;
    if (_actuatorInFlight[key] == true && !_isBackendConnected) {
      return ActuatorSyncState.waitingFirebase;
    }
    if (!isEsp32Online) {
      return _actuatorInFlight[key] == true
          ? ActuatorSyncState.waitingFirebase
          : ActuatorSyncState.espOffline;
    }
    if (isFailSafeActive && desiredState && actualState == false) {
      return ActuatorSyncState.failSafe;
    }
    if (actualState != null && actualState != desiredState) {
      if (_actuatorTimedOut[key] == true) {
        return ActuatorSyncState.espTimeout;
      }
      return ActuatorSyncState.waitingEsp32;
    }
    return ActuatorSyncState.synced;
  }

  void _initIotConnection() {
    final service = iotService;
    if (service == null) return;

    _iotSubscriptions.add(
      service.backendConnectedStream.listen((connected) {
        if (_isBackendConnected != connected) {
          _isBackendConnected = connected;
          notifyListeners();
        }
      }),
    );

    _iotSubscriptions.add(
      service.serverTimeOffsetStream.listen((offsetMs) {
        _serverTimeOffsetMs = offsetMs;
        if (_esp32DeviceState != null) {
          final online = _esp32DeviceState!.isFreshAt(serverNowMs);
          final targetStatus = online
              ? DeviceConnectionStatus.online
              : DeviceConnectionStatus.offline;
          if (_device.status != targetStatus) {
            _device = _device.copyWith(status: targetStatus);
          }
        }
        notifyListeners();
      }),
    );

    _iotSubscriptions.add(
      service.pumpControlsStream.listen((state) {
        bool changed = false;
        if (_actuatorInFlight['pump1'] != true && _isInletPumpOn != state.pump1) {
          _isInletPumpOn = state.pump1;
          changed = true;
        }
        if (_actuatorInFlight['pump2'] != true && _isOutletPumpOn != state.pump2) {
          _isOutletPumpOn = state.pump2;
          changed = true;
        }
        if (_actuatorInFlight['uv'] != true && _isUvLampOn != state.uv) {
          _isUvLampOn = state.uv;
          changed = true;
        }
        _pumpStateDirty = true;
        _uvLampStateDirty = true;
        StorageService.savePumpState(isInlet: true, isOn: _isInletPumpOn);
        StorageService.savePumpState(isInlet: false, isOn: _isOutletPumpOn);
        StorageService.saveUvLampState(isOn: _isUvLampOn);
        _reconcileActuatorWatchdog();
        if (changed) {
          notifyListeners();
        }
      }),
    );

    _iotSubscriptions.add(
      service.sensorStream.listen(_applyRealtimeSensorSnapshot),
    );

    _iotSubscriptions.add(
      service.deviceStateStream.listen((espState) {
        _esp32DeviceState = espState;
        _firebaseError = null;
        if (espState.sensorsHttpCode == 401) {
          _sensorsError =
              'ESP32 ditolak (HTTP 401) saat mengirim ke node /sensors. Tambahkan izin "sensors" di Firebase Console > Realtime Database > Rules.';
        } else if (espState.sensorsHttpCode >= 200 && espState.sensorsHttpCode < 300) {
          _sensorsError = null;
        }
        if (espState.pump1Actual == _isInletPumpOn) {
          _actuatorTimedOut['pump1'] = false;
        }
        if (espState.pump2Actual == _isOutletPumpOn) {
          _actuatorTimedOut['pump2'] = false;
        }
        if (espState.uvActual == _isUvLampOn) {
          _actuatorTimedOut['uv'] = false;
        }
        _reconcileActuatorWatchdog();

        final online = espState.isFreshAt(serverNowMs);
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
        _wifiScanTimeoutTimer?.cancel();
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
        if (errMsg.contains('/sensors') || errMsg.contains('"sensors"')) {
          _sensorsError = errMsg;
        } else if (errMsg.contains('/controls') || errMsg.contains('"controls"')) {
          _controlError = errMsg;
        } else {
          _firebaseError = errMsg;
        }
        _wifiScanTimeoutTimer?.cancel();
        _isScanningWifi = false;
        notifyListeners();
      }),
    );

    service.initialize();
  }

  void _applyRealtimeSensorSnapshot(FirebaseSensorSnapshot snapshot) {
    final isFirstRealtime = !_hasRealtimeSensorData;
    _hasRealtimeSensorData = true;
    _latestSensorSnapshot = snapshot;
    _sensorsError = null;
    _firebaseError = null;

    final updatedAt = snapshot.lastUpdateMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(snapshot.lastUpdateMs)
        : DateTime.now();

    _sensors = _sensors.map((sensor) {
      double value;
      String rawStatus;
      double? voltage;

      switch (sensor.type) {
        case SensorType.turbidityInlet:
          value = snapshot.inletTurbidity;
          rawStatus = snapshot.inletTurbidityStatus;
          voltage = snapshot.inletTurbidityVoltage;
          break;
        case SensorType.phInlet:
          value = snapshot.inletPh;
          rawStatus = snapshot.inletPhStatus;
          voltage = snapshot.inletPhVoltage;
          break;
        case SensorType.flowRateInlet:
          value = snapshot.inletFlowRate;
          rawStatus = snapshot.inletFlowStatus;
          break;
        case SensorType.temperatureInlet:
          value = snapshot.inletTemperature;
          rawStatus = snapshot.inletTemperatureStatus;
          break;
        case SensorType.turbidityOutlet:
          value = snapshot.outletTurbidity;
          rawStatus = snapshot.outletTurbidityStatus;
          voltage = snapshot.outletTurbidityVoltage;
          break;
        case SensorType.phOutlet:
          value = snapshot.outletPh;
          rawStatus = snapshot.outletPhStatus;
          voltage = snapshot.outletPhVoltage;
          break;
        case SensorType.temperatureOutlet:
          value = snapshot.outletTemperature;
          rawStatus = snapshot.outletTemperatureStatus;
          break;
      }

      final mappedStatus = _mapRealtimeStatus(
        rawStatus: rawStatus,
        type: sensor.type,
        value: value,
        minThreshold: sensor.minThreshold,
        maxThreshold: sensor.maxThreshold,
      );

      final healthText = _formatRealtimeHealth(
        rawStatus: rawStatus,
        status: mappedStatus,
        voltage: voltage,
      );

      final List<SensorReadingModel> updatedReadings = isFirstRealtime
          ? <SensorReadingModel>[]
          : List<SensorReadingModel>.from(sensor.readings);

      if (mappedStatus != SensorStatus.offline) {
        updatedReadings.add(
          SensorReadingModel(
            timestamp: updatedAt,
            value: value,
            status: mappedStatus,
          ),
        );
        if (updatedReadings.length > 60) {
          updatedReadings.removeAt(0);
        }
      }

      return sensor.copyWith(
        currentValue: mappedStatus == SensorStatus.offline ? 0.0 : value,
        lastUpdated: updatedAt,
        status: mappedStatus,
        healthStatus: healthText,
        readings: updatedReadings,
      );
    }).toList();

    _device = _device.copyWith(
      flowRate: snapshot.inletFlowRate,
      totalProcessedVolume: snapshot.inletTotalVolume,
      lastSync: updatedAt,
    );

    notifyListeners();
  }

  SensorStatus _mapRealtimeStatus({
    required String rawStatus,
    required SensorType type,
    required double value,
    required double minThreshold,
    required double maxThreshold,
  }) {
    final normalized = rawStatus.toLowerCase().trim();
    if (normalized != 'normal') {
      return SensorStatus.offline;
    }

    switch (type) {
      case SensorType.turbidityInlet:
        if (value > 120.0) return SensorStatus.critical;
        if (value > maxThreshold) return SensorStatus.warning;
        return SensorStatus.normal;
      case SensorType.turbidityOutlet:
        if (value > maxThreshold * 2.0) return SensorStatus.critical;
        if (value > maxThreshold) return SensorStatus.warning;
        return SensorStatus.normal;
      case SensorType.phInlet:
      case SensorType.phOutlet:
        if (value < minThreshold - 0.8 || value > maxThreshold + 0.8) {
          return SensorStatus.critical;
        }
        if (value < minThreshold || value > maxThreshold) {
          return SensorStatus.warning;
        }
        return SensorStatus.normal;
      case SensorType.flowRateInlet:
        // Flow 0 L/min saat pompa mati tetap dianggap normal (bukan error sensor)
        if (value > maxThreshold * 1.5) return SensorStatus.warning;
        return SensorStatus.normal;
      case SensorType.temperatureInlet:
      case SensorType.temperatureOutlet:
        if (value < 10.0 || value > 42.0) return SensorStatus.critical;
        if (value < minThreshold || value > maxThreshold) {
          return SensorStatus.warning;
        }
        return SensorStatus.normal;
    }
  }

  String _formatRealtimeHealth({
    required String rawStatus,
    required SensorStatus status,
    double? voltage,
  }) {
    final vInfo = (voltage != null && voltage > 0)
        ? ' • ${voltage.toStringAsFixed(2)}V'
        : '';
    switch (rawStatus.toLowerCase().trim()) {
      case 'normal':
        if (status == SensorStatus.critical) return 'Realtime ESP32 • Kritis$vInfo';
        if (status == SensorStatus.warning) return 'Realtime ESP32 • Peringatan$vInfo';
        return 'Realtime ESP32 • Normal$vInfo';
      case 'not_detected':
        return 'Sensor tidak terdeteksi pada ESP32$vInfo';
      case 'uncalibrated':
        return 'Belum dikalibrasi$vInfo';
      case 'invalid_data':
        return 'Pembacaan tidak valid$vInfo';
      default:
        return 'Menunggu data sensor ESP32...';
    }
  }

  Future<bool> requestEsp32WifiReset() async {
    final service = iotService;
    if (service == null) return false;
    _firebaseError = null;
    try {
      await service.requestWifiReset();
      _addActivity(
        title: 'Reset Wi-Fi ESP32',
        description: 'Perintah reset Wi-Fi ke hotspot FILTER-AIR-ESP32 dikirim ke ESP32.',
        type: ActivityType.warning,
      );
      notifyListeners();
      return true;
    } catch (e) {
      _firebaseError = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> requestEsp32WifiScan() async {
    final service = iotService;
    if (service == null) return;
    _wifiScanTimeoutTimer?.cancel();
    _isScanningWifi = true;
    _firebaseError = null;
    notifyListeners();
    try {
      await service.requestWifiScan();
      _wifiScanTimeoutTimer = Timer(const Duration(seconds: 20), () {
        if (_isScanningWifi) {
          _isScanningWifi = false;
          _firebaseError =
              'Scan Wi-Fi timeout. Pastikan ESP32 online dan terhubung ke Firebase.';
          notifyListeners();
        }
      });
    } catch (e) {
      _wifiScanTimeoutTimer?.cancel();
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
    final turbInSensor = _getSensorByType(SensorType.turbidityInlet);
    final turbOutSensor = _getSensorByType(SensorType.turbidityOutlet);
    final phInSensor = _getSensorByType(SensorType.phInlet);
    final phOutSensor = _getSensorByType(SensorType.phOutlet);
    final tempInSensor = _getSensorByType(SensorType.temperatureInlet);
    final tempOutSensor = _getSensorByType(SensorType.temperatureOutlet);
    final flowSensor = _getSensorByType(SensorType.flowRateInlet);

    final isTurbValid = turbInSensor != null &&
        turbOutSensor != null &&
        turbInSensor.status != SensorStatus.offline &&
        turbOutSensor.status != SensorStatus.offline &&
        turbInSensor.currentValue > 0;
    final isPhValid = phInSensor != null &&
        phOutSensor != null &&
        phInSensor.status != SensorStatus.offline &&
        phOutSensor.status != SensorStatus.offline;
    final isTempValid = tempInSensor != null &&
        tempOutSensor != null &&
        tempInSensor.status != SensorStatus.offline &&
        tempOutSensor.status != SensorStatus.offline;

    return WaterQualityComparison(
      turbidityInlet: turbInSensor?.currentValue ?? 0.0,
      turbidityOutlet: turbOutSensor?.currentValue ?? 0.0,
      phInlet: phInSensor?.currentValue ?? 0.0,
      phOutlet: phOutSensor?.currentValue ?? 0.0,
      tempInlet: tempInSensor?.currentValue ?? 0.0,
      tempOutlet: tempOutSensor?.currentValue ?? 0.0,
      flowRate: flowSensor?.currentValue ?? 0.0,
      isTurbidityValid: isTurbValid,
      isPhValid: isPhValid,
      isTempValid: isTempValid,
    );
  }

  SensorModel? _getSensorByType(SensorType type) {
    try {
      return _sensors.firstWhere((s) => s.type == type);
    } catch (_) {
      return null;
    }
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

  // Timer simulation + realtime ESP32 staleness watchdog
  void _startTimer() {
    _simulationTimer?.cancel();
    if (!_isMonitoring) return;

    _simulationTimer = Timer.periodic(Duration(seconds: _updateInterval), (timer) {
      _checkEsp32Staleness();
      _tickSimulation();
    });
  }

  void _checkEsp32Staleness() {
    if (_esp32DeviceState == null) return;
    final onlineNow = isEsp32Online;
    if (!onlineNow && _device.status == DeviceConnectionStatus.online) {
      _device = _device.copyWith(status: DeviceConnectionStatus.offline);
      notifyListeners();
    }
  }

  void _tickSimulation() {
    if (!_isMonitoring || _hasRealtimeSensorData) return;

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

  void _reconcileActuatorWatchdog() {
    if (iotService == null) {
      _controlWatchdogTimer?.cancel();
      _controlWatchdogTimer = null;
      return;
    }

    final esp = _esp32DeviceState;
    final online = isEsp32Online;
    bool hasPending = false;
    bool timedOutNow = false;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    final entries = <(String, bool, bool?)>[
      ('pump1', _isInletPumpOn, esp?.pump1Actual),
      ('pump2', _isOutletPumpOn, esp?.pump2Actual),
      ('uv', _isUvLampOn, esp?.uvActual),
    ];

    for (final (key, desired, actual) in entries) {
      final mismatch = online && actual != null && actual != desired;
      if (!mismatch) {
        _actuatorTimedOut[key] = false;
        continue;
      }
      final cmdAt = _actuatorCommandAtMs[key] ?? 0;
      if (cmdAt > 0 && (nowMs - cmdAt) >= _controlAckTimeoutMs) {
        if (_actuatorTimedOut[key] != true) {
          _actuatorTimedOut[key] = true;
          timedOutNow = true;
        }
      } else {
        hasPending = true;
      }
    }

    if (timedOutNow) {
      _emitNotification('ESP32 belum merespons perintah kontrol. Periksa koneksi ESP32.');
      notifyListeners();
    }

    if (hasPending) {
      _controlWatchdogTimer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => _reconcileActuatorWatchdog(),
      );
    } else {
      _controlWatchdogTimer?.cancel();
      _controlWatchdogTimer = null;
    }
  }

  void _setPumpState({required bool isInlet, required bool isOn}) {
    final current = isInlet ? _isInletPumpOn : _isOutletPumpOn;
    if (current == isOn) return;

    final key = isInlet ? 'pump1' : 'pump2';
    final previous = current;
    final seq = (_actuatorCommandSeq[key] ?? 0) + 1;
    _actuatorCommandSeq[key] = seq;
    _actuatorCommandAtMs[key] = DateTime.now().millisecondsSinceEpoch;
    _actuatorTimedOut[key] = false;
    _pumpStateDirty = true;

    if (isInlet) {
      _isInletPumpOn = isOn;
    } else {
      _isOutletPumpOn = isOn;
    }

    StorageService.savePumpState(isInlet: isInlet, isOn: isOn);

    final pumpName = isInlet ? 'Pompa Inlet' : 'Pompa Outlet';
    final statusLabel = isOn ? 'dinyalakan (ON)' : 'dimatikan (OFF)';

    if (iotService != null) {
      _actuatorInFlight[key] = true;
      _controlError = null;
      _reconcileActuatorWatchdog();
      iotService!
          .setPumpState(pumpNumber: isInlet ? 1 : 2, isOn: isOn)
          .then((_) {
        if (_actuatorCommandSeq[key] == seq) {
          _actuatorInFlight[key] = false;
          _controlError = null;
          _reconcileActuatorWatchdog();
          notifyListeners();
        }
      }).catchError((Object err) {
        if (_actuatorCommandSeq[key] == seq) {
          _actuatorInFlight[key] = false;
          _actuatorTimedOut[key] = false;
          if (isInlet) {
            _isInletPumpOn = previous;
          } else {
            _isOutletPumpOn = previous;
          }
          StorageService.savePumpState(isInlet: isInlet, isOn: previous);
          _controlError = 'Gagal mengirim perintah $pumpName ke Firebase.';
          _emitNotification(_controlError!);
          _reconcileActuatorWatchdog();
          notifyListeners();
        }
      });
    }

    _addActivity(
      title: '$pumpName ${isOn ? 'Aktif' : 'Nonaktif'}',
      description: '$pumpName telah $statusLabel melalui kontrol dashboard.',
      type: isOn ? ActivityType.success : ActivityType.warning,
    );
    if (iotService == null) {
      _emitNotification('$pumpName $statusLabel.');
    }
    notifyListeners();
  }

  /// Updates the ON/OFF state of the UV disinfection lamp.
  void setUvLamp(bool isOn) {
    if (_isUvLampOn == isOn) return;

    const key = 'uv';
    final previous = _isUvLampOn;
    final seq = (_actuatorCommandSeq[key] ?? 0) + 1;
    _actuatorCommandSeq[key] = seq;
    _actuatorCommandAtMs[key] = DateTime.now().millisecondsSinceEpoch;
    _actuatorTimedOut[key] = false;
    _uvLampStateDirty = true;
    _isUvLampOn = isOn;

    StorageService.saveUvLampState(isOn: isOn);
    final statusLabel = isOn ? 'dinyalakan (ON)' : 'dimatikan (OFF)';

    if (iotService != null) {
      _actuatorInFlight[key] = true;
      _controlError = null;
      _reconcileActuatorWatchdog();
      iotService!.setUvLampState(isOn: isOn).then((_) {
        if (_actuatorCommandSeq[key] == seq) {
          _actuatorInFlight[key] = false;
          _controlError = null;
          _reconcileActuatorWatchdog();
          notifyListeners();
        }
      }).catchError((Object err) {
        if (_actuatorCommandSeq[key] == seq) {
          _actuatorInFlight[key] = false;
          _actuatorTimedOut[key] = false;
          _isUvLampOn = previous;
          StorageService.saveUvLampState(isOn: previous);
          _controlError = 'Gagal mengirim perintah Lampu UV ke Firebase.';
          _emitNotification(_controlError!);
          _reconcileActuatorWatchdog();
          notifyListeners();
        }
      });
    }

    _addActivity(
      title: 'Lampu UV ${isOn ? 'Aktif' : 'Nonaktif'}',
      description: 'Lampu UV disinfeksi telah $statusLabel melalui kontrol dashboard.',
      type: isOn ? ActivityType.success : ActivityType.warning,
    );
    if (iotService == null) {
      _emitNotification('Lampu UV $statusLabel.');
    }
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
    if (iotService != null) {
      final snap = await iotService!.fetchLatestSensorsOnce();
      if (snap != null) {
        _applyRealtimeSensorSnapshot(snap);
        _emitNotification('Data sensor realtime Firebase diperbarui.');
        return;
      }
    }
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
    _wifiScanTimeoutTimer?.cancel();
    _controlWatchdogTimer?.cancel();
    for (final sub in _iotSubscriptions) {
      sub.cancel();
    }
    _iotSubscriptions.clear();
    iotService?.dispose();
    _notificationStreamController.close();
    super.dispose();
  }
}
