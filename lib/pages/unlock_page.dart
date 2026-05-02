import 'package:flutter/material.dart';

class UnlockPage extends StatefulWidget {
  const UnlockPage({super.key, required this.onSubmit});

  final Future<void> Function(String masterPassword) onSubmit;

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
          ],
        ),
      ),
    );
  }
}
