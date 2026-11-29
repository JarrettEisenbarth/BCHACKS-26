import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'ui/pixel_app.dart';

/// Pixel UI Mesh Sketch entrypoint backed by Ditto mesh sync.
///
///   flutter run -t lib/main_pixel_app.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  runApp(const PixelApp());
}
