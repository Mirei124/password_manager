import 'dart:io';

import 'package:git_on_dart/git_on_dart.dart';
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

    try {
      final repo = await GitRepository.open(repoPath);
      final pullOp = PullOperation(repo);
      final pullResult = await pullOp.pull('origin');
      if (!pullResult.success) {
        return SyncResult.fail('pull 失败: ${pullResult.error ?? 'unknown'}');
      }

      await repoVault.writeAsBytes(await localVaultFile.readAsBytes(), flush: true);

      final addOp = AddOperation(repo);
      await addOp.add(<String>[_vaultRelativePath]);

      final commitOp = CommitOperation(repo);
      try {
        await commitOp.commit('sync vault');
      } on GitException catch (e) {
        if (!e.toString().contains('No changes staged for commit')) {
          return SyncResult.fail('git commit 失败: $e');
        }
      }

      final pushOp = PushOperation(repo);
      final pushResult = await pushOp.push('origin');
      if (!pushResult.success) {
        return SyncResult.fail('git push 失败: ${pushResult.error ?? 'unknown'}');
      }
    } catch (e) {
      return SyncResult.fail('同步失败: $e');
    }

    return SyncResult.successResult;
  }
}
