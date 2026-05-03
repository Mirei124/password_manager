import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/app_root.dart';
import 'package:password_manager/controllers/app_controller.dart';

void main() {
  testWidgets('app root shows setup page when controller is in setup stage', (
    tester,
  ) async {
    final controller = _FakeAppController(AppStage.setup);

    await tester.pumpWidget(MaterialApp(home: AppRoot(controller: controller)));
    await tester.pump();

    expect(find.text('输入一个你会长期记住的密码'), findsOneWidget);
  });
}

class _FakeAppController extends AppController {
  _FakeAppController(this._currentStage);

  final AppStage _currentStage;

  @override
  AppStage get stage => _currentStage;

  @override
  Future<void> initialize() async {}
}
