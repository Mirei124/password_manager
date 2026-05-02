import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.initialRepoPath,
    required this.onSaveRepoPath,
    required this.onPrepareSshKey,
    required this.onChangeMasterPassword,
  });

  final String initialRepoPath;
  final Future<void> Function(String repoPath) onSaveRepoPath;
  final Future<String?> Function(String repoPath) onPrepareSshKey;
  final Future<void> Function(String newMasterPassword) onChangeMasterPassword;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _repoPathController;
  final TextEditingController _masterPasswordController = TextEditingController();

  bool _savingRepo = false;
  bool _changingMasterPassword = false;
  bool _preparingSsh = false;

  @override
  void initState() {
    super.initState();
    _repoPathController = TextEditingController(text: widget.initialRepoPath);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('主密码设置'),
          const SizedBox(height: 8),
          TextField(
            controller: _masterPasswordController,
            obscureText: true,
            decoration: const InputDecoration(labelText: '新主密码'),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _changingMasterPassword
                ? null
                : () async {
                    setState(() {
                      _changingMasterPassword = true;
                    });
                    try {
                      if (_masterPasswordController.text.isEmpty) {
                        throw Exception('主密码不能为空');
                      }
                      await widget.onChangeMasterPassword(_masterPasswordController.text);
                      if (!context.mounted) {
                        return;
                      }
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('主密码已更新')));
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                      }
                    } finally {
                      if (mounted) {
                        setState(() {
                          _changingMasterPassword = false;
                        });
                      }
                    }
                  },
            child: const Text('更新主密码'),
          ),
          const SizedBox(height: 24),
          const Text('仓库地址设置'),
          const SizedBox(height: 8),
          TextField(
            controller: _repoPathController,
            decoration: const InputDecoration(labelText: '仓库地址（http/ssh）或本地路径'),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _savingRepo
                ? null
                : () async {
                    setState(() {
                      _savingRepo = true;
                    });
                    try {
                      await widget.onSaveRepoPath(_repoPathController.text.trim());
                      if (!context.mounted) {
                        return;
                      }
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('仓库地址已保存')));
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                      }
                    } finally {
                      if (mounted) {
                        setState(() {
                          _savingRepo = false;
                        });
                      }
                    }
                  },
            child: const Text('保存仓库地址'),
          ),
          const SizedBox(height: 24),
          const Text('SSH 密钥'),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _preparingSsh
                ? null
                : () async {
                    setState(() {
                      _preparingSsh = true;
                    });
                    try {
                      final publicKey = await widget.onPrepareSshKey(_repoPathController.text.trim());
                      if (!context.mounted) {
                        return;
                      }
                      if (publicKey == null) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('当前仓库地址不是 SSH 协议')));
                        return;
                      }
                      await showDialog<void>(
                        context: context,
                        builder: (context) {
                          return AlertDialog(
                            title: const Text('SSH 公钥'),
                            content: SingleChildScrollView(child: SelectableText(publicKey)),
                            actions: [
                              TextButton(
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: publicKey));
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('公钥已复制')));
                                },
                                child: const Text('复制公钥'),
                              ),
                              TextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭')),
                            ],
                          );
                        },
                      );
                    } finally {
                      if (mounted) {
                        setState(() {
                          _preparingSsh = false;
                        });
                      }
                    }
                  },
            child: const Text('生成/查看 SSH 公钥'),
          ),
        ],
      ),
    );
  }
}
