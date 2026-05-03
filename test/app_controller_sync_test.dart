import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/controllers/app_controller.dart';
import 'package:password_manager/models/password_entry.dart';
import 'package:password_manager/models/sync_status.dart';
import 'package:password_manager/models/vault_data.dart';
import 'package:password_manager/services/git_sync_service.dart';
import 'package:password_manager/services/vault_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sync keeps local-only records and merges remote records', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('app_controller_sync_local_remote');
    final vaultService = VaultService(storageRootOverride: sandbox);
    await vaultService.init();
    await vaultService.createVault('secret');

    final localData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'local-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'local-pass',
          note: 'local',
          createdAt: '2026-05-03T10:00:00.000Z',
          updatedAt: '2026-05-03T10:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T10:00:00.000Z',
      deviceId: vaultService.deviceId,
    );
    await vaultService.save(localData);

    final remoteVaultFile = File('${sandbox.path}/remote_vault.enc');
    final remoteData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'remote-1',
          appName: 'Gmail',
          username: 'bob',
          password: 'remote-pass',
          note: 'remote',
          createdAt: '2026-05-03T11:00:00.000Z',
          updatedAt: '2026-05-03T11:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T11:00:00.000Z',
      deviceId: 'remote-device',
    );
    await _writeEncryptedVaultCopy(
      vaultService: vaultService,
      targetFile: remoteVaultFile,
      data: remoteData,
    );

    final controller = AppController(
      vaultService: vaultService,
      gitSyncService: _FakeGitSyncService(remoteVaultFile: remoteVaultFile),
    );
    await controller.unlock('secret');

    await controller.sync();

    expect(controller.syncStatus.type, SyncStatusType.success);
    expect(controller.entries.length, 2);
    expect(
      controller.entries.any(
        (entry) => entry.appName == 'GitHub' && entry.username == 'alice',
      ),
      true,
    );
    expect(
      controller.entries.any(
        (entry) => entry.appName == 'Gmail' && entry.username == 'bob',
      ),
      true,
    );
  });

  test('sync keeps remote-only records and preserves local distinct accounts', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('app_controller_sync_distinct_accounts');
    final vaultService = VaultService(storageRootOverride: sandbox);
    await vaultService.init();
    await vaultService.createVault('secret');

    final localData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'local-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'alice-pass',
          note: '',
          createdAt: '2026-05-03T12:00:00.000Z',
          updatedAt: '2026-05-03T12:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T12:00:00.000Z',
      deviceId: vaultService.deviceId,
    );
    await vaultService.save(localData);

    final remoteVaultFile = File('${sandbox.path}/remote_distinct_accounts.enc');
    final remoteData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'remote-1',
          appName: 'GitHub',
          username: 'bob',
          password: 'bob-pass',
          note: '',
          createdAt: '2026-05-03T11:00:00.000Z',
          updatedAt: '2026-05-03T11:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T11:00:00.000Z',
      deviceId: 'remote-device',
    );
    await _writeEncryptedVaultCopy(
      vaultService: vaultService,
      targetFile: remoteVaultFile,
      data: remoteData,
    );

    final controller = AppController(
      vaultService: vaultService,
      gitSyncService: _FakeGitSyncService(remoteVaultFile: remoteVaultFile),
    );
    await controller.unlock('secret');

    await controller.sync();

    expect(controller.entries.length, 2);
    expect(
      controller.entries.any(
        (entry) => entry.appName == 'GitHub' && entry.username == 'alice',
      ),
      true,
    );
    expect(
      controller.entries.any(
        (entry) => entry.appName == 'GitHub' && entry.username == 'bob',
      ),
      true,
    );
  });

  test('sync keeps the latest updated record on conflict', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('app_controller_sync_conflict');
    final vaultService = VaultService(storageRootOverride: sandbox);
    await vaultService.init();
    await vaultService.createVault('secret');

    final localData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'local-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'local-pass',
          note: 'local',
          createdAt: '2026-05-03T10:00:00.000Z',
          updatedAt: '2026-05-03T12:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T12:00:00.000Z',
      deviceId: vaultService.deviceId,
    );
    await vaultService.save(localData);

    final remoteVaultFile = File('${sandbox.path}/remote_conflict.enc');
    final remoteData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'remote-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'remote-pass',
          note: 'remote',
          createdAt: '2026-05-03T09:00:00.000Z',
          updatedAt: '2026-05-03T11:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T11:00:00.000Z',
      deviceId: 'remote-device',
    );
    await _writeEncryptedVaultCopy(
      vaultService: vaultService,
      targetFile: remoteVaultFile,
      data: remoteData,
    );

    final controller = AppController(
      vaultService: vaultService,
      gitSyncService: _FakeGitSyncService(remoteVaultFile: remoteVaultFile),
    );
    await controller.unlock('secret');

    await controller.sync();

    expect(controller.entries.length, 1);
    expect(controller.entries.single.password, 'local-pass');
    expect(controller.entries.single.note, 'local');
  });

  test('sync hides locally deleted entry when tombstone is newer than remote', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('app_controller_sync_local_delete');
    final vaultService = VaultService(storageRootOverride: sandbox);
    await vaultService.init();
    await vaultService.createVault('secret');

    final localData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'local-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'local-pass',
          note: 'local',
          createdAt: '2026-05-03T10:00:00.000Z',
          updatedAt: '2026-05-03T12:00:00.000Z',
          deletedAt: '2026-05-03T12:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T12:00:00.000Z',
      deviceId: vaultService.deviceId,
    );
    await vaultService.save(localData);

    final remoteVaultFile = File('${sandbox.path}/remote_local_delete.enc');
    final remoteData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'remote-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'remote-pass',
          note: 'remote',
          createdAt: '2026-05-03T09:00:00.000Z',
          updatedAt: '2026-05-03T11:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T11:00:00.000Z',
      deviceId: 'remote-device',
    );
    await _writeEncryptedVaultCopy(
      vaultService: vaultService,
      targetFile: remoteVaultFile,
      data: remoteData,
    );

    final controller = AppController(
      vaultService: vaultService,
      gitSyncService: _FakeGitSyncService(remoteVaultFile: remoteVaultFile),
    );
    await controller.unlock('secret');

    await controller.sync();

    expect(controller.entries, isEmpty);
    final unlocked = await vaultService.unlock('secret');
    expect(unlocked.entries.single.isDeleted, true);
  });

  test('sync keeps remote update when it is newer than local tombstone', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('app_controller_sync_remote_wins_delete');
    final vaultService = VaultService(storageRootOverride: sandbox);
    await vaultService.init();
    await vaultService.createVault('secret');

    final localData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'local-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'local-pass',
          note: 'local',
          createdAt: '2026-05-03T10:00:00.000Z',
          updatedAt: '2026-05-03T10:00:00.000Z',
          deletedAt: '2026-05-03T10:30:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T10:30:00.000Z',
      deviceId: vaultService.deviceId,
    );
    await vaultService.save(localData);

    final remoteVaultFile = File('${sandbox.path}/remote_remote_wins_delete.enc');
    final remoteData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'remote-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'remote-pass',
          note: 'remote',
          createdAt: '2026-05-03T09:00:00.000Z',
          updatedAt: '2026-05-03T11:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T11:00:00.000Z',
      deviceId: 'remote-device',
    );
    await _writeEncryptedVaultCopy(
      vaultService: vaultService,
      targetFile: remoteVaultFile,
      data: remoteData,
    );

    final controller = AppController(
      vaultService: vaultService,
      gitSyncService: _FakeGitSyncService(remoteVaultFile: remoteVaultFile),
    );
    await controller.unlock('secret');

    await controller.sync();

    expect(controller.entries.length, 1);
    expect(controller.entries.single.password, 'remote-pass');
    expect(controller.entries.single.isDeleted, false);
  });

  test('deleteEntry writes tombstone instead of removing the record', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('app_controller_delete_entry_tombstone');
    final vaultService = VaultService(storageRootOverride: sandbox);
    await vaultService.init();
    await vaultService.createVault('secret');

    final localData = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'local-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'local-pass',
          note: 'local',
          createdAt: '2026-05-03T10:00:00.000Z',
          updatedAt: '2026-05-03T10:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T10:00:00.000Z',
      deviceId: vaultService.deviceId,
    );
    await vaultService.save(localData);

    final controller = AppController(
      vaultService: vaultService,
      gitSyncService: _FakeGitSyncService(),
    );
    await controller.unlock('secret');

    await controller.deleteEntry('local-1');

    expect(controller.entries, isEmpty);
    final unlocked = await vaultService.unlock('secret');
    expect(unlocked.entries.single.isDeleted, true);
    expect(unlocked.entries.single.deletedAt, isNotNull);
  });
}

class _FakeGitSyncService extends GitSyncService {
  _FakeGitSyncService({this.remoteVaultFile});

  final File? remoteVaultFile;
  File? pushedVaultFile;

  @override
  bool get isSyncSupportedOnCurrentPlatform => true;

  @override
  Future<SyncEnvironment> checkRuntimeDependencies() async {
    return const SyncEnvironment(ready: true, message: 'ok');
  }

  @override
  Future<SyncPullResult> pullRemoteVault() async {
    return SyncPullResult(
      success: true,
      message: 'ok',
      remoteVaultFile: remoteVaultFile,
    );
  }

  @override
  Future<SyncResult> pushLocalVault({required File localVaultFile}) async {
    pushedVaultFile = localVaultFile;
    return const SyncResult(
      success: true,
      message: 'ok',
      failureType: SyncFailureType.none,
    );
  }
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

Future<void> _writeEncryptedVaultCopy({
  required VaultService vaultService,
  required File targetFile,
  required VaultData data,
}) async {
  final originalVaultFile = vaultService.vaultFile;
  vaultService.vaultFile = targetFile;
  await vaultService.save(data);
  vaultService.vaultFile = originalVaultFile;
}
