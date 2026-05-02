import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/entry_action_result.dart';
import '../models/password_entry.dart';
import 'entry_edit_page.dart';

class EntryDetailPage extends StatefulWidget {
  const EntryDetailPage({super.key, required this.entry});

  final PasswordEntry entry;

  @override
  State<EntryDetailPage> createState() => _EntryDetailPageState();
}

class _EntryDetailPageState extends State<EntryDetailPage> {
  bool _showPassword = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry.appName),
        actions: [
          IconButton(
            onPressed: () async {
              final updated = await Navigator.push<PasswordEntry>(
                context,
                MaterialPageRoute(builder: (_) => EntryEditPage(original: widget.entry)),
              );
              if (updated != null && context.mounted) {
                Navigator.pop(context, EntryActionResult(updatedEntry: updated));
              }
            },
            icon: const Icon(Icons.edit),
          ),
          IconButton(
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('确认删除'),
                  content: const Text('删除后不可恢复。'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
                    TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除')),
                  ],
                ),
              );
              if (confirm == true && context.mounted) {
                Navigator.pop(context, const EntryActionResult(deleted: true));
              }
            },
            icon: const Icon(Icons.delete),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText('应用名: ${widget.entry.appName}'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: SelectableText('用户名: ${widget.entry.username}')),
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: widget.entry.username));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('用户名已复制')));
                  },
                  child: const Text('复制'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: SelectableText('密码: ${_showPassword ? widget.entry.password : '******'}')),
                TextButton(onPressed: () => setState(() => _showPassword = !_showPassword), child: Text(_showPassword ? '隐藏' : '显示')),
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: widget.entry.password));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('密码已复制')));
                  },
                  child: const Text('复制'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText('备注: ${widget.entry.note}'),
          ],
        ),
      ),
    );
  }
}
