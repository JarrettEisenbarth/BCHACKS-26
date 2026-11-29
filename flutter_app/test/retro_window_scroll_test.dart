import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_quickstart/ui/retro_window.dart';

void main() {
  testWidgets('RetroWindow lays out inside an unbounded scroll view',
      (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: SingleChildScrollView(
          child: Column(
            children: [
              RetroWindow(
                title: 'This device',
                child: SizedBox(height: 50),
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('This device'), findsOneWidget);
  });
}
