import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SetupPage extends StatefulWidget {
  const SetupPage({super.key, required this.onSubmit, required this.onPrepareSshKey});

  final Future<void> Function(String masterPassword, String repoPath, String privateKey, String publicKey) onSubmit;
  final Future<SshPrepareResult?> Function(String repoPath) onPrepareSshKey;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _repoPathController = TextEditingController();
  final TextEditingController _privateKeyController = TextEditingController();
  final TextEditingController _publicKeyController = TextEditingController();
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('初始化')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('请在首次启动时设置主密码和同步仓库路径。'),
            const SizedBox(height: 12),
            if (_submitting) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              const Text('正在校验仓库并初始化，请稍候...'),
              const SizedBox(height: 12),
            ],
            TextField(controller: _passwordController, obscureText: false, decoration: const InputDecoration(labelText: '主密码')),
            const SizedBox(height: 12),
            TextField(controller: _repoPathController, decoration: const InputDecoration(labelText: '同步仓库本地路径')),
            const SizedBox(height: 12),
            TextField(
              controller: _privateKeyController,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'SSH 私钥（可选）'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _publicKeyController,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'SSH 公钥（可选）'),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _submitting
                  ? null
                  : () async {
                      setState(() {
                        _submitting = true;
                      });
                      try {
                        final repoPath = _repoPathController.text.trim();
                        final sshPrepare = await widget.onPrepareSshKey(repoPath);
                        if (sshPrepare != null) {
                          if (!context.mounted) {
                            return;
                          }
                          final continueSetup = await showDialog<bool>(
                            context: context,
                            builder: (context) {
                              return AlertDialog(
                                title: const Text('请先配置 SSH 公钥'),
                                content: SingleChildScrollView(
                                  child: SelectableText(
                                    '请将以下公钥添加到对应 Git 服务器后再继续：\n\n${sshPrepare.publicKey}',
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(text: sshPrepare.publicKey));
                                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('公钥已复制')));
                                    },
                                    child: const Text('复制公钥'),
                                  ),
                                  TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
                                  TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('已配置，继续')),
                                ],
                              );
                            },
                          );
                          if (continueSetup != true) {
                            return;
                          }
                        }
                        await widget.onSubmit(
                          _passwordController.text,
                          repoPath,
                          _privateKeyController.text.trim(),
                          _publicKeyController.text.trim(),
                        );
                      } finally {
                        if (mounted) {
                          setState(() {
                            _submitting = false;
                          });
                        }
                      }
                    },
              child: const Text('创建'),
            ),
          ],
        ),
      ),
    );
  }
}

class SshPrepareResult {
  const SshPrepareResult({required this.publicKey, required this.generatedNow});

  final String publicKey;
  final bool generatedNow;
}
