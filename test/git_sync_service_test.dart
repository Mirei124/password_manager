import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/services/git_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sync fails when remote url is not configured', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final service = GitSyncService();
    final tempFile = await _createTempVault(<int>[1, 2, 3]);

    final result = await service.sync(localVaultFile: tempFile);

    expect(result.success, false);
    expect(result.failureType, isNot(SyncFailureType.none));
  });

  test('validateRemoteUrl rejects non-remote values', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final service = GitSyncService();

    expect(service.validateRemoteUrl(''), '远端仓库地址不能为空');
    if (service.isSyncSupportedOnCurrentPlatform) {
      expect(service.validateRemoteUrl('/tmp/repo'), '仅支持 http/https/ssh 远端仓库地址');
      expect(service.validateRemoteUrl('https://example.com/repo.git'), isNull);
      expect(service.validateRemoteUrl('git@example.com:user/repo.git'), isNull);
    }
  });

  test('setRemoteUrl stores normalized ssh url on supported platforms', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('pm_set_remote');
    final service = GitSyncService(storageRootOverride: sandbox);

    if (!service.isSyncSupportedOnCurrentPlatform) {
      expect(service.validateRemoteUrl('ssh://git@example.com/home/repo.git'), isNotNull);
      return;
    }

    await service.setRemoteUrl('ssh://git@example.com/home/repo.git');

    expect(await service.getRemoteUrl(), 'ssh://git@example.com:22/home/repo.git');
  });

  test('prepareSshKeyForRepo generates and reuses one key pair', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('pm_prepare_ssh_key');
    final service = GitSyncService(storageRootOverride: sandbox);

    final first = await service.prepareSshKeyForRepo('git@example.com:user/repo.git');
    final second = await service.prepareSshKeyForRepo('ssh://git@example.com/home/another.git');

    if (!service.isSyncSupportedOnCurrentPlatform) {
      expect(first, isNull);
      expect(second, isNull);
      return;
    }

    expect(first, isNotNull);
    expect(second, isNotNull);
    expect(first!.privateKeyPath, second!.privateKeyPath);
    expect(first.publicKey, second.publicKey);
    expect(first.publicKey.startsWith('ssh-ed25519 '), true);
    expect(second.generatedNow, false);
  });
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

Future<File> _createTempVault(List<int> bytes) async {
  final dir = await _createSandbox('pm_vault_file');
  final file = File('${dir.path}/vault.enc');
  await file.writeAsBytes(bytes, flush: true);
  return file;
}
