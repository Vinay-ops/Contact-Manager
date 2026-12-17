import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:contacts_manager/screens/splash_screen.dart';

void main() {
  testWidgets('splash screen keeps the branded layout', (tester) async {
    await tester.pumpWidget(MaterialApp(home: SplashScreen(onFinished: () {})));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(SplashScreen),
      matchesGoldenFile('goldens/splash_screen.png'),
    );
  });
}
