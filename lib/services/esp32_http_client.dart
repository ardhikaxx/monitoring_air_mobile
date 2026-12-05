import 'package:http/http.dart' as http;

import 'esp32_http_client_stub.dart'
    if (dart.library.io) 'esp32_http_client_io.dart';

http.Client createEsp32HttpClient() => createPlatformEsp32HttpClient();

Future<bool> hasPhoneConnectedToEsp32Ap() => checkPhoneConnectedToEsp32Ap();
