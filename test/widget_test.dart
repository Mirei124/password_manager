import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:password_manager/main.dart';

void main() {
  testWidgets('app boots', (WidgetTester tester) async {
    await tester.pumpWidget(const PasswordManagerApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
