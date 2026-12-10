import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rilievo_disto/main.dart';

void main() {
  testWidgets('App renders correctly smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const RilievoDistoBootstrap());
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
