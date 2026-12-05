import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

class PumpControlState {
  final bool pump1;
  final bool pump2;

  const PumpControlState({
    required this.pump1,
    required this.pump2,
  });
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
    required this.firmware,
    required this.lastSeenMs,
  });

  bool isFreshAt(int nowMs, {int maxStaleMs = 20000}) {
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
  Stream<WifiScanState> get wifiScanStream;
  Stream<WifiSwitchStatus> get wifiSwitchStatusStream;
  Stream<String> get errorStream;

  Future<void> initialize();
  Future<void> setPumpState({required int pumpNumber, required bool isOn});
  Future<void> requestWifiScan();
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
  final _scanCtrl = StreamController<WifiScanState>.broadcast();
  final _wifiStatusCtrl = StreamController<WifiSwitchStatus>.broadcast();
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
  Stream<WifiScanState> get wifiScanStream => _scanCtrl.stream;

  @override
  Stream<WifiSwitchStatus> get wifiSwitchStatusStream => _wifiStatusCtrl.stream;

  @override
  Stream<String> get errorStream => _errorCtrl.stream;

  @override
  Future<void> initialize() async {
    if (_initialized || _disposed) return;
    _initialized = true;

    _subscriptions.add(
      _db.ref('controls').onValue.listen(
        (event) {
          final val = event.snapshot.value;
          if (val is Map) {
            final p1 = val['pump1'] == true;
            final p2 = val['pump2'] == true;
            if (!_pumpCtrl.isClosed) {
              _pumpCtrl.add(PumpControlState(pump1: p1, pump2: p2));
            }
          }
        },
        onError: (Object err) => _emitError(err),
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
            _deviceCtrl.add(
              Esp32DeviceState(
                online: statusStr == 'online',
                deviceId: (val['deviceId'] ?? 'ESP32-DOIT-POMPA').toString(),
                ssid: (val['ssid'] ?? '').toString(),
                ip: (val['ip'] ?? '0.0.0.0').toString(),
                rssi: (val['rssi'] is num) ? (val['rssi'] as num).toInt() : -100,
                uptimeSec: (val['uptimeSec'] is num)
                    ? (val['uptimeSec'] as num).toInt()
                    : 0,
                pump1Actual: val['pump1Actual'] == true,
                pump2Actual: val['pump2Actual'] == true,
                firmware: (val['firmware'] ?? '-').toString(),
                lastSeenMs: lastSeen,
              ),
            );
          }
        },
        onError: (Object err) => _emitError(err),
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
                state: (val['state'] ?? 'idle').toString(),
                targetSsid: (val['targetSsid'] ?? '').toString(),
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
  Future<void> setPumpState({required int pumpNumber, required bool isOn}) async {
    final key = pumpNumber == 1 ? 'pump1' : 'pump2';
    try {
      await _db.ref('controls/$key').set(isOn);
    } catch (e) {
      _emitError(e);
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

  void _emitError(Object err) {
    if (_errorCtrl.isClosed) return;
    final text = err.toString();
    if (text.contains('permission-denied') || text.contains('Permission denied')) {
      _errorCtrl.add(
        'Akses Firebase RTDB ditolak (permission-denied). Periksa Rules Firebase Realtime Database Anda.',
      );
    } else {
      _errorCtrl.add('Koneksi Firebase bermasalah: $text');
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
    _scanCtrl.close();
    _wifiStatusCtrl.close();
    _errorCtrl.close();
  }
}
