import 'dart:convert';
import 'package:http/http.dart' as http;
import 'esp32_http_client.dart';
import 'firebase_iot_service.dart';

class Esp32LocalStatus {
  final String deviceId;
  final String firmware;
  final String mode;
  final String apSsid;
  final String apIp;
  final bool connected;
  final String ssid;
  final String ip;
  final int rssi;
  final bool pump1;
  final bool pump2;
  final bool uv;
  final bool firebaseOk;
  final int firebaseCode;
  final String lastError;

  const Esp32LocalStatus({
    required this.deviceId,
    required this.firmware,
    required this.mode,
    required this.apSsid,
    required this.apIp,
    required this.connected,
    required this.ssid,
    required this.ip,
    required this.rssi,
    required this.pump1,
    required this.pump2,
    this.uv = false,
    this.firebaseOk = false,
    this.firebaseCode = 0,
    required this.lastError,
  });

  factory Esp32LocalStatus.fromJson(Map<String, dynamic> json) {
    return Esp32LocalStatus(
      deviceId: (json['deviceId'] ?? json['deviceType'] ?? 'ESP32-32S-DOIT-38PIN').toString(),
      firmware: (json['firmware'] ?? json['firmwareVersion'] ?? '-').toString(),
      mode: (json['mode'] ?? 'AP_SETUP').toString(),
      apSsid: (json['apSsid'] ?? 'FILTER-AIR-ESP32').toString(),
      apIp: (json['apIp'] ?? '192.168.4.1').toString(),
      connected: json['connected'] == true,
      ssid: (json['ssid'] ?? '').toString(),
      ip: (json['ip'] ?? json['ipAddress'] ?? '0.0.0.0').toString(),
      rssi: (json['rssi'] is num) ? (json['rssi'] as num).toInt() : -100,
      pump1: json['pump1'] == true,
      pump2: json['pump2'] == true,
      uv: json['uv'] == true,
      firebaseOk: json['firebaseOk'] == true,
      firebaseCode:
          (json['firebaseCode'] is num) ? (json['firebaseCode'] as num).toInt() : 0,
      lastError: (json['lastError'] ?? '').toString(),
    );
  }
}

class WifiProvisionResult {
  final bool ok;
  final String message;

  const WifiProvisionResult({
    required this.ok,
    required this.message,
  });
}

/// Service untuk berkomunikasi langsung dengan Access Point / WebServer lokal ESP32
/// (default http://192.168.4.1 saat HP terhubung ke Wi-Fi "FILTER-AIR-ESP32").
class Esp32WifiProvisioningService {
  static const String defaultApBaseUrl = 'http://192.168.4.1';
  static const String setupApSsid = 'FILTER-AIR-ESP32';

  final http.Client _client;

  Esp32WifiProvisioningService({http.Client? client})
      : _client = client ?? createEsp32HttpClient();

  Future<bool> isConnectedToSetupAp() => hasPhoneConnectedToEsp32Ap();

  String _normalizeBaseUrl(String baseUrl) {
    var url = baseUrl.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  Future<Esp32LocalStatus> fetchStatus({
    String baseUrl = defaultApBaseUrl,
  }) async {
    final uri = Uri.parse('${_normalizeBaseUrl(baseUrl)}/api/status');
    final resp = await _client.get(uri).timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) {
      throw Exception('ESP32 mengembalikan HTTP ${resp.statusCode}');
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    return Esp32LocalStatus.fromJson(decoded);
  }

  Future<List<WifiNetworkItem>> scanNearbyWifi({
    String baseUrl = defaultApBaseUrl,
  }) async {
    final uri = Uri.parse('${_normalizeBaseUrl(baseUrl)}/api/scan');
    final resp = await _client.get(uri).timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw Exception('Gagal scan Wi-Fi (HTTP ${resp.statusCode})');
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawList = decoded['networks'];
    if (rawList is! List) return [];
    return rawList
        .whereType<Map>()
        .map((m) => WifiNetworkItem.fromMap(m))
        .where((n) => n.ssid.isNotEmpty)
        .toList();
  }

  Future<WifiProvisionResult> configureWifi({
    required String ssid,
    required String password,
    String baseUrl = defaultApBaseUrl,
  }) async {
    final uri = Uri.parse('${_normalizeBaseUrl(baseUrl)}/api/wifi');
    final resp = await _client
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'ssid': ssid.trim(),
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 8));

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    return WifiProvisionResult(
      ok: decoded['ok'] == true && resp.statusCode >= 200 && resp.statusCode < 300,
      message: (decoded['message'] ?? '').toString(),
    );
  }

  Future<WifiProvisionResult> resetWifi({
    String baseUrl = defaultApBaseUrl,
  }) async {
    final uri = Uri.parse('${_normalizeBaseUrl(baseUrl)}/api/reset');
    final resp = await _client.post(uri).timeout(const Duration(seconds: 6));
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    return WifiProvisionResult(
      ok: decoded['ok'] == true && resp.statusCode >= 200 && resp.statusCode < 300,
      message: (decoded['message'] ?? '').toString(),
    );
  }

  void dispose() {
    _client.close();
  }
}
