import 'platform_3d_support_stub.dart'
    if (dart.library.io) 'platform_3d_support_io.dart'
    if (dart.library.js_interop) 'platform_3d_support_web.dart';

/// Returns true when the current runtime supports rendering [ModelViewer].
bool get is3dViewerSupported => supportsInteractive3dViewer();
