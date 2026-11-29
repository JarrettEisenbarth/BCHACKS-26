import 'package:flutter/material.dart';

import 'ui/pixel_demo.dart';
import 'ui/pixel_theme.dart';

/// Standalone pixel UI playground (no Ditto / .env needed).
///
///   flutter run -t lib/main_pixel_demo.dart
void main() => runApp(const PixelDemoApp());

class PixelDemoApp extends StatelessWidget {
  const PixelDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pixel UI kit',
      debugShowCheckedModeBanner: false,
      home: const DefaultTextStyle(
        style: PixelText.body,
        child: PixelDemoScreen(),
      ),
    );
  }
}
