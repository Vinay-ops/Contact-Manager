import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:contacts_manager/theme/app_theme.dart';

void main() {
  testWidgets('app background token remains stable across platforms', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: ColoredBox(color: AppColors.background)),
    );
    await expectLater(
      find.byWidgetPredicate(
        (widget) =>
            widget is ColoredBox && widget.color == AppColors.background,
      ),
      matchesGoldenFile('goldens/background.png'),
    );
  });
}
