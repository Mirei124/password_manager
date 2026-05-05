import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/app_root.dart';
import 'package:password_manager/controllers/app_controller.dart';
import 'package:password_manager/models/password_entry.dart';
import 'package:password_manager/models/sync_status.dart';
import 'package:password_manager/services/git_sync_service.dart';

void main() {
  testWidgets('app root shows setup page when controller is in setup stage', (
    tester,
  ) async {
    final controller = _FakeAppController(AppStage.setup);

    await tester.pumpWidget(MaterialApp(home: AppRoot(controller: controller)));
    await tester.pump();

    expect(find.text('输入一个你会长期记住的密码'), findsOneWidget);
  });

  testWidgets(
    'app root records background time on pause and auto locks on resume',
    (tester) async {
      final controller = _LifecycleTestController();

      await tester.pumpWidget(
        MaterialApp(home: AppRoot(controller: controller)),
      );
      await tester.pump();

      expect(find.text('Password Manager'), findsOneWidget);
      final initialApplyCalls = controller.applyAutoLockIfNeededCalls;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(controller.recordBackgroundedAtCalls, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();

      expect(controller.applyAutoLockIfNeededCalls, initialApplyCalls + 1);
      expect(find.text('解锁密码库'), findsOneWidget);
    },
  );
}

class _FakeAppController extends AppController {
  _FakeAppController(this._currentStage);

  final AppStage _currentStage;

  @override
  AppStage get stage => _currentStage;

  @override
  Future<void> initialize() async {}
}

class _LifecycleTestController extends AppController {
  int recordBackgroundedAtCalls = 0;
  int applyAutoLockIfNeededCalls = 0;
  AppStage _currentStage = AppStage.unlocked;
  bool _lockOnNextApply = false;

  @override
  AppStage get stage => _currentStage;

  @override
  bool get busy => false;

  @override
  List<PasswordEntry> get entries => const [];

  @override
  SyncStatus get syncStatus => SyncStatus.idle();

  @override
  SyncEnvironment get syncEnvironment =>
      const SyncEnvironment(ready: true, message: 'ok');

  @override
  bool get isSyncSupportedOnCurrentPlatform => true;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> recordBackgroundedAt() async {
    recordBackgroundedAtCalls += 1;
    _lockOnNextApply = true;
  }

  @override
  Future<void> applyAutoLockIfNeeded() async {
    applyAutoLockIfNeededCalls += 1;
    if (_lockOnNextApply) {
      _currentStage = AppStage.locked;
      notifyListeners();
    }
  }
}
