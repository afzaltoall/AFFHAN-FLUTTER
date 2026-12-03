import 'package:flutter/services.dart';

/// The app's own version, as the store shows it ("2.0.0"), read from the installed package (MainActivity's
/// "affhan/app" channel) rather than written here a second time beside pubspec.yaml.
abstract final class AppInfo {
  static const _channel = MethodChannel('affhan/app');
  static String? _version;

  /// Null where the platform has no answer (a platform without the channel yet).
  static Future<String?> version() async {
    if (_version != null) return _version;
    try {
      _version = await _channel.invokeMethod<String>('version');
    } catch (_) {}
    return _version;
  }
}
