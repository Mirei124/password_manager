import 'package:flutter/material.dart';

import '../models/password_entry.dart';

typedef SaveEntryCallback =
    Future<void> Function({
      required String appName,
      required String username,
      required String password,
      required String note,
    });

class EntryEditPage extends StatefulWidget {
  const EntryEditPage({super.key, this.original, required this.onSave});

  final PasswordEntry? original;
  final SaveEntryCallback onSave;

  @override
  State<EntryEditPage> createState() => _EntryEditPageState();
}

class _EntryEditPageState extends State<EntryEditPage> {
  late final TextEditingController _appController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late final TextEditingController _noteController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _appController = TextEditingController(
      text: widget.original?.appName ?? '',
    );
    _usernameController = TextEditingController(
      text: widget.original?.username ?? '',
    );
    _passwordController = TextEditingController(
      text: widget.original?.password ?? '',
    );
    _noteController = TextEditingController(text: widget.original?.note ?? '');
  }

  @override
  void dispose() {
    _appController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.original == null ? '新增条目' : '编辑条目')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _appController,
            decoration: const InputDecoration(labelText: '应用名'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _usernameController,
            decoration: const InputDecoration(labelText: '用户名'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _passwordController,
            decoration: const InputDecoration(labelText: '密码'),
            obscureText: true,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(labelText: '备注'),
            minLines: 3,
            maxLines: 5,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving
                ? null
                : () async {
                    setState(() {
                      _saving = true;
                    });
                    try {
                      await widget.onSave(
                        appName: _appController.text,
                        username: _usernameController.text,
                        password: _passwordController.text,
                        note: _noteController.text,
                      );
                      if (!context.mounted) {
                        return;
                      }
                      Navigator.of(context).pop();
                    } catch (error) {
                      if (!context.mounted) {
                        return;
                      }
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('$error')));
                    } finally {
                      if (mounted) {
                        setState(() {
                          _saving = false;
                        });
                      }
                    }
                  },
            child: Text(_saving ? '保存中...' : '保存'),
          ),
        ],
      ),
    );
  }
}
