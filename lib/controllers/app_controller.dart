import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/password_entry.dart';
import '../models/sync_status.dart';
import '../models/vault_data.dart';
import '../services/git_sync_service.dart';
import '../services/vault_service.dart';

enum AppStage { loading, setup, locked, unlocked }

class AppController extends ChangeNotifier {
  AppController({VaultService? vaultService, GitSyncService? gitSyncService})
    : _vaultService = vaultService ?? VaultService(),
      _gitSyncService = gitSyncService ?? GitSyncService();

  final VaultService _vaultService;
  final GitSyncService _gitSyncService;

  AppStage _stage = AppStage.loading;
  VaultData? _vaultData;
  SyncStatus _syncStatus = SyncStatus.idle();
  SyncEnvironment _syncEnvironment = const SyncEnvironment(
    ready: false,
    message: '同步环境未检查',
  );
  String? _remoteUrl;
  bool _busy = false;

  AppStage get stage => _stage;
  bool get busy => _busy;
  SyncStatus get syncStatus => _syncStatus;
  SyncEnvironment get syncEnvironment => _syncEnvironment;
  String get remoteUrl => _remoteUrl ?? '';
  bool get isSyncSupportedOnCurrentPlatform =>
      _gitSyncService.isSyncSupportedOnCurrentPlatform;
  bool get hasUnlockedVault =>
      _vaultService.masterPassword != null && _vaultData != null;
  List<PasswordEntry> get entries {
    final data = _vaultData;
    if (data == null) {
      return const [];
    }
    final sorted = data.entries.where((entry) => !entry.isDeleted).toList();
    sorted.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return sorted;
  }

  Future<void> initialize() async {
    _setBusy(true);
    try {
      await _vaultService.init();
      _remoteUrl = await _gitSyncService.getRemoteUrl();
      _syncEnvironment = await _gitSyncService.checkRuntimeDependencies();
      final exists = await _vaultService.vaultExists();
      _stage = exists ? AppStage.locked : AppStage.setup;
    } catch (error) {
      _syncStatus = SyncStatus.failure('启动失败: $error');
      _syncEnvironment = const SyncEnvironment(
        ready: false,
        message: '同步环境初始化失败',
      );
      _stage = AppStage.setup;
    }
    _setBusy(false, notify: true);
  }

  Future<void> createVault(String masterPassword) async {
    final password = masterPassword.trim();
    if (password.isEmpty) {
      throw Exception('主密码不能为空');
    }
    _setBusy(true);
    await _vaultService.createVault(password);
    _vaultData = VaultData.empty(deviceId: _vaultService.deviceId);
    _stage = AppStage.unlocked;
    _syncStatus = SyncStatus.idle('密码库已创建，尚未同步');
    _setBusy(false, notify: true);
  }

  Future<void> unlock(String masterPassword) async {
    final password = masterPassword.trim();
    if (password.isEmpty) {
      throw Exception('主密码不能为空');
    }
    _setBusy(true);
    final data = await _vaultService.unlock(password);
    _vaultData = data;
    _stage = AppStage.unlocked;
    _setBusy(false, notify: true);
  }

  Future<void> saveEntry({
    PasswordEntry? existing,
    required String appName,
    required String username,
    required String password,
    required String note,
  }) async {
    final currentData = _requireVaultData();
    final now = DateTime.now().toUtc().toIso8601String();
    final normalizedAppName = appName.trim();
    final normalizedUsername = username.trim();
    final normalizedPassword = password.trim();
    if (normalizedAppName.isEmpty ||
        normalizedUsername.isEmpty ||
        normalizedPassword.isEmpty) {
      throw Exception('应用名、用户名和密码不能为空');
    }

    final entry = PasswordEntry(
      id: existing?.id ?? const Uuid().v4(),
      appName: normalizedAppName,
      username: normalizedUsername,
      password: normalizedPassword,
      note: note.trim(),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      deletedAt: null,
    );

    final nextEntries = existing == null
        ? [...currentData.entries, entry]
        : currentData.entries
              .map((item) => item.id == existing.id ? entry : item)
              .toList();
    await _saveEntries(nextEntries);
  }

  Future<void> deleteEntry(String id) async {
    final currentData = _requireVaultData();
    final now = DateTime.now().toUtc().toIso8601String();
    final nextEntries = currentData.entries
        .map(
          (entry) => entry.id == id
              ? entry.copyWith(updatedAt: now, deletedAt: now)
              : entry,
        )
        .toList();
    await _saveEntries(nextEntries);
  }

  Future<void> changeMasterPassword(String newPassword) async {
    final currentData = _requireVaultData();
    final password = newPassword.trim();
    if (password.isEmpty) {
      throw Exception('新主密码不能为空');
    }
    _setBusy(true);
    await _vaultService.changeMasterPassword(password, currentData);
    _setBusy(false, notify: true);
  }

  Future<String?> prepareSshPublicKey(String repoUrl) async {
    final prepared = await _gitSyncService.prepareSshKeyForRepo(repoUrl.trim());
    return prepared?.publicKey;
  }

  Future<void> saveRemoteUrl(String value) async {
    _setBusy(true);
    await _gitSyncService.setRemoteUrl(value);
    _remoteUrl = await _gitSyncService.getRemoteUrl();
    _setBusy(false, notify: true);
  }

  Future<void> sync() async {
    final currentData = _requireVaultData();
    _syncEnvironment = await _gitSyncService.checkRuntimeDependencies();
    if (!_syncEnvironment.ready) {
      _syncStatus = SyncStatus.failure(_syncEnvironment.message);
      notifyListeners();
      return;
    }

    _syncStatus = SyncStatus.inProgress();
    notifyListeners();
    await _vaultService.save(currentData);
    final pullResult = await _gitSyncService.pullRemoteVault();
    if (!pullResult.success) {
      _syncStatus = SyncStatus.failure(pullResult.message);
      notifyListeners();
      return;
    }

    var mergedData = currentData;
    final remoteVaultFile = pullResult.remoteVaultFile;
    if (remoteVaultFile != null) {
      final remoteData = await _vaultService.readVaultFile(remoteVaultFile);
      mergedData = VaultData.mergeByIdentity(
        local: currentData,
        remote: remoteData,
        deviceId: _vaultService.deviceId,
      ).copyWith(
        lastModifiedAt: DateTime.now().toUtc().toIso8601String(),
      );
    }

    await _vaultService.save(mergedData);
    _vaultData = mergedData;

    final pushResult = await _gitSyncService.pushLocalVault(
      localVaultFile: _vaultService.vaultFile,
    );
    _syncStatus = pushResult.success
        ? SyncStatus.success('${pushResult.message} ${DateTime.now().toLocal()}')
        : SyncStatus.failure(pushResult.message);
    notifyListeners();
  }

  void lock() {
    _vaultService.lock();
    _vaultData = null;
    _stage = AppStage.locked;
    notifyListeners();
  }

  Future<void> resetAllData() async {
    _setBusy(true);
    await _vaultService.deleteAllData();
    await _gitSyncService.clearRemoteUrl();
    await _gitSyncService.clearGeneratedKeysAndLocalRepos();
    _vaultData = null;
    _remoteUrl = null;
    _syncStatus = SyncStatus.idle();
    _syncEnvironment = await _gitSyncService.checkRuntimeDependencies();
    _stage = AppStage.setup;
    _setBusy(false, notify: true);
  }

  Future<void> _saveEntries(List<PasswordEntry> entries) async {
    final currentData = _requireVaultData();
    _setBusy(true);
    final nextData = currentData.copyWith(
      entries: entries,
      lastModifiedAt: DateTime.now().toUtc().toIso8601String(),
    );
    await _vaultService.save(nextData);
    _vaultData = nextData;
    _setBusy(false, notify: true);
  }

  VaultData _requireVaultData() {
    final data = _vaultData;
    if (data == null) {
      throw StateError('当前密码库未解锁');
    }
    return data;
  }

  void _setBusy(bool next, {bool notify = false}) {
    _busy = next;
    if (notify) {
      notifyListeners();
    }
  }
}
