import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:git_on_dart/git_on_dart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SyncResult {
  const SyncResult({required this.success, required this.message});

  final bool success;
  final String message;
}

class SshKeySetupResult {
  const SshKeySetupResult({
    required this.privateKeyPath,
    required this.publicKey,
    required this.generatedNow,
  });

  final String privateKeyPath;
  final String publicKey;
  final bool generatedNow;
}

class GitSyncService {
  GitSyncService({Directory? storageRootOverride})
    : _storageRootOverride = storageRootOverride;

  static const _remoteUrlKey = 'remote_repo_url';
  static const _vaultRelativePath = 'data/vault.enc';
  final Directory? _storageRootOverride;

  Future<String?> getRemoteUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_remoteUrlKey);
  }

  Future<void> setRemoteUrl(String value) async {
    final normalized = value.trim();
    final error = validateRemoteUrl(normalized);
    if (error != null) {
      throw FormatException(error);
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_remoteUrlKey, _normalizeRemoteUrl(normalized));
  }

  Future<void> clearRemoteUrl() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_remoteUrlKey);
  }

  String? validateRemoteUrl(String value) {
    if (value.isEmpty) {
      return '远端仓库地址不能为空';
    }
    if (_isRemoteRepoAddress(value)) {
      return null;
    }
    return '仅支持 http/https/ssh 远端仓库地址';
  }

  bool isSshRepoAddress(String value) {
    return _isSshAddress(value.trim());
  }

  Future<SshKeySetupResult?> prepareSshKeyForRepo(String repoAddress) async {
    if (!_isSshAddress(repoAddress.trim())) {
      return null;
    }

    final keyDir = await _sshKeyDir();
    await keyDir.create(recursive: true);

    final privateKeyFile = File('${keyDir.path}/id_ed25519');
    final publicKeyFile = File('${keyDir.path}/id_ed25519.pub');

    if (await privateKeyFile.exists() && await publicKeyFile.exists()) {
      return SshKeySetupResult(
        privateKeyPath: privateKeyFile.path,
        publicKey: await publicKeyFile.readAsString(),
        generatedNow: false,
      );
    }

    final keyPair = await _generateEd25519KeyPair();
    final privatePem = keyPair.toPem();
    final publicKey =
        'ssh-ed25519 ${base64Encode(keyPair.toPublicKey().encode())} password-manager';

    await privateKeyFile.writeAsString(privatePem, flush: true);
    await publicKeyFile.writeAsString(publicKey, flush: true);

    return SshKeySetupResult(
      privateKeyPath: privateKeyFile.path,
      publicKey: publicKey,
      generatedNow: true,
    );
  }

  Future<void> clearGeneratedKeysAndLocalRepos() async {
    final supportDir = await _appSupportDir();
    final sshDir = Directory('${supportDir.path}/ssh_keys');
    final repoDir = Directory('${supportDir.path}/sync_repos');
    if (await sshDir.exists()) {
      await sshDir.delete(recursive: true);
    }
    if (await repoDir.exists()) {
      await repoDir.delete(recursive: true);
    }
  }

  Future<SyncResult> sync({required File localVaultFile}) async {
    final remoteUrl = await getRemoteUrl();
    if (remoteUrl == null || remoteUrl.isEmpty) {
      return const SyncResult(success: false, message: '未配置远端仓库地址');
    }

    final credentials = await _buildCredentialsForUrl(remoteUrl);

    try {
      final localRepoPath = await _ensureLocalRepo(remoteUrl, credentials);
      final repo = await GitRepository.open(localRepoPath);
      await _configureRepositoryAuthor(repo);

      final pullResult = await PullOperation(
        repo,
      ).pull('origin', credentials: credentials);
      if (!pullResult.success && !_canIgnorePullFailure(pullResult.error)) {
        return SyncResult(
          success: false,
          message: '拉取失败: ${pullResult.error ?? 'unknown'}',
        );
      }

      final repoVault = File('$localRepoPath/$_vaultRelativePath');
      await repoVault.parent.create(recursive: true);
      await repoVault.writeAsBytes(
        await localVaultFile.readAsBytes(),
        flush: true,
      );

      await AddOperation(repo).add([_vaultRelativePath]);
      try {
        await CommitOperation(
          repo,
        ).commit('sync vault ${DateTime.now().toUtc().toIso8601String()}');
      } on GitException catch (error) {
        if (error.toString().contains('No changes staged for commit')) {
          return const SyncResult(success: true, message: '没有需要同步的本地改动');
        }
        return SyncResult(success: false, message: '提交失败: $error');
      }

      final pushResult = await PushOperation(
        repo,
      ).push('origin', credentials: credentials);
      if (!pushResult.success) {
        return SyncResult(
          success: false,
          message: '推送失败: ${pushResult.error ?? 'unknown'}',
        );
      }

      return const SyncResult(success: true, message: '同步完成');
    } catch (error) {
      return SyncResult(success: false, message: '同步失败: $error');
    }
  }

  bool _canIgnorePullFailure(String? message) {
    final value = message ?? '';
    return value.contains('Remote branch not found') ||
        value.contains('detached HEAD') ||
        value.contains('reference not found');
  }

  Future<String> _ensureLocalRepo(
    String remoteUrl,
    Credentials? credentials,
  ) async {
    final supportDir = await _appSupportDir();
    final repoRoot = Directory('${supportDir.path}/sync_repos');
    await repoRoot.create(recursive: true);

    final key = base64Url.encode(utf8.encode(remoteUrl)).replaceAll('=', '');
    final repoPath = '${repoRoot.path}/$key';
    final gitDir = Directory('$repoPath/.git');
    if (await gitDir.exists()) {
      return repoPath;
    }

    final repoDir = Directory(repoPath);
    if (await repoDir.exists()) {
      await repoDir.delete(recursive: true);
    }

    final cloneResult = await CloneOperation().clone(
      url: remoteUrl,
      path: repoPath,
      credentials: credentials,
    );
    if (cloneResult.success) {
      final repo = cloneResult.repository ?? await GitRepository.open(repoPath);
      await _configureRepositoryAuthor(repo);
      return repoPath;
    }

    if ((cloneResult.error ?? '').contains(
      'Could not determine default branch',
    )) {
      final repo = await GitRepository.init(repoPath);
      await RemoteManager(repo.gitDir).addRemote('origin', remoteUrl);
      await _configureRepositoryAuthor(repo);
      return repoPath;
    }

    throw Exception(cloneResult.error ?? '无法克隆远端仓库');
  }

  Future<void> _configureRepositoryAuthor(GitRepository repo) async {
    final config = await repo.config;
    config.set('user', 'name', 'Password Manager');
    config.set('user', 'email', 'password-manager@local');
    await config.save();
  }

  Future<Credentials?> _buildCredentialsForUrl(String url) async {
    if (!_isSshAddress(url)) {
      return null;
    }

    final prepared = await prepareSshKeyForRepo(url);
    if (prepared == null) {
      return null;
    }

    return SshCredentials(privateKeyPath: prepared.privateKeyPath);
  }

  bool _isRemoteRepoAddress(String value) {
    return value.startsWith('http://') ||
        value.startsWith('https://') ||
        value.startsWith('ssh://') ||
        RegExp(r'^[^@\s]+@[^:\s]+:.+').hasMatch(value);
  }

  bool _isSshAddress(String value) {
    return value.startsWith('ssh://') ||
        RegExp(r'^[^@\s]+@[^:\s]+:.+').hasMatch(value);
  }

  String _normalizeRemoteUrl(String value) {
    if (!value.startsWith('ssh://')) {
      return value;
    }
    final uri = Uri.parse(value);
    if (uri.port != 0) {
      return value;
    }
    return uri.replace(port: 22).toString();
  }

  Future<Directory> _sshKeyDir() async {
    final supportDir = await _appSupportDir();
    return Directory('${supportDir.path}/ssh_keys/default');
  }

  Future<OpenSSHEd25519KeyPair> _generateEd25519KeyPair() async {
    final keyPair = await Ed25519().newKeyPair();
    final privateKeyBytes = await keyPair.extractPrivateKeyBytes();
    final publicKeyBytes = (await keyPair.extractPublicKey()).bytes;
    return OpenSSHEd25519KeyPair(
      Uint8List.fromList(publicKeyBytes),
      Uint8List.fromList(<int>[...privateKeyBytes, ...publicKeyBytes]),
      'password-manager',
    );
  }

  Future<Directory> _appSupportDir() async {
    if (_storageRootOverride != null) {
      await _storageRootOverride.create(recursive: true);
      return _storageRootOverride;
    }
    return getApplicationSupportDirectory();
  }
}
