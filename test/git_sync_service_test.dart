import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/services/git_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('sync fails when repo path is not configured', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final service = GitSyncService();

    final tempFile = await _createTempVault(<int>[1]);
    final result = await service.sync(
      localVaultFile: tempFile,
      onConflict: (_, _) async => ConflictChoice.cancel,
    );

    expect(result.success, false);
    expect(result.message, contains('未配置 Git 仓库路径'));
  });

  test('sync fails when repo path is invalid', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final service = GitSyncService();

    await service.setRepoPath('/path/not/exist/repo');
    final tempFile = await _createTempVault(<int>[1, 2]);

    final result = await service.sync(
      localVaultFile: tempFile,
      onConflict: (_, _) async => ConflictChoice.cancel,
    );

    expect(result.success, false);
    expect(result.message, contains('Git 仓库路径无效'));
  });

  test('sync returns failure for local-path remote with git_on_dart', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final sandbox = await _createSandbox('pm_git_on_dart_local_remote');
    final remoteBare = Directory('${sandbox.path}/remote.git');
    final repoDir = Directory('${sandbox.path}/repo');

    await _runGit(<String>['init', '--bare', remoteBare.path]);
    await _runGit(<String>['clone', remoteBare.path, repoDir.path]);
    await _runGit(<String>['checkout', '-B', 'main'], workingDirectory: repoDir.path);
    await _runGit(<String>['config', 'user.name', 'PasswordManagerTest'], workingDirectory: repoDir.path);
    await _runGit(<String>['config', 'user.email', 'password-manager-test@example.com'], workingDirectory: repoDir.path);

    final bootstrap = File('${repoDir.path}/README.md');
    await bootstrap.writeAsString('bootstrap\n', flush: true);
    await _runGit(<String>['add', 'README.md'], workingDirectory: repoDir.path);
    await _runGit(<String>['commit', '-m', 'bootstrap'], workingDirectory: repoDir.path);
    await _runGit(<String>['push', '-u', 'origin', 'main'], workingDirectory: repoDir.path);

    final service = GitSyncService();
    await service.setRepoPath(repoDir.path);
    final tempFile = await _createTempVault(<int>[7, 8, 9]);

    final result = await service.sync(
      localVaultFile: tempFile,
      onConflict: (_, _) async => ConflictChoice.cancel,
    );

    expect(result.success, false);
    expect(result.message, contains('Unsupported remote protocol'));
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

Future<void> _runGit(List<String> args, {String? workingDirectory}) async {
  final result = await Process.run('git', args, workingDirectory: workingDirectory);
  expect(result.exitCode, 0, reason: 'git command failed: git ${args.join(' ')}\n${result.stderr}');
}
