import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

class PumpControlState {
  final bool pump1;
  final bool pump2;
  final bool uv;

  const PumpControlState({
    required this.pump1,
    required this.pump2,
    this.uv = false,
  });
}

class FirebaseSensorSnapshot {
  final double inletTurbidity;
  final double inletTurbidityVoltage;
  final double inletPh;
  final double inletPhVoltage;
  final double inletTemperature;
  final double inletFlowRate;
  final double inletTotalVolume;
  final String inletTurbidityStatus;
  final String inletPhStatus;
  final String inletTemperatureStatus;
  final String inletFlowStatus;

  final double outletTurbidity;
  final double outletTurbidityVoltage;
  final double outletPh;
  final double outletPhVoltage;
  final double outletTemperature;
  final String outletTurbidityStatus;
  final String outletPhStatus;
  final String outletTemperatureStatus;
  final int lastUpdateMs;

  const FirebaseSensorSnapshot({
    required this.inletTurbidity,
    this.inletTurbidityVoltage = 0.0,
    required this.inletPh,
    this.inletPhVoltage = 0.0,
    required this.inletTemperature,
    required this.inletFlowRate,
    required this.inletTotalVolume,
    required this.inletTurbidityStatus,
    required this.inletPhStatus,
    required this.inletTemperatureStatus,
    required this.inletFlowStatus,
    required this.outletTurbidity,
    this.outletTurbidityVoltage = 0.0,
    required this.outletPh,
    this.outletPhVoltage = 0.0,
    required this.outletTemperature,
    required this.outletTurbidityStatus,
    required this.outletPhStatus,
    required this.outletTemperatureStatus,
    required this.lastUpdateMs,
  });

  factory FirebaseSensorSnapshot.fromMap(Map<dynamic, dynamic> map) {
    final inlet = map['inlet'] is Map ? map['inlet'] as Map : const {};
    final outlet = map['outlet'] is Map ? map['outlet'] as Map : const {};
    return FirebaseSensorSnapshot(
      inletTurbidity: (inlet['turbidity'] is num) ? (inlet['turbidity'] as num).toDouble() : 0.0,
      inletTurbidityVoltage: (inlet['turbidityVoltage'] is num) ? (inlet['turbidityVoltage'] as num).toDouble() : 0.0,
      inletPh: (inlet['ph'] is num) ? (inlet['ph'] as num).toDouble() : 0.0,
      inletPhVoltage: (inlet['phVoltage'] is num) ? (inlet['phVoltage'] as num).toDouble() : 0.0,
      inletTemperature: (inlet['temperature'] is num) ? (inlet['temperature'] as num).toDouble() : 0.0,
      inletFlowRate: (inlet['flowRate'] is num) ? (inlet['flowRate'] as num).toDouble() : 0.0,
      inletTotalVolume: (inlet['totalVolume'] is num) ? (inlet['totalVolume'] as num).toDouble() : 0.0,
      inletTurbidityStatus: (inlet['turbidityStatus'] ?? 'unavailable').toString(),
      inletPhStatus: (inlet['phStatus'] ?? 'unavailable').toString(),
      inletTemperatureStatus: (inlet['temperatureStatus'] ?? 'unavailable').toString(),
      inletFlowStatus: (inlet['flowStatus'] ?? 'unavailable').toString(),
      outletTurbidity: (outlet['turbidity'] is num) ? (outlet['turbidity'] as num).toDouble() : 0.0,
      outletTurbidityVoltage: (outlet['turbidityVoltage'] is num) ? (outlet['turbidityVoltage'] as num).toDouble() : 0.0,
      outletPh: (outlet['ph'] is num) ? (outlet['ph'] as num).toDouble() : 0.0,
      outletPhVoltage: (outlet['phVoltage'] is num) ? (outlet['phVoltage'] as num).toDouble() : 0.0,
      outletTemperature: (outlet['temperature'] is num) ? (outlet['temperature'] as num).toDouble() : 0.0,
      outletTurbidityStatus: (outlet['turbidityStatus'] ?? 'unavailable').toString(),
      outletPhStatus: (outlet['phStatus'] ?? 'unavailable').toString(),
      outletTemperatureStatus: (outlet['temperatureStatus'] ?? 'unavailable').toString(),
      lastUpdateMs: (map['lastUpdate'] is num) ? (map['lastUpdate'] as num).toInt() : 0,
    );
  }
}

enum ActuatorSyncState {
  synced,
  waitingFirebase,
  waitingEsp32,
  espTimeout,
  espOffline,
  failSafe,
}

class Esp32DeviceState {
  final bool online;
  final String deviceId;
  final String ssid;
  final String ip;
  final int rssi;
  final int uptimeSec;
  final bool pump1Actual;
  final bool pump2Actual;
  final bool uvActual;
  final int sensorsHttpCode;
  final bool? sseConnected;
  final bool controlsReady;
  final bool failSafeActive;
  final int freeHeap;
  final int lastControlAgeSec;
  final String firmware;
  final int lastSeenMs;

  const Esp32DeviceState({
    required this.online,
    required this.deviceId,
    required this.ssid,
    required this.ip,
    required this.rssi,
    required this.uptimeSec,
    required this.pump1Actual,
    required this.pump2Actual,
    this.uvActual = false,
    this.sensorsHttpCode = 0,
    this.sseConnected,
    this.controlsReady = true,
    this.failSafeActive = false,
    this.freeHeap = 0,
    this.lastControlAgeSec = 0,
    required this.firmware,
    required this.lastSeenMs,
  });

  bool isFreshAt(int nowMs, {int maxStaleMs = 25000}) {
    if (!online || lastSeenMs <= 0) return false;
    return (nowMs - lastSeenMs) <= maxStaleMs;
  }
}

class WifiNetworkItem {
  final String ssid;
  final int rssi;
  final bool secure;

  const WifiNetworkItem({
    required this.ssid,
    required this.rssi,
    required this.secure,
  });

  int get signalBars {
    if (rssi >= -55) return 4;
    if (rssi >= -67) return 3;
    if (rssi >= -78) return 2;
    return 1;
  }

  factory WifiNetworkItem.fromMap(Map<dynamic, dynamic> map) {
    return WifiNetworkItem(
      ssid: (map['ssid'] ?? '').toString(),
      rssi: (map['rssi'] is num) ? (map['rssi'] as num).toInt() : -100,
      secure: map['secure'] == true,
    );
  }
}

class WifiScanState {
  final List<WifiNetworkItem> networks;
  final int updatedAtMs;

  const WifiScanState({
    required this.networks,
    required this.updatedAtMs,
  });
}

class WifiSwitchStatus {
  final String state; // connecting | connected | failed_rollback | idle
  final String targetSsid;
  final String message;
  final int updatedAtMs;

  const WifiSwitchStatus({
    required this.state,
    required this.targetSsid,
    required this.message,
    required this.updatedAtMs,
  });
}

abstract class IotBackendService {
  Stream<PumpControlState> get pumpControlsStream;
  Stream<Esp32DeviceState> get deviceStateStream;
  Stream<FirebaseSensorSnapshot> get sensorStream => const Stream.empty();
  Stream<WifiScanState> get wifiScanStream;
  Stream<WifiSwitchStatus> get wifiSwitchStatusStream;
  Stream<bool> get backendConnectedStream => const Stream.empty();
  Stream<int> get serverTimeOffsetStream => const Stream.empty();
  Stream<String> get errorStream;

  Future<void> initialize();
  Future<FirebaseSensorSnapshot?> fetchLatestSensorsOnce() async => null;
  Future<void> setPumpState({required int pumpNumber, required bool isOn});
  Future<void> setUvLampState({required bool isOn}) async {}
  Future<void> requestWifiScan();
  Future<void> requestWifiReset() async {}
  Future<void> sendWifiConfig({required String ssid, required String password});
  void dispose();
}

class FirebaseIotService implements IotBackendService {
  static const String databaseUrl =
      'https://iot-penjernihan-default-rtdb.firebaseio.com';

  late final FirebaseDatabase _db;
  final List<StreamSubscription<DatabaseEvent>> _subscriptions = [];

  final _pumpCtrl = StreamController<PumpControlState>.broadcast();
  final _deviceCtrl = StreamController<Esp32DeviceState>.broadcast();
  final _sensorCtrl = StreamController<FirebaseSensorSnapshot>.broadcast();
  final _scanCtrl = StreamController<WifiScanState>.broadcast();
  final _wifiStatusCtrl = StreamController<WifiSwitchStatus>.broadcast();
  final _connectedCtrl = StreamController<bool>.broadcast();
  final _timeOffsetCtrl = StreamController<int>.broadcast();
  final _errorCtrl = StreamController<String>.broadcast();

  bool _initialized = false;
  bool _disposed = false;

  FirebaseIotService({FirebaseDatabase? database}) {
    _db = database ??
        FirebaseDatabase.instanceFor(
          app: Firebase.app(),
          databaseURL: databaseUrl,
        );
  }

  @override
  Stream<PumpControlState> get pumpControlsStream => _pumpCtrl.stream;

  @override
  Stream<Esp32DeviceState> get deviceStateStream => _deviceCtrl.stream;

  @override
  Stream<FirebaseSensorSnapshot> get sensorStream => _sensorCtrl.stream;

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

  @override
  Future<void> initialize() async {
    if (_initialized || _disposed) return;
    _initialized = true;

    _subscriptions.add(
      _db.ref('.info/connected').onValue.listen((event) {
        final connected = event.snapshot.value == true;
        if (!_connectedCtrl.isClosed) {
          _connectedCtrl.add(connected);
        }
      }),
    );

    _subscriptions.add(
      _db.ref('.info/serverTimeOffset').onValue.listen((event) {
        final val = event.snapshot.value;
        if (val is num && !_timeOffsetCtrl.isClosed) {
          _timeOffsetCtrl.add(val.toInt());
        }
      }),
    );

    _subscriptions.add(
      _db.ref('controls').onValue.listen(
        (event) {
          final val = event.snapshot.value;
          if (val is Map) {
            final p1 = val['pump1'] == true;
            final p2 = val['pump2'] == true;
            final uv = val['uv'] == true;
            if (!_pumpCtrl.isClosed) {
              _pumpCtrl.add(PumpControlState(pump1: p1, pump2: p2, uv: uv));
            }
          }
        },
        onError: (Object err) => _emitError(err, node: 'controls'),
      ),
    );

    _subscriptions.add(
      _db.ref('device').onValue.listen(
        (event) {
          final val = event.snapshot.value;
          if (val is Map && !_deviceCtrl.isClosed) {
            final lastSeen = (val['lastSeen'] is num)
                ? (val['lastSeen'] as num).toInt()
                : 0;
            final statusStr = (val['status'] ?? '').toString().toLowerCase();
            final actuators = val['actuators'] is Map ? val['actuators'] as Map : const {};
            final p1Actual = actuators.containsKey('pump1') ? actuators['pump1'] == true : val['pump1Actual'] == true;
            final p2Actual = actuators.containsKey('pump2') ? actuators['pump2'] == true : val['pump2Actual'] == true;
            final uvActual = actuators.containsKey('uv') ? actuators['uv'] == true : val['uvActual'] == true;
            _deviceCtrl.add(
              Esp32DeviceState(
                online: statusStr == 'online',
                deviceId: (val['deviceId'] ?? 'ESP32-32S-DOIT-38PIN').toString(),
                ssid: (val['ssid'] ?? '').toString(),
                ip: (val['ipAddress'] ?? val['ip'] ?? '0.0.0.0').toString(),
                rssi: (val['rssi'] is num) ? (val['rssi'] as num).toInt() : -100,
                uptimeSec: (val['uptimeSec'] is num)
                    ? (val['uptimeSec'] as num).toInt()
                    : 0,
                pump1Actual: p1Actual,
                pump2Actual: p2Actual,
                uvActual: uvActual,
                sensorsHttpCode: (val['sensorsHttpCode'] is num)
                    ? (val['sensorsHttpCode'] as num).toInt()
                    : 0,
                sseConnected: val.containsKey('sseConnected')
                    ? val['sseConnected'] == true
                    : null,
                controlsReady: val.containsKey('controlsReady')
                    ? val['controlsReady'] == true
                    : true,
                failSafeActive: val['failSafeActive'] == true,
                freeHeap: (val['freeHeap'] is num)
                    ? (val['freeHeap'] as num).toInt()
                    : 0,
                lastControlAgeSec: (val['lastControlAgeSec'] is num)
                    ? (val['lastControlAgeSec'] as num).toInt()
                    : 0,
                firmware: (val['firmwareVersion'] ?? val['firmware'] ?? '-').toString(),
                lastSeenMs: lastSeen,
              ),
            );
          }
        },
        onError: (Object err) => _emitError(err, node: 'device'),
      ),
    );

    _subscriptions.add(
      _db.ref('sensors').onValue.listen(
        (event) {
          final val = event.snapshot.value;
          if (val is Map && !_sensorCtrl.isClosed) {
            _sensorCtrl.add(FirebaseSensorSnapshot.fromMap(val));
          }
        },
        onError: (Object err) => _emitError(err, node: 'sensors'),
      ),
    );

    _subscriptions.add(
      _db.ref('wifiScan').onValue.listen(
        (event) {
          final val = event.snapshot.value;
          if (val is Map && !_scanCtrl.isClosed) {
            final rawNets = val['networks'];
            final List<WifiNetworkItem> items = [];
            if (rawNets is List) {
              for (final item in rawNets) {
                if (item is Map) {
                  final parsed = WifiNetworkItem.fromMap(item);
                  if (parsed.ssid.isNotEmpty) {
                    items.add(parsed);
                  }
                }
              }
            }
            final updatedAt = (val['updatedAt'] is num)
                ? (val['updatedAt'] as num).toInt()
                : 0;
            _scanCtrl.add(WifiScanState(networks: items, updatedAtMs: updatedAt));
          }
        },
        onError: (Object err) => _emitError(err),
      ),
    );

    _subscriptions.add(
      _db.ref('wifiStatus').onValue.listen(
        (event) {
          final val = event.snapshot.value;
          if (val is Map && !_wifiStatusCtrl.isClosed) {
            _wifiStatusCtrl.add(
              WifiSwitchStatus(
                state: (val['state'] ?? val['status'] ?? 'idle').toString(),
                targetSsid: (val['targetSsid'] ?? val['ssid'] ?? '').toString(),
                message: (val['message'] ?? '').toString(),
                updatedAtMs: (val['updatedAt'] is num)
                    ? (val['updatedAt'] as num).toInt()
                    : 0,
              ),
            );
          }
        },
        onError: (Object err) => _emitError(err),
      ),
    );
  }

  @override
  Future<FirebaseSensorSnapshot?> fetchLatestSensorsOnce() async {
    try {
      final snap = await _db.ref('sensors').get();
      final val = snap.value;
      if (val is Map) {
        final parsed = FirebaseSensorSnapshot.fromMap(val);
        if (!_sensorCtrl.isClosed) {
          _sensorCtrl.add(parsed);
        }
        return parsed;
      }
    } catch (e) {
      _emitError(e);
    }
    return null;
  }

  @override
  Future<void> setPumpState({required int pumpNumber, required bool isOn}) async {
    final key = pumpNumber == 1 ? 'pump1' : 'pump2';
    try {
      await _db.ref('controls/$key').set(isOn).timeout(const Duration(seconds: 8));
    } catch (e) {
      _emitError(e, node: 'controls');
      rethrow;
    }
  }

  @override
  Future<void> setUvLampState({required bool isOn}) async {
    try {
      await _db.ref('controls/uv').set(isOn).timeout(const Duration(seconds: 8));
    } catch (e) {
      _emitError(e, node: 'controls');
      rethrow;
    }
  }

  @override
  Future<void> requestWifiScan() async {
    try {
      await _db.ref('wifiConfig/scanRequest').set(true);
    } catch (e) {
      _emitError(e);
      rethrow;
    }
  }

  @override
  Future<void> requestWifiReset() async {
    try {
      await _db.ref('wifiConfig/resetRequest').set(true);
    } catch (e) {
      _emitError(e);
      rethrow;
    }
  }

  @override
  Future<void> sendWifiConfig({
    required String ssid,
    required String password,
  }) async {
    try {
      await _db.ref('wifiConfig').set({
        'ssid': ssid.trim(),
        'password': password,
        'updateId': DateTime.now().millisecondsSinceEpoch,
        'scanRequest': false,
      });
    } catch (e) {
      _emitError(e);
      rethrow;
    }
  }

  void _emitError(Object err, {String? node}) {
    if (_errorCtrl.isClosed) return;
    final text = err.toString();
    final nodeLabel = node != null ? 'node /$node' : 'Firebase RTDB';
    if (text.contains('permission-denied') || text.contains('Permission denied')) {
      _errorCtrl.add(
        'Akses $nodeLabel ditolak (permission-denied). Tambahkan izin "$node" di Firebase Console > Realtime Database > Rules.',
      );
    } else {
      _errorCtrl.add('Koneksi $nodeLabel bermasalah: $text');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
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
