import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/services/git_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('sync writes encrypted file to repo cloned from temp local bare repo', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final sandbox = await _createSandbox('pm_sync_basic');
    final remoteBare = Directory('${sandbox.path}/remote.git');
    final cloneDir = Directory('${sandbox.path}/repo_clone');
    final localVault = File('${sandbox.path}/vault.enc');

    await localVault.writeAsBytes(<int>[1, 2, 3, 4, 5], flush: true);

    await _initBareRepo(remoteBare.path);
    await _cloneRepo(remoteBare.path, cloneDir.path);
    await _configureGitIdentity(cloneDir.path);
    await _ensureMainBranchAndHead(cloneDir.path);

    final service = GitSyncService();
    await service.setRepoPath(cloneDir.path);

    final result = await service.sync(
      localVaultFile: localVault,
      onConflict: (_, _) async => ConflictChoice.cancel,
    );

    expect(result.success, true, reason: result.message);

    final repoVault = File('${cloneDir.path}/data/vault.enc');
    expect(await repoVault.exists(), true);
    expect(await repoVault.readAsBytes(), <int>[1, 2, 3, 4, 5]);
  });

  test('sync resolves conflict with keepLocal choice', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final sandbox = await _createSandbox('pm_sync_conflict_local');
    final remoteBare = Directory('${sandbox.path}/remote.git');
    final cloneA = Directory('${sandbox.path}/clone_a');
    final cloneB = Directory('${sandbox.path}/clone_b');
    final verifier = Directory('${sandbox.path}/verify');
    final localVault = File('${sandbox.path}/vault_keep_local.enc');

    await localVault.writeAsBytes(<int>[9, 9, 9, 1], flush: true);

    await _initBareRepo(remoteBare.path);
    await _cloneRepo(remoteBare.path, cloneA.path);
    await _cloneRepo(remoteBare.path, cloneB.path);
    await _configureGitIdentity(cloneA.path);
    await _configureGitIdentity(cloneB.path);
    await _ensureMainBranchAndHead(cloneA.path);
    await _ensureMainBranchAndHead(cloneB.path);

    await _writeRepoVault(cloneA.path, <int>[1, 1, 1]);
    await _commitAndPush(cloneA.path, 'test: remote change for conflict');

    await _writeRepoVault(cloneB.path, <int>[2, 2, 2]);
    await _commitOnly(cloneB.path, 'test: local conflicting change');

    final service = GitSyncService();
    await service.setRepoPath(cloneB.path);

    final result = await service.sync(
      localVaultFile: localVault,
      onConflict: (_, _) async => ConflictChoice.keepLocal,
    );

    expect(result.success, true, reason: result.message);

    await _cloneRepo(remoteBare.path, verifier.path);
    final pushedVault = File('${verifier.path}/data/vault.enc');
    expect(await pushedVault.readAsBytes(), <int>[9, 9, 9, 1]);
  });

  test('sync resolves conflict with useRemote choice', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final sandbox = await _createSandbox('pm_sync_conflict_remote');
    final remoteBare = Directory('${sandbox.path}/remote.git');
    final cloneA = Directory('${sandbox.path}/clone_a');
    final cloneB = Directory('${sandbox.path}/clone_b');
    final verifier = Directory('${sandbox.path}/verify');
    final localVault = File('${sandbox.path}/vault_use_remote.enc');

    await localVault.writeAsBytes(<int>[7, 7, 7, 7], flush: true);

    await _initBareRepo(remoteBare.path);
    await _cloneRepo(remoteBare.path, cloneA.path);
    await _cloneRepo(remoteBare.path, cloneB.path);
    await _configureGitIdentity(cloneA.path);
    await _configureGitIdentity(cloneB.path);
    await _ensureMainBranchAndHead(cloneA.path);
    await _ensureMainBranchAndHead(cloneB.path);

    await _writeRepoVault(cloneA.path, <int>[3, 3, 3]);
    await _commitAndPush(cloneA.path, 'test: remote change for theirs');

    await _writeRepoVault(cloneB.path, <int>[4, 4, 4]);
    await _commitOnly(cloneB.path, 'test: local conflicting change for theirs');

    final service = GitSyncService();
    await service.setRepoPath(cloneB.path);

    final result = await service.sync(
      localVaultFile: localVault,
      onConflict: (_, _) async => ConflictChoice.useRemote,
    );

    expect(result.success, true, reason: result.message);

    await _cloneRepo(remoteBare.path, verifier.path);
    final pushedVault = File('${verifier.path}/data/vault.enc');
    expect(await pushedVault.readAsBytes(), <int>[7, 7, 7, 7]);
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

Future<void> _initBareRepo(String bareRepoPath) async {
  final result = await Process.run('git', <String>['init', '--bare', bareRepoPath]);
  expect(result.exitCode, 0, reason: 'git init --bare failed: ${result.stderr}');
}

Future<void> _cloneRepo(String remotePath, String targetPath) async {
  final result = await Process.run('git', <String>['clone', remotePath, targetPath]);
  expect(result.exitCode, 0, reason: 'git clone failed: ${result.stderr}');
}

Future<void> _configureGitIdentity(String repoPath) async {
  final configName = await Process.run('git', <String>['config', 'user.name', 'PasswordManagerTest'], workingDirectory: repoPath);
  expect(configName.exitCode, 0, reason: 'git config user.name failed: ${configName.stderr}');

  final configEmail = await Process.run('git', <String>['config', 'user.email', 'password-manager-test@example.com'], workingDirectory: repoPath);
  expect(configEmail.exitCode, 0, reason: 'git config user.email failed: ${configEmail.stderr}');
}

Future<void> _ensureMainBranchAndHead(String repoPath) async {
  final checkoutMain = await Process.run('git', <String>['checkout', '-B', 'main'], workingDirectory: repoPath);
  expect(checkoutMain.exitCode, 0, reason: 'git checkout main failed: ${checkoutMain.stderr}');

  final headCheck = await Process.run('git', <String>['rev-parse', '--verify', 'HEAD'], workingDirectory: repoPath);
  if (headCheck.exitCode != 0) {
    final bootstrap = File('$repoPath/README.sync-test.md');
    await bootstrap.writeAsString('sync test bootstrap\n', flush: true);
    final addBootstrap = await Process.run('git', <String>['add', 'README.sync-test.md'], workingDirectory: repoPath);
    expect(addBootstrap.exitCode, 0, reason: 'git add bootstrap failed: ${addBootstrap.stderr}');
    final commitBootstrap = await Process.run('git', <String>['commit', '-m', 'test: bootstrap main'], workingDirectory: repoPath);
    expect(commitBootstrap.exitCode, 0, reason: 'git commit bootstrap failed: ${commitBootstrap.stderr}');
    final pushBootstrap = await Process.run('git', <String>['push', '-u', 'origin', 'main'], workingDirectory: repoPath);
    expect(pushBootstrap.exitCode, 0, reason: 'git push bootstrap failed: ${pushBootstrap.stderr}');
  }
}

Future<void> _writeRepoVault(String repoPath, List<int> bytes) async {
  final file = File('$repoPath/data/vault.enc');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes, flush: true);
}

Future<void> _commitAndPush(String repoPath, String message) async {
  final add = await Process.run('git', <String>['add', 'data/vault.enc'], workingDirectory: repoPath);
  expect(add.exitCode, 0, reason: 'git add failed: ${add.stderr}');
  final commit = await Process.run('git', <String>['commit', '-m', message], workingDirectory: repoPath);
  expect(commit.exitCode, 0, reason: 'git commit failed: ${commit.stderr}');
  final push = await Process.run('git', <String>['push'], workingDirectory: repoPath);
  expect(push.exitCode, 0, reason: 'git push failed: ${push.stderr}');
}

Future<void> _commitOnly(String repoPath, String message) async {
  final add = await Process.run('git', <String>['add', 'data/vault.enc'], workingDirectory: repoPath);
  expect(add.exitCode, 0, reason: 'git add failed: ${add.stderr}');
  final commit = await Process.run('git', <String>['commit', '-m', message], workingDirectory: repoPath);
  expect(commit.exitCode, 0, reason: 'git commit failed: ${commit.stderr}');
}
