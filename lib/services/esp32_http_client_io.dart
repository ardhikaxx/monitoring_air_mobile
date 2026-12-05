import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

Future<InternetAddress?> _findLocalEsp32ApAddress() async {
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: false,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (addr.address.startsWith('192.168.4.')) {
          return addr;
        }
      }
    }
  } catch (_) {}
  return null;
}

/// Membuat HTTP client yang memaksa koneksi ke 192.168.4.1 melalui interface Wi-Fi
/// agar tetap berhasil di Android meskipun Data Seluler (4G/5G) dalam keadaan aktif.
http.Client createPlatformEsp32HttpClient() {
  final ioClient = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  ioClient.connectionFactory =
      (Uri uri, String? proxyHost, int? proxyPort) async {
    InternetAddress? sourceAddr;
    if (uri.host == '192.168.4.1') {
      sourceAddr = await _findLocalEsp32ApAddress();
    }
    return Socket.startConnect(
      uri.host,
      uri.port,
      sourceAddress: sourceAddr,
    );
  };
  return IOClient(ioClient);
}

Future<bool> checkPhoneConnectedToEsp32Ap() async {
  return (await _findLocalEsp32ApAddress()) != null;
}
