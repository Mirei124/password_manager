import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

void main() {
  runApp(const PasswordManagerApp());
}

class PasswordManagerApp extends StatelessWidget {
  const PasswordManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Password Manager',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
      home: const AppRoot(),
    );
  }
}

class AppRoot extends StatefulWidget {
  const AppRoot({super.key});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  final VaultService _vaultService = VaultService();
  final GitSyncService _gitSyncService = GitSyncService();

  bool _loading = true;
  bool _needsSetup = false;
  List<PasswordEntry> _entries = [];
  String _syncMessage = '未同步';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _vaultService.init();
    final hasVault = await _vaultService.vaultExists();
    setState(() {
      _needsSetup = !hasVault;
      _loading = false;
    });
  }

  Future<void> _setup(String masterPassword) async {
    await _vaultService.createVault(masterPassword);
    final data = await _vaultService.unlock(masterPassword);
    setState(() {
      _needsSetup = false;
      _entries = data.entries;
    });
  }

  Future<void> _unlock(String masterPassword) async {
    final data = await _vaultService.unlock(masterPassword);
    setState(() {
      _entries = data.entries;
    });
  }

  Future<void> _saveEntries(List<PasswordEntry> entries) async {
    final data = VaultData(version: 1, entries: entries, lastModifiedAt: DateTime.now().toUtc().toIso8601String(), deviceId: _vaultService.deviceId);
    await _vaultService.save(data);
    setState(() {
      _entries = entries;
    });
  }

  void _lock() {
    _vaultService.lock();
    setState(() {
      _entries = [];
    });
  }

  Future<void> _configureRepo() async {
    final controller = TextEditingController(text: await _gitSyncService.getRepoPath());
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('配置 Git 仓库路径'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: '本地仓库绝对路径'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
            TextButton(
              onPressed: () async {
                final ok = await _gitSyncService.validateRepo(controller.text.trim());
                if (!ok) {
                  if (!context.mounted) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无效 Git 仓库路径')));
                  return;
                }
                await _gitSyncService.setRepoPath(controller.text.trim());
                if (!context.mounted) {
                  return;
                }
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('仓库路径已保存')));
              },
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _sync() async {
    final masterPassword = _vaultService.masterPassword;
    if (masterPassword == null) {
      return;
    }
    setState(() {
      _syncMessage = '同步中...';
    });

    final result = await _gitSyncService.sync(
      localVaultFile: _vaultService.vaultFile,
      onConflict: (repoPath, vaultRelativePath) async {
        if (!mounted) {
          return ConflictChoice.cancel;
        }
        final choice = await showDialog<ConflictChoice>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('检测到冲突'),
              content: Text('文件冲突：$vaultRelativePath\n请选择处理方式。'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, ConflictChoice.cancel), child: const Text('取消')),
                TextButton(onPressed: () => Navigator.pop(context, ConflictChoice.keepLocal), child: const Text('保留本地')),
                TextButton(onPressed: () => Navigator.pop(context, ConflictChoice.useRemote), child: const Text('采用远端')),
              ],
            );
          },
        );
        return choice ?? ConflictChoice.cancel;
      },
    );

    if (result.success) {
      setState(() {
        _syncMessage = '同步成功 ${DateTime.now()}';
      });
    } else {
      setState(() {
        _syncMessage = '同步失败: ${result.message}';
      });
    }

    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_syncMessage)));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_needsSetup) {
      return SetupPage(onSubmit: _setup);
    }

    if (_vaultService.masterPassword == null) {
      return UnlockPage(onSubmit: _unlock);
    }

    return HomePage(
      entries: _entries,
      syncMessage: _syncMessage,
      onSaveEntries: _saveEntries,
      onLock: _lock,
      onConfigureRepo: _configureRepo,
      onSync: _sync,
    );
  }
}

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

class EntryActionResult {
  const EntryActionResult({this.updatedEntry, this.deleted = false});

  final PasswordEntry? updatedEntry;
  final bool deleted;
}

class PasswordEntry {
  const PasswordEntry({
    required this.id,
    required this.appName,
    required this.username,
    required this.password,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String appName;
  final String username;
  final String password;
  final String note;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'appName': appName,
        'username': username,
        'password': password,
        'note': note,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  static PasswordEntry fromJson(Map<String, dynamic> json) {
    return PasswordEntry(
      id: json['id'] as String,
      appName: json['appName'] as String,
      username: json['username'] as String,
      password: json['password'] as String,
      note: json['note'] as String? ?? '',
      createdAt: json['createdAt'] as String,
      updatedAt: json['updatedAt'] as String,
    );
  }
}

class VaultData {
  const VaultData({
    required this.version,
    required this.entries,
    required this.lastModifiedAt,
    required this.deviceId,
  });

  final int version;
  final List<PasswordEntry> entries;
  final String lastModifiedAt;
  final String deviceId;

  Map<String, dynamic> toJson() => {
        'version': version,
        'entries': entries.map((e) => e.toJson()).toList(),
        'meta': {'lastModifiedAt': lastModifiedAt, 'deviceId': deviceId},
      };

  static VaultData fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>;
    return VaultData(
      version: json['version'] as int,
      entries: (json['entries'] as List).map((e) => PasswordEntry.fromJson(e as Map<String, dynamic>)).toList(),
      lastModifiedAt: meta['lastModifiedAt'] as String,
      deviceId: meta['deviceId'] as String,
    );
  }
}

class VaultService {
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Pbkdf2 _pbkdf2 = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 120000, bits: 256);

  late File vaultFile;
  late String deviceId;
  String? masterPassword;

  Future<void> init() async {
    final dir = await getApplicationDocumentsDirectory();
    vaultFile = File('${dir.path}/vault.enc');
    final prefs = await SharedPreferences.getInstance();
    deviceId = prefs.getString('device_id') ?? const Uuid().v4();
    await prefs.setString('device_id', deviceId);
  }

  Future<bool> vaultExists() async {
    return vaultFile.exists();
  }

  Future<void> createVault(String password) async {
    masterPassword = password;
    final data = VaultData(version: 1, entries: const [], lastModifiedAt: DateTime.now().toUtc().toIso8601String(), deviceId: deviceId);
    await save(data);
  }

  Future<VaultData> unlock(String password) async {
    final raw = jsonDecode(await vaultFile.readAsString()) as Map<String, dynamic>;
    final salt = base64Decode(raw['salt'] as String);
    final nonce = base64Decode(raw['nonce'] as String);
    final cipherText = base64Decode(raw['cipherText'] as String);
    final macBytes = base64Decode(raw['mac'] as String);

    final key = await _deriveKey(password, salt);
    final secretBox = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    final plainBytes = await _aesGcm.decrypt(secretBox, secretKey: key);

    masterPassword = password;
    final jsonMap = jsonDecode(utf8.decode(plainBytes)) as Map<String, dynamic>;
    return VaultData.fromJson(jsonMap);
  }

  Future<void> save(VaultData data) async {
    final password = masterPassword;
    if (password == null) {
      throw StateError('Vault is locked');
    }
    final salt = _randomBytes(16);
    final nonce = _randomBytes(12);
    final key = await _deriveKey(password, salt);
    final plainBytes = utf8.encode(jsonEncode(data.toJson()));
    final secretBox = await _aesGcm.encrypt(plainBytes, secretKey: key, nonce: nonce);

    final fileBody = {
      'formatVersion': 1,
      'kdf': {
        'name': 'PBKDF2-HMAC-SHA256',
        'iterations': 120000,
        'bits': 256,
      },
      'salt': base64Encode(salt),
      'nonce': base64Encode(secretBox.nonce),
      'cipherText': base64Encode(secretBox.cipherText),
      'mac': base64Encode(secretBox.mac.bytes),
    };

    final temp = File('${vaultFile.path}.tmp');
    await temp.writeAsString(jsonEncode(fileBody), flush: true);
    if (await vaultFile.exists()) {
      await vaultFile.delete();
    }
    await temp.rename(vaultFile.path);
  }

  Future<SecretKey> _deriveKey(String password, List<int> salt) async {
    return _pbkdf2.deriveKeyFromPassword(password: password, nonce: salt);
  }

  List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  void lock() {
    masterPassword = null;
  }
}

enum ConflictChoice { keepLocal, useRemote, cancel }

class SyncResult {
  const SyncResult(this.success, this.message);

  final bool success;
  final String message;

  static const successResult = SyncResult(true, 'ok');
  static SyncResult fail(String message) => SyncResult(false, message);
}

class GitSyncService {
  static const String _repoPathKey = 'repo_path';
  static const String _vaultRelativePath = 'data/vault.enc';

  Future<String?> getRepoPath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_repoPathKey);
  }

  Future<void> setRepoPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_repoPathKey, path);
  }

  Future<bool> validateRepo(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) {
      return false;
    }
    return Directory('$path/.git').exists();
  }

  Future<SyncResult> sync({
    required File localVaultFile,
    required Future<ConflictChoice> Function(String repoPath, String vaultRelativePath) onConflict,
  }) async {
    final repoPath = await getRepoPath();
    if (repoPath == null || repoPath.isEmpty) {
      return SyncResult.fail('未配置 Git 仓库路径');
    }
    if (!await validateRepo(repoPath)) {
      return SyncResult.fail('Git 仓库路径无效');
    }

    final repoVault = File('$repoPath/$_vaultRelativePath');
    await repoVault.parent.create(recursive: true);

    final pull = await _runGit(repoPath, ['pull', '--rebase']);
    if (pull.exitCode != 0) {
      final status = await _runGit(repoPath, ['status', '--porcelain']);
      final hasVaultConflict = status.stdout.toString().split('\n').any((line) => line.startsWith('UU $_vaultRelativePath'));
      if (!hasVaultConflict) {
        return SyncResult.fail('pull 失败: ${pull.stderr}');
      }

      final choice = await onConflict(repoPath, _vaultRelativePath);
      if (choice == ConflictChoice.cancel) {
        return SyncResult.fail('用户取消冲突处理');
      }

      final checkoutArg = choice == ConflictChoice.keepLocal ? '--ours' : '--theirs';
      final checkout = await _runGit(repoPath, ['checkout', checkoutArg, _vaultRelativePath]);
      if (checkout.exitCode != 0) {
        return SyncResult.fail('冲突处理失败: ${checkout.stderr}');
      }
      final add = await _runGit(repoPath, ['add', _vaultRelativePath]);
      if (add.exitCode != 0) {
        return SyncResult.fail('冲突 add 失败: ${add.stderr}');
      }
      final rebaseContinue = await _runGit(repoPath, ['rebase', '--continue']);
      if (rebaseContinue.exitCode != 0) {
        return SyncResult.fail('rebase continue 失败: ${rebaseContinue.stderr}');
      }
    }

    await repoVault.writeAsBytes(await localVaultFile.readAsBytes(), flush: true);

    final addVault = await _runGit(repoPath, ['add', _vaultRelativePath]);
    if (addVault.exitCode != 0) {
      return SyncResult.fail('git add 失败: ${addVault.stderr}');
    }

    final commit = await _runGit(repoPath, ['commit', '-m', 'sync vault']);
    if (commit.exitCode != 0) {
      final stderr = commit.stderr.toString();
      final stdout = commit.stdout.toString();
      if (!stderr.contains('nothing to commit') && !stdout.contains('nothing to commit')) {
        return SyncResult.fail('git commit 失败: $stderr');
      }
    }

    final push = await _runGit(repoPath, ['push']);
    if (push.exitCode != 0) {
      return SyncResult.fail('git push 失败: ${push.stderr}');
    }

    return SyncResult.successResult;
  }

  Future<ProcessResult> _runGit(String repoPath, List<String> args) {
    return Process.run('git', args, workingDirectory: repoPath, environment: {'GIT_EDITOR': 'true'});
  }
}
