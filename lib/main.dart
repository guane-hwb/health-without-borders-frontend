import 'package:flutter/material.dart';

import 'src/app.dart';
import 'src/core/config/app_env.dart';
import 'src/core/storage/local_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AppEnv.apiBaseUrl;

  // Initialise SQLite — required for Flutter Web (sqflite_common_ffi_web).
  // No-op on mobile.
  await LocalDatabase.init();

  runApp(const HealthWithoutBordersApp());
}
