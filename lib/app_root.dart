import 'package:flutter/material.dart';

import 'models/password_entry.dart';
import 'models/vault_data.dart';
import 'pages/home_page.dart';
import 'pages/setup_page.dart';
import 'pages/unlock_page.dart';
import 'services/git_sync_service.dart';
import 'services/vault_service.dart';

class AppRoot extends StatefulWidget {
  const AppRoot({super.key});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  final VaultService _vaultService = VaultService();
  final GitSyncService _gitSyncService = GitSyncService();

  bool _loading = true;
  bool _needsSetup = false;
  List<PasswordEntry> _entries = [];
  String _syncMessage = '未同步';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _vaultService.init();
    final hasVault = await _vaultService.vaultExists();
    setState(() {
      _needsSetup = !hasVault;
      _loading = false;
    });
  }

  Future<void> _setup(String masterPassword, String repoPath) async {
    final isValidRepo = await _gitSyncService.validateRepo(repoPath);
    if (!isValidRepo) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无效 Git 仓库路径')));
      return;
    }
    await _gitSyncService.setRepoPath(repoPath);
    await _vaultService.createVault(masterPassword);
    final data = await _vaultService.unlock(masterPassword);
    setState(() {
      _needsSetup = false;
      _entries = data.entries;
    });
  }

  Future<SshPrepareResult?> _prepareSshKey(String repoPath) async {
    if (!_gitSyncService.isSshRepoAddress(repoPath)) {
      return null;
    }
    final result = await _gitSyncService.prepareSshKeyForRepo(repoPath);
    if (result == null) {
      return null;
    }
    return SshPrepareResult(
      publicKey: result.publicKey,
      generatedNow: result.generatedNow,
    );
  }

  Future<void> _unlock(String masterPassword) async {
    final data = await _vaultService.unlock(masterPassword);
    setState(() {
      _entries = data.entries;
    });
  }

  Future<void> _saveEntries(List<PasswordEntry> entries) async {
    final data = VaultData(
      version: 1,
      entries: entries,
      lastModifiedAt: DateTime.now().toUtc().toIso8601String(),
      deviceId: _vaultService.deviceId,
    );
    await _vaultService.save(data);
    setState(() {
      _entries = entries;
    });
  }

  void _lock() {
    _vaultService.lock();
    setState(() {
      _entries = [];
    });
  }

  Future<void> _configureRepo() async {
    final controller = TextEditingController(text: await _gitSyncService.getRepoPath());
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('配置 Git 仓库路径'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: '本地仓库绝对路径'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
            TextButton(
              onPressed: () async {
                final ok = await _gitSyncService.validateRepo(controller.text.trim());
                if (!ok) {
                  if (!context.mounted) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无效 Git 仓库路径')));
                  return;
                }
                await _gitSyncService.setRepoPath(controller.text.trim());
                if (!context.mounted) {
                  return;
                }
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('仓库路径已保存')));
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _sync() async {
    if (_vaultService.masterPassword == null) {
      return;
    }
    setState(() {
      _syncMessage = '同步中...';
    });

    final result = await _gitSyncService.sync(
      localVaultFile: _vaultService.vaultFile,
      onConflict: (repoPath, vaultRelativePath) async {
        if (!mounted) {
          return ConflictChoice.cancel;
        }
        final choice = await showDialog<ConflictChoice>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('检测到冲突'),
              content: Text('文件冲突：$vaultRelativePath\n请选择处理方式。'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, ConflictChoice.cancel), child: const Text('取消')),
                TextButton(onPressed: () => Navigator.pop(context, ConflictChoice.keepLocal), child: const Text('保留本地')),
                TextButton(onPressed: () => Navigator.pop(context, ConflictChoice.useRemote), child: const Text('采用远端')),
              ],
            );
          },
        );
        return choice ?? ConflictChoice.cancel;
      },
    );

    if (result.success) {
      setState(() {
        _syncMessage = '同步成功 ${DateTime.now()}';
      });
    } else {
      setState(() {
        _syncMessage = '同步失败: ${result.message}';
      });
    }

    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_syncMessage)));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_needsSetup) {
      return SetupPage(onSubmit: _setup, onPrepareSshKey: _prepareSshKey);
    }

    if (_vaultService.masterPassword == null) {
      return UnlockPage(onSubmit: _unlock);
    }

    return HomePage(
      entries: _entries,
      syncMessage: _syncMessage,
      onSaveEntries: _saveEntries,
      onLock: _lock,
      onConfigureRepo: _configureRepo,
      onSync: _sync,
    );
  }
}
