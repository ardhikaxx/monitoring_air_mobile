import 'package:http/http.dart' as http;

http.Client createPlatformEsp32HttpClient() => http.Client();

Future<bool> checkPhoneConnectedToEsp32Ap() async => false;
