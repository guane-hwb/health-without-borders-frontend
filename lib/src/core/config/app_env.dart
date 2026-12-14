import 'package:flutter/foundation.dart';

class AppEnv {
  const AppEnv._();

  static const String _definedApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8000',
  );

  static String get apiBaseUrl {
    final trimmed = _definedApiBaseUrl.trim();
    final rawUrl = (trimmed.isEmpty ? 'http://localhost:8000' : trimmed)
        .replaceFirst(RegExp(r'/$'), '');

    if (kReleaseMode && !rawUrl.startsWith('https://')) {
      throw StateError(
        'API_BASE_URL must use HTTPS in release mode. Received: $rawUrl',
      );
    }

    return rawUrl;
  }
}
