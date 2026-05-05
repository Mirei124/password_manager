import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/sync_status.dart';
import '../services/git_sync_service.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.busy,
    required this.initialRemoteUrl,
    required this.syncStatus,
    required this.syncEnvironment,
    required this.isSyncSupportedOnCurrentPlatform,
    required this.onSaveRemoteUrl,
    required this.onPrepareSshKey,
    required this.onChangeMasterPassword,
    required this.autoLockTimeoutMinutes,
    required this.onUpdateAutoLockTimeout,
    required this.onLock,
    required this.onResetAllData,
  });

  final bool busy;
  final String initialRemoteUrl;
  final SyncStatus syncStatus;
  final SyncEnvironment syncEnvironment;
  final bool isSyncSupportedOnCurrentPlatform;
  final Future<void> Function(String value) onSaveRemoteUrl;
  final Future<String?> Function(String value) onPrepareSshKey;
  final Future<void> Function(String value) onChangeMasterPassword;
  final int? autoLockTimeoutMinutes;
  final Future<void> Function(int? minutes) onUpdateAutoLockTimeout;
  final VoidCallback onLock;
  final Future<void> Function() onResetAllData;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _remoteUrlController;
  final TextEditingController _masterPasswordController =
      TextEditingController();
  bool _savingRemote = false;
  bool _updatingPassword = false;
  bool _preparingSsh = false;
  bool _updatingAutoLock = false;

  @override
  void initState() {
    super.initState();
    _remoteUrlController = TextEditingController(text: widget.initialRemoteUrl);
  }

  @override
  void dispose() {
    _remoteUrlController.dispose();
    _masterPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final syncConfigEnabled =
        widget.isSyncSupportedOnCurrentPlatform && widget.syncEnvironment.ready;

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Section(
            title: '主密码',
            child: Column(
              children: [
                TextField(
                  controller: _masterPasswordController,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: '新主密码'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonal(
                    onPressed: _updatingPassword
                        ? null
                        : () async {
                            setState(() {
                              _updatingPassword = true;
                            });
                            try {
                              await widget.onChangeMasterPassword(
                                _masterPasswordController.text,
                              );
                              if (!context.mounted) {
                                return;
                              }
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('主密码已更新')),
                              );
                            } catch (error) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('$error')),
                                );
                              }
                            } finally {
                              if (mounted) {
                                setState(() {
                                  _updatingPassword = false;
                                });
                              }
                            }
                          },
                    child: Text(_updatingPassword ? '更新中...' : '更新主密码'),
                  ),
                ),
              ],
            ),
          ),
          _Section(
            title: '同步仓库',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _remoteUrlController,
                  enabled: syncConfigEnabled && !_savingRemote && !widget.busy,
                  decoration: const InputDecoration(
                    labelText: '远端仓库 URL',
                    hintText: 'https:// 或 git@host:path.git',
                  ),
                ),
                const SizedBox(height: 12),
                Text('当前状态：${widget.syncStatus.message}'),
                const SizedBox(height: 8),
                Text(
                  widget.syncEnvironment.message,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonal(
                    onPressed:
                        !syncConfigEnabled || _savingRemote || widget.busy
                        ? null
                        : () async {
                            setState(() {
                              _savingRemote = true;
                            });
                            try {
                              await widget.onSaveRemoteUrl(
                                _remoteUrlController.text,
                              );
                              if (!context.mounted) {
                                return;
                              }
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('远端仓库地址已保存')),
                              );
                            } catch (error) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('$error')),
                                );
                              }
                            } finally {
                              if (mounted) {
                                setState(() {
                                  _savingRemote = false;
                                });
                              }
                            }
                          },
                    child: Text(_savingRemote ? '保存中...' : '保存远端地址'),
                  ),
                ),
              ],
            ),
          ),
          _Section(
            title: 'SSH 公钥',
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: !syncConfigEnabled || _preparingSsh
                    ? null
                    : () async {
                        setState(() {
                          _preparingSsh = true;
                        });
                        try {
                          final publicKey = await widget.onPrepareSshKey(
                            _remoteUrlController.text.trim(),
                          );
                          if (!context.mounted) {
                            return;
                          }
                          if (publicKey == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('当前远端地址不是 SSH 仓库')),
                            );
                            return;
                          }
                          await showDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('SSH 公钥'),
                              content: SingleChildScrollView(
                                child: SelectableText(publicKey),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () {
                                    Clipboard.setData(
                                      ClipboardData(text: publicKey),
                                    );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('公钥已复制')),
                                    );
                                  },
                                  child: const Text('复制公钥'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('关闭'),
                                ),
                              ],
                            ),
                          );
                        } finally {
                          if (mounted) {
                            setState(() {
                              _preparingSsh = false;
                            });
                          }
                        }
                      },
                child: Text(_preparingSsh ? '准备中...' : '生成或查看 SSH 公钥'),
              ),
            ),
          ),
          _Section(
            title: '自动锁定',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<int?>(
                  value: widget.autoLockTimeoutMinutes,
                  decoration: const InputDecoration(labelText: '切到后台后锁定'),
                  onChanged: _updatingAutoLock || widget.busy
                      ? null
                      : (value) async {
                          setState(() {
                            _updatingAutoLock = true;
                          });
                          try {
                            await widget.onUpdateAutoLockTimeout(value);
                            if (!context.mounted) {
                              return;
                            }
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('自动锁定设置已保存')),
                            );
                          } catch (error) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(
                                context,
                              ).showSnackBar(SnackBar(content: Text('$error')));
                            }
                          } finally {
                            if (mounted) {
                              setState(() {
                                _updatingAutoLock = false;
                              });
                            }
                          }
                        },
                  items: const [
                    DropdownMenuItem<int?>(value: null, child: Text('关闭')),
                    DropdownMenuItem<int?>(value: 1, child: Text('1 分钟')),
                    DropdownMenuItem<int?>(value: 5, child: Text('5 分钟')),
                    DropdownMenuItem<int?>(value: 15, child: Text('15 分钟')),
                    DropdownMenuItem<int?>(value: 30, child: Text('30 分钟')),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '应用回到前台时根据后台停留时长判断是否需要锁定。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          _Section(
            title: '会话与数据',
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () {
                      widget.onLock();
                      Navigator.of(context).pop();
                    },
                    child: const Text('立即锁定'),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('确认重置'),
                          content: const Text(
                            '该操作会删除本地密码库、同步配置和 SSH 密钥，且不可恢复。',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('取消'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('确认删除'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        await widget.onResetAllData();
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                      }
                    },
                    child: const Text('重置本地数据'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
