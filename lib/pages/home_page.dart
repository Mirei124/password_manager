import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/password_entry.dart';
import '../models/sync_status.dart';
import '../services/git_sync_service.dart';

enum _EntrySortMode { createdAtDesc, appNameAsc }

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.entries,
    required this.busy,
    required this.syncStatus,
    required this.syncEnvironment,
    required this.isSyncSupportedOnCurrentPlatform,
    required this.onLock,
    required this.onSync,
    required this.onOpenSettings,
    required this.onCreateEntry,
    required this.onOpenEntry,
  });

  final List<PasswordEntry> entries;
  final bool busy;
  final SyncStatus syncStatus;
  final SyncEnvironment syncEnvironment;
  final bool isSyncSupportedOnCurrentPlatform;
  final VoidCallback onLock;
  final Future<void> Function() onSync;
  final Future<void> Function() onOpenSettings;
  final Future<void> Function() onCreateEntry;
  final Future<void> Function(PasswordEntry entry) onOpenEntry;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _searchController = TextEditingController();
  _EntrySortMode _sortMode = _EntrySortMode.createdAtDesc;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredEntries = widget.entries
        .where((entry) => entry.matches(_searchController.text))
        .toList();
    _sortEntries(filteredEntries);
    final statusColor = switch (widget.syncStatus.type) {
      SyncStatusType.success => Colors.green.shade700,
      SyncStatusType.failure => Colors.red.shade700,
      SyncStatusType.inProgress => Colors.orange.shade700,
      SyncStatusType.idle => Theme.of(context).colorScheme.primary,
    };
    final syncDisabled =
        widget.busy ||
        widget.syncStatus.type == SyncStatusType.inProgress ||
        !widget.syncEnvironment.ready;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Password Manager'),
        actions: [
          IconButton(
            onPressed: widget.onOpenSettings,
            icon: const Icon(Icons.tune),
            tooltip: '设置',
          ),
          IconButton(
            onPressed: widget.onLock,
            icon: const Icon(Icons.lock_outline),
            tooltip: '锁定',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: widget.onCreateEntry,
        label: const Text('新增'),
        icon: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: '搜索应用名、用户名或备注',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '同步状态',
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.syncEnvironment.ready
                                    ? widget.syncStatus.message
                                    : widget.syncEnvironment.message,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: statusColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.tonalIcon(
                          onPressed: syncDisabled
                              ? null
                              : () => widget.onSync(),
                          icon: const Icon(Icons.sync),
                          label: Text(
                            widget.syncEnvironment.ready
                                ? (widget.syncStatus.type ==
                                          SyncStatusType.inProgress
                                      ? '同步中'
                                      : '同步')
                                : '不可用',
                          ),
                        ),
                      ],
                    ),
                    if (!widget.isSyncSupportedOnCurrentPlatform ||
                        !widget.syncEnvironment.ready) ...[
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          widget.syncEnvironment.message,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text('排序', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(width: 12),
                  DropdownButton<_EntrySortMode>(
                    value: _sortMode,
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }
                      setState(() {
                        _sortMode = value;
                      });
                    },
                    items: const [
                      DropdownMenuItem(
                        value: _EntrySortMode.createdAtDesc,
                        child: Text('按添加时间'),
                      ),
                      DropdownMenuItem(
                        value: _EntrySortMode.appNameAsc,
                        child: Text('按应用名'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: filteredEntries.isEmpty
                    ? Center(
                        child: Text(
                          widget.entries.isEmpty ? '还没有任何密码条目' : '没有匹配的搜索结果',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      )
                    : ListView.separated(
                        itemCount: filteredEntries.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final entry = filteredEntries[index];
                          return Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            child: ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                              title: Text(
                                entry.appName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(entry.username),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: () => _copyPassword(entry.password),
                                    icon: const Icon(Icons.copy_rounded),
                                    tooltip: '复制密码',
                                  ),
                                  const Icon(Icons.chevron_right),
                                ],
                              ),
                              onTap: () => widget.onOpenEntry(entry),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _sortEntries(List<PasswordEntry> entries) {
    switch (_sortMode) {
      case _EntrySortMode.createdAtDesc:
        entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case _EntrySortMode.appNameAsc:
        entries.sort(
          (a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()),
        );
    }
  }

  void _copyPassword(String password) {
    Clipboard.setData(ClipboardData(text: password));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('密码已复制')));
  }
}
