import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:git_on_dart/git_on_dart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ConflictChoice { keepLocal, useRemote, cancel }

class SyncResult {
  const SyncResult(this.success, this.message);

  final bool success;
  final String message;

  static const successResult = SyncResult(true, 'ok');
  static SyncResult fail(String message) => SyncResult(false, message);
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

class RepoValidationResult {
  const RepoValidationResult({required this.valid, this.error});

  final bool valid;
  final String? error;

  static const ok = RepoValidationResult(valid: true);
  static RepoValidationResult fail(String error) => RepoValidationResult(valid: false, error: error);
}

class GitSyncService {
  GitSyncService({Directory? storageRootOverride}) : _storageRootOverride = storageRootOverride;

  static const String _repoPathKey = 'repo_path';
  static const String _vaultRelativePath = 'data/vault.enc';
  final Directory? _storageRootOverride;

  Future<String?> getRepoPath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_repoPathKey);
  }

  Future<void> setRepoPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_repoPathKey, path);
  }

  Future<void> clearRepoPath() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_repoPathKey);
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

  Future<bool> validateRepo(String path) async {
    final result = await validateRepoWithMessage(path);
    return result.valid;
  }

  Future<RepoValidationResult> validateRepoWithMessage(String path) async {
    final value = path.trim();
    if (value.isEmpty) {
      return RepoValidationResult.fail('仓库地址不能为空');
    }
    if (_isRemoteRepoAddress(value)) {
      return _validateRemoteRepoConnection(_normalizeRemoteUrl(value));
    }
    final dir = Directory(value);
    if (!await dir.exists()) {
      return RepoValidationResult.fail('本地路径不存在: $value');
    }
    if (!await Directory('$value/.git').exists()) {
      return RepoValidationResult.fail('该路径不是 Git 仓库（缺少 .git）: $value');
    }
    return RepoValidationResult.ok;
  }

  bool isSshRepoAddress(String value) {
    return _isSshAddress(value.trim());
  }

  Future<SshKeySetupResult?> prepareSshKeyForRepo(String repoAddress) async {
    if (!_isSshAddress(repoAddress)) {
      return null;
    }
    final keyDir = await _sshKeyDir();
    await keyDir.create(recursive: true);
    final privateKeyFile = File('${keyDir.path}/id_ed25519');
    final publicKeyFile = File('${keyDir.path}/id_ed25519.pub');
    final legacyPrivateKeyFile = File('${keyDir.path}/id_rsa');
    final legacyPublicKeyFile = File('${keyDir.path}/id_rsa.pub');

    if (await privateKeyFile.exists() && await publicKeyFile.exists()) {
      return SshKeySetupResult(
        privateKeyPath: privateKeyFile.path,
        publicKey: await publicKeyFile.readAsString(),
        generatedNow: false,
      );
    }
    if (await legacyPrivateKeyFile.exists() && await legacyPublicKeyFile.exists()) {
      return SshKeySetupResult(
        privateKeyPath: legacyPrivateKeyFile.path,
        publicKey: await legacyPublicKeyFile.readAsString(),
        generatedNow: false,
      );
    }

    final sshPair = await _generateEd25519KeyPair();

    final privatePem = sshPair.toPem();
    final authorizedKey = 'ssh-ed25519 ${base64Encode(sshPair.toPublicKey().encode())} password-manager';

    await privateKeyFile.writeAsString(privatePem, flush: true);
    await publicKeyFile.writeAsString(authorizedKey, flush: true);

    return SshKeySetupResult(
      privateKeyPath: privateKeyFile.path,
      publicKey: authorizedKey,
      generatedNow: true,
    );
  }

  Future<void> saveSshKeysForRepo({
    required String repoAddress,
    required String privateKey,
    required String publicKey,
  }) async {
    if (!_isSshAddress(repoAddress)) {
      return;
    }
    final keyDir = await _sshKeyDir();
    await keyDir.create(recursive: true);
    final privateKeyFile = File('${keyDir.path}/id_ed25519');
    final publicKeyFile = File('${keyDir.path}/id_ed25519.pub');
    await privateKeyFile.writeAsString(privateKey, flush: true);
    await publicKeyFile.writeAsString(publicKey, flush: true);
  }

  Future<SyncResult> sync({
    required File localVaultFile,
    required Future<ConflictChoice> Function(String repoPath, String vaultRelativePath) onConflict,
  }) async {
    final repoPath = await getRepoPath();
    if (repoPath == null || repoPath.isEmpty) {
      return SyncResult.fail('未配置 Git 仓库路径');
    }
    final normalizedRepoPath = _normalizeRemoteUrl(repoPath);
    final localRepoPath = _isRemoteRepoAddress(normalizedRepoPath) ? await _ensureLocalRepoForRemote(normalizedRepoPath) : normalizedRepoPath;
    if (!await validateRepo(localRepoPath)) {
      return SyncResult.fail('Git 仓库路径无效');
    }

    final repoVault = File('$localRepoPath/$_vaultRelativePath');
    await repoVault.parent.create(recursive: true);

    try {
      final repo = await GitRepository.open(localRepoPath);
      final credentials = _isRemoteRepoAddress(normalizedRepoPath) ? await _buildCredentialsForUrl(normalizedRepoPath) : null;
      final pullOp = PullOperation(repo);
      final pullResult = await pullOp.pull('origin', credentials: credentials);
      if (!pullResult.success) {
        return SyncResult.fail('pull 失败: ${pullResult.error ?? 'unknown'}');
      }

      await repoVault.writeAsBytes(await localVaultFile.readAsBytes(), flush: true);

      final addOp = AddOperation(repo);
      await addOp.add(<String>[_vaultRelativePath]);

      final commitOp = CommitOperation(repo);
      try {
        await commitOp.commit('sync vault');
      } on GitException catch (e) {
        if (!e.toString().contains('No changes staged for commit')) {
          return SyncResult.fail('git commit 失败: $e');
        }
      }

      final pushOp = PushOperation(repo);
      final pushResult = await pushOp.push('origin', credentials: credentials);
      if (!pushResult.success) {
        return SyncResult.fail('git push 失败: ${pushResult.error ?? 'unknown'}');
      }
    } catch (e) {
      return SyncResult.fail('同步失败: $e');
    }

    return SyncResult.successResult;
  }

  bool _isRemoteRepoAddress(String value) {
    return value.startsWith('http://') ||
        value.startsWith('https://') ||
        value.startsWith('ssh://') ||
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

  Future<RepoValidationResult> _validateRemoteRepoConnection(String url) async {
    if (_isSshAddress(url)) {
      return _validateSshRemoteRepoConnection(url);
    }
    return _validateHttpRemoteRepoConnection(url);
  }

  Future<RepoValidationResult> _validateHttpRemoteRepoConnection(String url) async {
    final tempDir = await Directory.systemTemp.createTemp('pm_repo_validate_');
    try {
      final clone = await CloneOperation()
          .clone(
            url: url,
            path: tempDir.path,
            bare: true,
          )
          .timeout(const Duration(seconds: 15));
      if (clone.success) {
        return RepoValidationResult.ok;
      }
      final error = clone.error ?? '';
      if (error.contains('Could not determine default branch')) {
        // Remote is reachable but empty (no branches yet).
        return RepoValidationResult.ok;
      }
      return RepoValidationResult.fail('远端仓库连接失败: ${error.isEmpty ? 'unknown' : error}');
    } catch (e) {
      return RepoValidationResult.fail('远端仓库校验异常: $e');
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  }

  Future<RepoValidationResult> _validateSshRemoteRepoConnection(String url) async {
    final credentials = await _buildCredentialsForUrl(url);
    if (credentials is! SshCredentials) {
      return RepoValidationResult.fail('SSH 仓库缺少可用私钥凭据');
    }

    try {
      final sshUrl = _parseSshUrl(url);
      final privateKey = await File(credentials.privateKeyPath).readAsString();
      final socket = await SSHSocket.connect(
        sshUrl.host,
        sshUrl.port,
        timeout: const Duration(seconds: 10),
      );
      final client = SSHClient(
        socket,
        username: sshUrl.username,
        identities: [...SSHKeyPair.fromPem(privateKey, credentials.passphrase)],
      );
      try {
        final safePath = sshUrl.path.replaceAll("'", "'\"'\"'");
        final session = await client
            .execute("test -d '$safePath' && echo PM_REPO_OK")
            .timeout(const Duration(seconds: 10));
        final outputChunks = await session.stdout.toList().timeout(const Duration(seconds: 10));
        final output = utf8.decode(outputChunks.expand((x) => x).toList());
        if (output.contains('PM_REPO_OK')) {
          return RepoValidationResult.ok;
        }
        return RepoValidationResult.fail('SSH 可连接，但远端仓库路径不存在或不可访问: ${sshUrl.path}');
      } finally {
        client.close();
        await client.done.timeout(const Duration(seconds: 5));
      }
    } on TimeoutException {
      return RepoValidationResult.fail('SSH 仓库校验超时，请检查网络/端口/防火墙');
    } catch (e) {
      return RepoValidationResult.fail('SSH 仓库校验失败: $e');
    }
  }

  Future<String> _ensureLocalRepoForRemote(String remoteUrl) async {
    final supportDir = await _appSupportDir();
    final repoRoot = Directory('${supportDir.path}/sync_repos');
    await repoRoot.create(recursive: true);
    final key = base64Url.encode(utf8.encode(remoteUrl)).replaceAll('=', '');
    final localPath = '${repoRoot.path}/$key';

    if (await Directory('$localPath/.git').exists()) {
      return localPath;
    }

    final credentials = await _buildCredentialsForUrl(remoteUrl);
    final clone = await CloneOperation().clone(
      url: remoteUrl,
      path: localPath,
      bare: false,
      credentials: credentials,
    );
    if (!clone.success) {
      throw Exception('clone 失败: ${clone.error}');
    }
    return localPath;
  }

  Future<Credentials?> _buildCredentialsForUrl(String url) async {
    if (!_isSshAddress(url)) {
      return null;
    }
    final keyDir = await _sshKeyDir();
    final appKeyCandidates = <String>[
      '${keyDir.path}/id_ed25519',
      '${keyDir.path}/id_rsa',
    ];
    for (final keyPath in appKeyCandidates) {
      if (await File(keyPath).exists()) {
        return SshCredentials(privateKeyPath: keyPath);
      }
    }

    final prepared = await prepareSshKeyForRepo(url);
    if (prepared != null && await File(prepared.privateKeyPath).exists()) {
      return SshCredentials(privateKeyPath: prepared.privateKeyPath);
    }

    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) {
      return null;
    }
    final keyCandidates = <String>[
      '$home/.ssh/id_ed25519',
      '$home/.ssh/id_rsa',
    ];
    for (final keyPath in keyCandidates) {
      if (await File(keyPath).exists()) {
        return SshCredentials(privateKeyPath: keyPath);
      }
    }
    return null;
  }

  bool _isSshAddress(String value) {
    return value.startsWith('ssh://') || RegExp(r'^[^@\s]+@[^:\s]+:.+').hasMatch(value);
  }

  _SshUrlComponents _parseSshUrl(String url) {
    if (url.contains('@') && !url.startsWith('ssh://')) {
      final parts = url.split('@');
      final userPart = parts[0];
      final remaining = parts[1];
      final colonIndex = remaining.indexOf(':');
      final host = remaining.substring(0, colonIndex);
      final path = remaining.substring(colonIndex + 1);
      return _SshUrlComponents(
        username: userPart.isEmpty ? 'git' : userPart,
        host: host,
        port: 22,
        path: path.startsWith('/') ? path : '/$path',
      );
    }

    final uri = Uri.parse(url);
    return _SshUrlComponents(
      username: uri.userInfo.isEmpty ? 'git' : uri.userInfo,
      host: uri.host,
      port: uri.port == 0 ? 22 : uri.port,
      path: uri.path,
    );
  }

  Future<Directory> _sshKeyDir() async {
    final supportDir = await _appSupportDir();
    final root = Directory('${supportDir.path}/ssh_keys');
    await root.create(recursive: true);
    return Directory('${root.path}/default');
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

class _SshUrlComponents {
  const _SshUrlComponents({
    required this.username,
    required this.host,
    required this.port,
    required this.path,
  });

  final String username;
  final String host;
  final int port;
  final String path;
}
