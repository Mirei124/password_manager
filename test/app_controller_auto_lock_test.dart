import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/controllers/app_controller.dart';
import 'package:password_manager/services/git_sync_service.dart';
import 'package:password_manager/services/vault_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'applyAutoLockIfNeeded locks when background time exceeds timeout',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final sandbox = await _createSandbox('app_controller_auto_lock_exceeded');
      final now = _MutableNow(DateTime.utc(2026, 5, 5, 0, 0));
      final controller = await _createUnlockedController(
        sandbox: sandbox,
        now: now,
      );

      await controller.recordBackgroundedAt();
      now.value = now.value.add(const Duration(minutes: 6));

      await controller.applyAutoLockIfNeeded();

      expect(controller.stage, AppStage.locked);
      expect(controller.hasUnlockedVault, false);
    },
  );

  test(
    'applyAutoLockIfNeeded keeps session when timeout is not reached',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final sandbox = await _createSandbox(
        'app_controller_auto_lock_not_reached',
      );
      final now = _MutableNow(DateTime.utc(2026, 5, 5, 0, 0));
      final controller = await _createUnlockedController(
        sandbox: sandbox,
        now: now,
      );

      await controller.recordBackgroundedAt();
      now.value = now.value.add(const Duration(minutes: 4));

      await controller.applyAutoLockIfNeeded();

      expect(controller.stage, AppStage.unlocked);
      expect(controller.hasUnlockedVault, true);
    },
  );

  test(
    'disabled auto lock survives restart and never locks on resume',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final sandbox = await _createSandbox('app_controller_auto_lock_disabled');
      final now = _MutableNow(DateTime.utc(2026, 5, 5, 0, 0));
      final controller = await _createUnlockedController(
        sandbox: sandbox,
        now: now,
      );

      await controller.updateAutoLockTimeoutMinutes(null);
      expect(controller.autoLockTimeoutMinutes, null);

      final restarted = AppController(
        vaultService: controllerVaultService(sandbox),
        gitSyncService: _FakeGitSyncService(),
        now: now.call,
      );
      await restarted.initialize();
      await restarted.unlock('secret');
      now.value = now.value.add(const Duration(hours: 1));

      await restarted.recordBackgroundedAt();
      await restarted.applyAutoLockIfNeeded();

      expect(restarted.autoLockTimeoutMinutes, null);
      expect(restarted.stage, AppStage.unlocked);
    },
  );

  test(
    'unlock clears stale background timestamp before next timeout check',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'app_backgrounded_at': '2026-05-05T00:00:00.000Z',
      });
      final sandbox = await _createSandbox(
        'app_controller_auto_lock_stale_clear',
      );
      final now = _MutableNow(DateTime.utc(2026, 5, 5, 1, 0));
      final vaultService = controllerVaultService(sandbox);
      await vaultService.init();
      await vaultService.createVault('secret');
      final controller = AppController(
        vaultService: vaultService,
        gitSyncService: _FakeGitSyncService(),
        now: now.call,
      );

      await controller.initialize();
      await controller.unlock('secret');
      await controller.applyAutoLockIfNeeded();

      expect(controller.stage, AppStage.unlocked);
      expect(controller.hasUnlockedVault, true);
    },
  );
}

Future<AppController> _createUnlockedController({
  required Directory sandbox,
  required _MutableNow now,
}) async {
  final vaultService = controllerVaultService(sandbox);
  await vaultService.init();
  await vaultService.createVault('secret');
  final controller = AppController(
    vaultService: vaultService,
    gitSyncService: _FakeGitSyncService(),
    now: now.call,
  );
  await controller.initialize();
  await controller.unlock('secret');
  return controller;
}

VaultService controllerVaultService(Directory sandbox) {
  return VaultService(storageRootOverride: sandbox);
}

Future<Directory> _createSandbox(String name) async {
  final root = Directory('.tmp_sync_test_repos');
  if (!await root.exists()) {
    await root.create(recursive: true);
  }
  final dir = Directory('${root.path}/$name');
  if (await dir.exists()) {
    await dir.delete(recursive: true);
  }
  await dir.create(recursive: true);
  return dir;
}

class _MutableNow {
  _MutableNow(this.value);

  DateTime value;

  DateTime call() => value;
}

class _FakeGitSyncService extends GitSyncService {
  @override
  bool get isSyncSupportedOnCurrentPlatform => true;
}
