import 'package:flutter/material.dart';

import '../models/entry_action_result.dart';
import '../models/password_entry.dart';
import 'entry_detail_page.dart';
import 'entry_edit_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.entries,
    required this.syncMessage,
    required this.onSaveEntries,
    required this.onLock,
    required this.onConfigureRepo,
    required this.onSync,
  });

  final List<PasswordEntry> entries;
  final String syncMessage;
  final Future<void> Function(List<PasswordEntry> entries) onSaveEntries;
  final VoidCallback onLock;
  final Future<void> Function() onConfigureRepo;
  final Future<void> Function() onSync;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _searchController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final keyword = _searchController.text.trim().toLowerCase();
    final filtered = widget.entries.where((entry) {
      return entry.appName.toLowerCase().contains(keyword) || entry.username.toLowerCase().contains(keyword);
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    return Scaffold(
      appBar: AppBar(
        title: const Text('密码管理器'),
        actions: [
          IconButton(onPressed: widget.onConfigureRepo, icon: const Icon(Icons.settings), tooltip: '同步配置'),
          IconButton(onPressed: widget.onSync, icon: const Icon(Icons.sync), tooltip: '同步'),
          IconButton(onPressed: widget.onLock, icon: const Icon(Icons.lock), tooltip: '锁定'),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final entry = await Navigator.push<PasswordEntry>(
            context,
            MaterialPageRoute(builder: (_) => const EntryEditPage()),
          );
          if (entry == null) {
            return;
          }
          await widget.onSaveEntries([...widget.entries, entry]);
        },
        child: const Icon(Icons.add),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              decoration: const InputDecoration(labelText: '搜索（应用名/用户名）'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('同步状态: '),
                Expanded(child: Text(widget.syncMessage, maxLines: 2, overflow: TextOverflow.ellipsis)),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final entry = filtered[index];
                  return Card(
                    child: ListTile(
                      title: Text(entry.appName),
                      subtitle: Text(entry.username),
                      onTap: () async {
                        final result = await Navigator.push<EntryActionResult>(
                          context,
                          MaterialPageRoute(builder: (_) => EntryDetailPage(entry: entry)),
                        );
                        if (result == null) {
                          return;
                        }
                        if (result.deleted) {
                          await widget.onSaveEntries(widget.entries.where((e) => e.id != entry.id).toList());
                          return;
                        }
                        if (result.updatedEntry != null) {
                          final next = widget.entries.map((e) => e.id == entry.id ? result.updatedEntry! : e).toList();
                          await widget.onSaveEntries(next);
                        }
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
