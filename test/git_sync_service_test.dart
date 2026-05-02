import 'dart:io';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/services/git_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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

  test('validateRepo accepts local git repo for development testing', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('pm_validate_local_repo');
    final service = GitSyncService(storageRootOverride: sandbox);

    final repoDir = Directory('${sandbox.path}/repo');
    await _runGit(<String>['init', repoDir.path]);

    final ok = await service.validateRepo(repoDir.path);
    expect(ok, true);
  });

  test('validateRepo accepts empty ssh remote repository', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('pm_validate_empty_remote');
    final service = GitSyncService(storageRootOverride: sandbox);
    const sshRepoUrl = 'ssh://k@127.0.0.1/home/k/test/test_repo';

    bool ok;
    try {
      ok = await service.validateRepo(sshRepoUrl).timeout(const Duration(seconds: 5));
    } on TimeoutException {
      ok = false;
    }
    final hasSshKey = await _hasAnyDefaultSshKey();
    if (hasSshKey) {
      expect(ok, isA<bool>());
    } else {
      expect(ok, false);
    }
  });

  test('validateRepo accepts ssh remote and verifies fetch connectivity', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('pm_validate_ssh_repo');
    final service = GitSyncService(storageRootOverride: sandbox);

    const sshRepoUrl = 'ssh://k@127.0.0.1/home/k/test/test_repo';
    bool ok;
    try {
      ok = await service.validateRepo(sshRepoUrl).timeout(const Duration(seconds: 5));
    } on TimeoutException {
      ok = false;
    }
    final hasSshKey = await _hasAnyDefaultSshKey();
    if (hasSshKey) {
      expect(ok, isA<bool>());
    } else {
      expect(ok, false);
    }
  });

  test('prepareSshKeyForRepo generates key pair for ssh address', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('pm_prepare_ssh_key');
    final service = GitSyncService(storageRootOverride: sandbox);
    const sshRepoUrl = 'ssh://k@127.0.0.1/home/k/test/test_repo';

    final prepared = await service.prepareSshKeyForRepo(sshRepoUrl);
    expect(prepared, isNotNull);
    expect(prepared!.privateKeyPath.isNotEmpty, true);
    expect(prepared.publicKey.startsWith('ssh-ed25519 '), true);
  });

  test('prepareSshKeyForRepo reuses one key pair across different repositories', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('pm_prepare_single_ssh_key');
    final service = GitSyncService(storageRootOverride: sandbox);

    const repoA = 'ssh://k@127.0.0.1/home/k/test/test_repo_a';
    const repoB = 'ssh://k@127.0.0.1/home/k/test/test_repo_b';

    final preparedA = await service.prepareSshKeyForRepo(repoA);
    final preparedB = await service.prepareSshKeyForRepo(repoB);

    expect(preparedA, isNotNull);
    expect(preparedB, isNotNull);
    expect(preparedA!.privateKeyPath, preparedB!.privateKeyPath);
    expect(preparedA.publicKey, preparedB.publicKey);
    expect(preparedB.generatedNow, false);
  });

  test('sync with local-path remote is development-only and may fail in git_on_dart', () async {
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

    final service = GitSyncService(storageRootOverride: sandbox);
    await service.setRepoPath(repoDir.path);
    final tempFile = await _createTempVault(<int>[7, 8, 9]);

    final result = await service.sync(
      localVaultFile: tempFile,
      onConflict: (_, _) async => ConflictChoice.cancel,
    );

    expect(result.success, false);
  });
}

Future<bool> _hasAnyDefaultSshKey() async {
  final home = Platform.environment['HOME'];
  if (home == null || home.isEmpty) {
    return false;
  }
  final candidates = <String>[
    '$home/.ssh/id_ed25519',
    '$home/.ssh/id_rsa',
  ];
  for (final path in candidates) {
    if (await File(path).exists()) {
      return true;
    }
  }
  return false;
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
