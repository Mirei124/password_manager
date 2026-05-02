import 'package:flutter/material.dart';

class UnlockPage extends StatefulWidget {
  const UnlockPage({super.key, required this.onSubmit, required this.onResetAllData});

  final Future<void> Function(String masterPassword) onSubmit;
  final Future<void> Function() onResetAllData;

  @override
  State<UnlockPage> createState() => _UnlockPageState();
}

class _UnlockPageState extends State<UnlockPage> {
  final TextEditingController _passwordController = TextEditingController();
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('解锁')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(controller: _passwordController, obscureText: true, decoration: const InputDecoration(labelText: '主密码')),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _submitting
                  ? null
                  : () async {
                      setState(() {
                        _submitting = true;
                      });
                      try {
                        await widget.onSubmit(_passwordController.text);
                      } catch (_) {
                        if (!context.mounted) {
                          return;
                        }
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('主密码错误或数据损坏')));
                      } finally {
                        if (mounted) {
                          setState(() {
                            _submitting = false;
                          });
                        }
                      }
                    },
              child: const Text('解锁'),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('确认重置'),
                    content: const Text('该操作将删除所有本地数据（密码库、仓库配置、SSH密钥），且不可恢复。'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
                      TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('确认删除')),
                    ],
                  ),
                );
                if (confirm == true) {
                  await widget.onResetAllData();
                  if (!context.mounted) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('所有数据已删除')));
                }
              },
              child: const Text('重置所有数据'),
            ),
          ],
        ),
      ),
    );
  }
}
