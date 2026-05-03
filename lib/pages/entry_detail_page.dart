import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/password_entry.dart';

class EntryDetailPage extends StatefulWidget {
  const EntryDetailPage({
    super.key,
    required this.entry,
    required this.onEdit,
    required this.onDelete,
  });

  final PasswordEntry entry;
  final Future<void> Function() onEdit;
  final Future<void> Function() onDelete;

  @override
  State<EntryDetailPage> createState() => _EntryDetailPageState();
}

class _EntryDetailPageState extends State<EntryDetailPage> {
  bool _showPassword = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    return Scaffold(
      appBar: AppBar(
        title: Text(entry.appName),
        actions: [
          IconButton(
            onPressed: () async {
              await widget.onEdit();
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
            icon: const Icon(Icons.edit),
          ),
          IconButton(
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('确认删除'),
                  content: const Text('删除后不可恢复。'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('删除'),
                    ),
                  ],
                ),
              );
              if (confirmed == true) {
                await widget.onDelete();
                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              }
            },
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _DetailCard(label: '应用名', value: entry.appName),
          _DetailCard(
            label: '用户名',
            value: entry.username,
            trailing: TextButton(
              onPressed: () => _copy(context, entry.username, '用户名已复制'),
              child: const Text('复制'),
            ),
          ),
          _DetailCard(
            label: '密码',
            value: _showPassword ? entry.password : '••••••••',
            trailing: Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    _showPassword = !_showPassword;
                  }),
                  child: Text(_showPassword ? '隐藏' : '显示'),
                ),
                TextButton(
                  onPressed: () => _copy(context, entry.password, '密码已复制'),
                  child: const Text('复制'),
                ),
              ],
            ),
          ),
          _DetailCard(
            label: '备注',
            value: entry.note.isEmpty ? '无' : entry.note,
          ),
          _DetailCard(label: '更新时间', value: entry.updatedAt),
        ],
      ),
    );
  }

  void _copy(BuildContext context, String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.label, required this.value, this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 10),
            Text(value),
            if (trailing != null) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: trailing),
            ],
          ],
        ),
      ),
    );
  }
}
