import 'package:flutter/material.dart';

class SetupPage extends StatefulWidget {
  const SetupPage({super.key, required this.onSubmit});

  final Future<void> Function(String masterPassword, String repoPath) onSubmit;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _repoPathController = TextEditingController();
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
            TextField(controller: _passwordController, obscureText: true, decoration: const InputDecoration(labelText: '主密码')),
            const SizedBox(height: 12),
            TextField(controller: _repoPathController, decoration: const InputDecoration(labelText: '同步仓库本地路径')),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _submitting
                  ? null
                  : () async {
                      setState(() {
                        _submitting = true;
                      });
                      try {
                        await widget.onSubmit(_passwordController.text, _repoPathController.text.trim());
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
