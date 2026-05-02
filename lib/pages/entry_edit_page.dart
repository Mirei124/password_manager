import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../models/password_entry.dart';

class EntryEditPage extends StatefulWidget {
  const EntryEditPage({super.key, this.original});

  final PasswordEntry? original;

  @override
  State<EntryEditPage> createState() => _EntryEditPageState();
}

class _EntryEditPageState extends State<EntryEditPage> {
  late final TextEditingController _appController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _appController = TextEditingController(text: widget.original?.appName ?? '');
    _usernameController = TextEditingController(text: widget.original?.username ?? '');
    _passwordController = TextEditingController(text: widget.original?.password ?? '');
    _noteController = TextEditingController(text: widget.original?.note ?? '');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.original == null ? '新增条目' : '编辑条目')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(controller: _appController, decoration: const InputDecoration(labelText: '应用名')),
            TextField(controller: _usernameController, decoration: const InputDecoration(labelText: '用户名')),
            TextField(controller: _passwordController, decoration: const InputDecoration(labelText: '密码'), obscureText: true),
            TextField(controller: _noteController, decoration: const InputDecoration(labelText: '备注')),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                final now = DateTime.now().toUtc().toIso8601String();
                final existing = widget.original;
                final entry = PasswordEntry(
                  id: existing?.id ?? const Uuid().v4(),
                  appName: _appController.text,
                  username: _usernameController.text,
                  password: _passwordController.text,
                  note: _noteController.text,
                  createdAt: existing?.createdAt ?? now,
                  updatedAt: now,
                );
                Navigator.pop(context, entry);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }
}
