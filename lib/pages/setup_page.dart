import 'package:flutter/material.dart';

class SetupPage extends StatefulWidget {
  const SetupPage({super.key, required this.onSubmit});

  final Future<void> Function(String masterPassword) onSubmit;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final TextEditingController _passwordController = TextEditingController();
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('初始化主密码')),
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
