import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:git2dart/git2dart.dart' as git2dart;
import 'package:git2dart/git2dart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'git_sync_service_stub.dart';

class GitSyncServiceImpl implements BaseGitSyncService {
  GitSyncServiceImpl({Directory? storageRootOverride})
    : _storageRootOverride = storageRootOverride;

  static const _remoteUrlKey = 'remote_repo_url';
  static const _vaultRelativePath = 'data/vault.enc';
  static const _remoteName = 'origin';
  final Directory? _storageRootOverride;

  @override
  bool get isSyncSupportedOnCurrentPlatform =>
      !kIsWeb &&
      (Platform.isAndroid ||
          Platform.isLinux ||
          Platform.isMacOS ||
          Platform.isWindows);

  @override
  Future<SyncEnvironment> checkRuntimeDependencies() async {
    if (!isSyncSupportedOnCurrentPlatform) {
      return const SyncEnvironment(
        ready: false,
        message: '当前平台不支持 Git 同步',
      );
    }

    try {
      final features = Libgit2.features;
      if (!features.contains(GitFeature.https) ||
          !features.contains(GitFeature.ssh)) {
        return SyncEnvironment(
          ready: false,
          message: 'Git 运行时缺少 HTTPS/SSH 支持: $features',
        );
      }
      return const SyncEnvironment(ready: true, message: 'Git 同步环境就绪');
    } catch (error) {
      return SyncEnvironment(
        ready: false,
        message: 'Git 运行时不可用: $error',
      );
    }
  }

  @override
  Future<String?> getRemoteUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_remoteUrlKey);
  }

  @override
  Future<void> setRemoteUrl(String value) async {
    final normalized = value.trim();
    final error = validateRemoteUrl(normalized);
    if (error != null) {
      throw FormatException(error);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_remoteUrlKey, _normalizeRemoteUrl(normalized));
  }

  @override
  Future<void> clearRemoteUrl() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_remoteUrlKey);
  }

  @override
  String? validateRemoteUrl(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return '远端仓库地址不能为空';
    }
    if (!_isRemoteRepoAddress(trimmed)) {
      return '仅支持 http/https/ssh 远端仓库地址';
    }
    return null;
  }

  @override
  bool isSshRepoAddress(String value) {
    return _isSshAddress(value.trim());
  }

  @override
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

  @override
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

  @override
  Future<SyncPullResult> pullRemoteVault() async {
    final environment = await checkRuntimeDependencies();
    _debugLog('sync.start', {
      'platform': defaultTargetPlatform.name,
      'syncSupported': isSyncSupportedOnCurrentPlatform,
      'environmentReady': environment.ready,
      'environmentMessage': environment.message,
    });
    if (!environment.ready) {
      return SyncPullResult(
        success: false,
        message: environment.message,
        failureType: isSyncSupportedOnCurrentPlatform
            ? SyncFailureType.missingDependency
            : SyncFailureType.unsupportedPlatform,
      );
    }

    final remoteUrl = await getRemoteUrl();
    _debugLog('sync.remote_url', {'remoteUrl': remoteUrl ?? ''});
    if (remoteUrl == null || remoteUrl.isEmpty) {
      return const SyncPullResult(
        success: false,
        message: '未配置远端仓库地址',
        failureType: SyncFailureType.notConfigured,
      );
    }

    try {
      final supportDir = await _appSupportDir();
      final repoPath = _repoPathForRemote(remoteUrl, supportDir);
      final keyDir = await _sshKeyDir();
      final privateKeyPath = '${keyDir.path}/id_ed25519';
      final publicKeyPath = '$privateKeyPath.pub';
      _debugLog('sync.paths', {
        'supportDir': supportDir.path,
        'repoPath': repoPath,
        'repoGitExists': await Directory('$repoPath/.git').exists(),
        'sshKeyDir': keyDir.path,
        'privateKeyPath': privateKeyPath,
        'privateKeyExists': await File(privateKeyPath).exists(),
        'publicKeyPath': publicKeyPath,
        'publicKeyExists': await File(publicKeyPath).exists(),
      });

      final repo = await _openOrCloneRepository(remoteUrl);
      _debugLog('sync.repo_opened', {
        'repoPath': repo.path,
        'repoWorkdir': repo.workdir,
        'repoIsEmpty': repo.isEmpty,
        'repoIsBranchUnborn': repo.isBranchUnborn,
      });
      final remote = _ensureRemote(repo: repo, remoteUrl: remoteUrl);
      final callbacks = await _buildCallbacksForUrl(remoteUrl);
      final branchName = _currentBranchName(repo);
      _debugLog('sync.remote_ready', {
        'remoteName': remote.name,
        'remoteUrl': remote.url,
        'branchName': branchName,
      });

      try {
        _debugLog('sync.fetch.begin', {'remoteName': remote.name});
        remote.fetch(callbacks: callbacks);
        _debugLog('sync.fetch.done', {'remoteName': remote.name});
        await _fastForwardToRemoteHead(
          repo: repo,
          remote: remote,
          callbacks: callbacks,
          branchName: branchName,
        );
        _debugLog('sync.fast_forward.done', {'branchName': branchName});
      } on Git2DartError catch (error) {
        _debugLog('sync.fetch.error', {'error': error.toString()});
        return SyncPullResult(
          success: false,
          message: '拉取失败: $error',
          failureType: _isAuthenticationError(error)
              ? SyncFailureType.authentication
              : SyncFailureType.fetch,
        );
      }

      final repoVault = File('${repo.workdir}/$_vaultRelativePath');
      return SyncPullResult(
        success: true,
        message: await repoVault.exists() ? '拉取完成' : '远端仓库暂无密码库文件',
        remoteVaultFile: await repoVault.exists() ? repoVault : null,
      );
    } on Git2DartError catch (error) {
      _debugLog('sync.git_error', {'error': error.toString()});
      return SyncPullResult(
        success: false,
        message: '同步失败: $error',
        failureType: _isAuthenticationError(error)
            ? SyncFailureType.authentication
            : SyncFailureType.clone,
      );
    } catch (error) {
      _debugLog('sync.unknown_error', {'error': error.toString()});
      return SyncPullResult(
        success: false,
        message: '同步失败: $error',
        failureType: SyncFailureType.unknown,
      );
    }
  }

  @override
  Future<SyncResult> pushLocalVault({required File localVaultFile}) async {
    final environment = await checkRuntimeDependencies();
    _debugLog('sync.push_local.start', {
      'platform': defaultTargetPlatform.name,
      'environmentReady': environment.ready,
      'environmentMessage': environment.message,
      'localVaultFile': localVaultFile.path,
      'localVaultExists': await localVaultFile.exists(),
    });
    if (!environment.ready) {
      return SyncResult(
        success: false,
        message: environment.message,
        failureType: isSyncSupportedOnCurrentPlatform
            ? SyncFailureType.missingDependency
            : SyncFailureType.unsupportedPlatform,
      );
    }

    final remoteUrl = await getRemoteUrl();
    if (remoteUrl == null || remoteUrl.isEmpty) {
      return const SyncResult(
        success: false,
        message: '未配置远端仓库地址',
        failureType: SyncFailureType.notConfigured,
      );
    }

    try {
      final repo = await _openOrCloneRepository(remoteUrl);
      final remote = _ensureRemote(repo: repo, remoteUrl: remoteUrl);
      final callbacks = await _buildCallbacksForUrl(remoteUrl);
      final branchName = _currentBranchName(repo);
      final repoVault = File('${repo.workdir}/$_vaultRelativePath');
      await repoVault.parent.create(recursive: true);
      await repoVault.writeAsBytes(await localVaultFile.readAsBytes(), flush: true);
      _debugLog('sync.repo_vault_written', {
        'repoVaultPath': repoVault.path,
        'repoVaultExists': await repoVault.exists(),
      });

      final commitResult = _commitVault(repo);
      _debugLog('sync.commit.result', {
        'commitResult': commitResult ?? '',
        'repoHead': _safeHeadName(repo),
      });
      if (commitResult == null) {
        return const SyncResult(success: true, message: '没有需要同步的本地改动');
      }

      try {
        _debugLog('sync.push.begin', {
          'branchName': branchName,
          'refspec': 'refs/heads/$branchName:refs/heads/$branchName',
        });
        remote.push(
          refspecs: ['refs/heads/$branchName:refs/heads/$branchName'],
          callbacks: callbacks,
        );
        _debugLog('sync.push.done', {'branchName': branchName});
      } on Git2DartError catch (error) {
        _debugLog('sync.push.error', {'error': error.toString()});
        return SyncResult(
          success: false,
          message: '推送失败: $error',
          failureType: _isAuthenticationError(error)
              ? SyncFailureType.authentication
              : SyncFailureType.push,
        );
      }

      return const SyncResult(success: true, message: '同步完成');
    } on Git2DartError catch (error) {
      _debugLog('sync.git_error', {'error': error.toString()});
      return SyncResult(
        success: false,
        message: '同步失败: $error',
        failureType: _isAuthenticationError(error)
            ? SyncFailureType.authentication
            : SyncFailureType.clone,
      );
    } catch (error) {
      _debugLog('sync.unknown_error', {'error': error.toString()});
      return SyncResult(
        success: false,
        message: '同步失败: $error',
        failureType: SyncFailureType.unknown,
      );
    }
  }

  Future<Repository> _openOrCloneRepository(String remoteUrl) async {
    final supportDir = await _appSupportDir();
    final repoRoot = Directory('${supportDir.path}/sync_repos');
    await repoRoot.create(recursive: true);

    final repoPath = _repoPathForRemote(remoteUrl, supportDir);
    final repoDir = Directory(repoPath);

    if (await Directory('$repoPath/.git').exists()) {
      _debugLog('sync.repo.reuse', {'repoPath': repoPath});
      return Repository.open(repoPath);
    }

    if (await repoDir.exists()) {
      _debugLog('sync.repo.delete_stale', {'repoPath': repoPath});
      await repoDir.delete(recursive: true);
    }

    _debugLog('sync.repo.clone.begin', {
      'repoPath': repoPath,
      'remoteUrl': remoteUrl,
    });
    await repoDir.create(recursive: true);
    return Repository.clone(
      url: remoteUrl,
      localPath: repoPath,
      callbacks: await _buildCallbacksForUrl(remoteUrl),
    );
  }

  Remote _ensureRemote({required Repository repo, required String remoteUrl}) {
    if (!repo.remotes.contains(_remoteName)) {
      return Remote.create(repo: repo, name: _remoteName, url: remoteUrl);
    }
    Remote.setUrl(repo: repo, remote: _remoteName, url: remoteUrl);
    return Remote.lookup(repo: repo, name: _remoteName);
  }

  Future<void> _fastForwardToRemoteHead({
    required Repository repo,
    required Remote remote,
    required Callbacks callbacks,
    required String branchName,
  }) async {
    final refs = remote.ls(callbacks: callbacks);
    final headRef = refs.cast<RemoteReference?>().firstWhere(
      (ref) => ref?.name == 'HEAD' || ref?.name == 'refs/heads/$branchName',
      orElse: () => null,
    );

    if (headRef == null) {
      return;
    }

    final remoteBranch = refs.firstWhere(
      (ref) =>
          ref.name == headRef.symRef || ref.name == 'refs/heads/$branchName',
      orElse: () => headRef,
    );

    final localTrackingRef = 'refs/remotes/$_remoteName/${_branchNameFromRef(remoteBranch.name)}';
    if (!repo.references.contains(localTrackingRef)) {
      return;
    }

    final target = Reference.lookup(repo: repo, name: localTrackingRef).target;
    repo.reset(oid: target, resetType: GitReset.hard);
  }

  String? _commitVault(Repository repo) {
    final relativePath = _vaultRelativePath;
    final status = repo.statusFile(relativePath);
    if (status.length == 1 && status.contains(GitStatus.current)) {
      return null;
    }

    final signature = git2dart.Signature.create(
      name: 'Password Manager',
      email: 'password-manager@local',
    );
    final message = 'sync vault ${DateTime.now().toUtc().toIso8601String()}';
    if (repo.isEmpty || repo.isBranchUnborn) {
      _createInitialCommit(
        repo: repo,
        branchName: _currentBranchName(repo),
        relativePath: relativePath,
        author: signature,
        committer: signature,
        message: message,
      );
      return relativePath;
    }

    repo.createCommitOnHead([relativePath], signature, signature, message);
    return relativePath;
  }

  void _createInitialCommit({
    required Repository repo,
    required String branchName,
    required String relativePath,
    required git2dart.Signature author,
    required git2dart.Signature committer,
    required String message,
  }) {
    repo.index.clear();
    repo.index.add(relativePath);
    repo.index.write();
    final treeOid = repo.index.writeTree();
    final branchRef = 'refs/heads/$branchName';
    repo.setHead(branchRef);
    Commit.create(
      repo: repo,
      updateRef: 'HEAD',
      author: author,
      committer: committer,
      message: message,
      tree: Tree.lookup(repo: repo, oid: treeOid),
      parents: const [],
    );
  }

  String _currentBranchName(Repository repo) {
    final headName = repo.head.name;
    if (headName.startsWith('refs/heads/')) {
      return headName.substring('refs/heads/'.length);
    }
    return 'main';
  }

  Future<Callbacks> _buildCallbacksForUrl(String url) async {
    if (!_isSshAddress(url)) {
      return const Callbacks();
    }

    final prepared = await prepareSshKeyForRepo(url);
    if (prepared == null) {
      return const Callbacks();
    }

    final publicKeyPath = '${prepared.privateKeyPath}.pub';
    final publicKey = await File(publicKeyPath).readAsString();
    final privateKey = await File(prepared.privateKeyPath).readAsString();
    final username = _sshUsernameFromUrl(url);
    _debugLog('sync.ssh_callbacks', {
      'url': url,
      'username': username,
      'privateKeyPath': prepared.privateKeyPath,
      'publicKeyPath': publicKeyPath,
      'publicKeyLength': publicKey.length,
      'privateKeyLength': privateKey.length,
    });

    return Callbacks(
      credentials: KeypairFromMemory(
        username: username,
        pubKey: publicKey,
        privateKey: privateKey,
        passPhrase: '',
      ),
      sidebandProgress: (message, len, payload) {
        _debugLog('sync.sideband', {'message': message.trim(), 'len': len});
      },
      transferProgress: (stats) {
        _debugLog('sync.transfer', {
          'receivedObjects': stats.receivedObjects,
          'indexedObjects': stats.indexedObjects,
          'totalObjects': stats.totalObjects,
          'receivedBytes': stats.receivedBytes,
        });
      },
      updateTips: (refname, old, newOne) {
        _debugLog('sync.update_tips', {
          'refname': refname,
          'old': old.toString(),
          'new': newOne.toString(),
        });
      },
      pushUpdateReference: (refname, message) {
        _debugLog('sync.push_update', {
          'refname': refname,
          'message': message,
        });
      },
    );
  }

  bool _isAuthenticationError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('auth') ||
        message.contains('permission denied') ||
        message.contains('credentials');
  }

  String _sshUsernameFromUrl(String url) {
    if (url.startsWith('ssh://')) {
      final uri = Uri.parse(url);
      return uri.userInfo.isEmpty ? 'git' : uri.userInfo;
    }
    return url.split('@').first;
  }

  String _branchNameFromRef(String ref) {
    if (ref.startsWith('refs/heads/')) {
      return ref.substring('refs/heads/'.length);
    }
    if (ref.startsWith('refs/remotes/$_remoteName/')) {
      return ref.substring('refs/remotes/$_remoteName/'.length);
    }
    return 'main';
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

  Future<SSHKeyPair> _generateEd25519KeyPair() async {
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
    if (Platform.isAndroid) {
      return getApplicationDocumentsDirectory();
    }
    return getApplicationSupportDirectory();
  }

  String _repoPathForRemote(String remoteUrl, Directory supportDir) {
    final key = base64Url.encode(utf8.encode(remoteUrl)).replaceAll('=', '');
    return '${supportDir.path}/sync_repos/$key';
  }

  String _safeHeadName(Repository repo) {
    try {
      return repo.head.name;
    } catch (_) {
      return '<unavailable>';
    }
  }

  void _debugLog(String event, Map<String, Object?> fields) {
    final body = fields.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join(', ');
    developer.log(body, name: 'GitSyncService', error: event);
  }
}
