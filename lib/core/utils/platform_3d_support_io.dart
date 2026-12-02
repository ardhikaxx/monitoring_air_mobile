import 'dart:io';

bool supportsInteractive3dViewer() {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return false;
  }
  return Platform.isAndroid || Platform.isIOS;
}
