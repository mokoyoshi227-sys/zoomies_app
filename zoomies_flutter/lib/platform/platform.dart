// Things that differ between the web build and the phone build.
export 'platform_io.dart' if (dart.library.js_interop) 'platform_web.dart';
