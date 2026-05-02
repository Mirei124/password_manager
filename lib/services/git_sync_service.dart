import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

enum ConflictChoice { keepLocal, useRemote, cancel }

class SyncResult {
  const SyncResult(this.success, this.message);

  final bool success;
  final String message;

  static const successResult = SyncResult(true, 'ok');
  static SyncResult fail(String message) => SyncResult(false, message);
}

class GitSyncService {
  static const String _repoPathKey = 'repo_path';
  static const String _vaultRelativePath = 'data/vault.enc';

  Future<String?> getRepoPath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_repoPathKey);
  }

  Future<void> setRepoPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_repoPathKey, path);
  }

  Future<bool> validateRepo(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) {
      return false;
    }
    return Directory('$path/.git').exists();
  }

  Future<SyncResult> sync({
    required File localVaultFile,
    required Future<ConflictChoice> Function(String repoPath, String vaultRelativePath) onConflict,
  }) async {
    final repoPath = await getRepoPath();
    if (repoPath == null || repoPath.isEmpty) {
      return SyncResult.fail('未配置 Git 仓库路径');
    }
    if (!await validateRepo(repoPath)) {
      return SyncResult.fail('Git 仓库路径无效');
    }

    final repoVault = File('$repoPath/$_vaultRelativePath');
    await repoVault.parent.create(recursive: true);

    final pull = await _runGit(repoPath, ['pull', '--rebase']);
    if (pull.exitCode != 0) {
      final status = await _runGit(repoPath, ['status', '--porcelain']);
      final hasVaultConflict = status.stdout
          .toString()
          .split('\n')
          .any((line) => _isConflictStatusForVault(line, _vaultRelativePath));
      if (!hasVaultConflict) {
        return SyncResult.fail('pull 失败: ${pull.stderr}');
      }

      final choice = await onConflict(repoPath, _vaultRelativePath);
      if (choice == ConflictChoice.cancel) {
        return SyncResult.fail('用户取消冲突处理');
      }

      final checkoutArg = choice == ConflictChoice.keepLocal ? '--ours' : '--theirs';
      final checkout = await _runGit(repoPath, ['checkout', checkoutArg, _vaultRelativePath]);
      if (checkout.exitCode != 0) {
        return SyncResult.fail('冲突处理失败: ${checkout.stderr}');
      }
      final add = await _runGit(repoPath, ['add', _vaultRelativePath]);
      if (add.exitCode != 0) {
        return SyncResult.fail('冲突 add 失败: ${add.stderr}');
      }
      final rebaseContinue = await _runGit(repoPath, ['rebase', '--continue']);
      if (rebaseContinue.exitCode != 0) {
        return SyncResult.fail('rebase continue 失败: ${rebaseContinue.stderr}');
      }
    }

    await repoVault.writeAsBytes(await localVaultFile.readAsBytes(), flush: true);

    final addVault = await _runGit(repoPath, ['add', _vaultRelativePath]);
    if (addVault.exitCode != 0) {
      return SyncResult.fail('git add 失败: ${addVault.stderr}');
    }

    final commit = await _runGit(repoPath, ['commit', '-m', 'sync vault']);
    if (commit.exitCode != 0) {
      final stderr = commit.stderr.toString();
      final stdout = commit.stdout.toString();
      if (!stderr.contains('nothing to commit') && !stdout.contains('nothing to commit')) {
        return SyncResult.fail('git commit 失败: $stderr');
      }
    }

    final push = await _runGit(repoPath, ['push']);
    if (push.exitCode != 0) {
      return SyncResult.fail('git push 失败: ${push.stderr}');
    }

    return SyncResult.successResult;
  }

  Future<ProcessResult> _runGit(String repoPath, List<String> args) {
    return Process.run('git', args, workingDirectory: repoPath, environment: {'GIT_EDITOR': 'true'});
  }

  bool _isConflictStatusForVault(String line, String vaultRelativePath) {
    if (line.length < 4) {
      return false;
    }
    final code = line.substring(0, 2);
    final path = line.substring(3).trim();
    const conflictCodes = <String>{'DD', 'AU', 'UD', 'UA', 'DU', 'AA', 'UU'};
    return path == vaultRelativePath && conflictCodes.contains(code);
  }
}
