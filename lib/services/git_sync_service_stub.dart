import 'dart:io';

class SyncResult {
  const SyncResult({
    required this.success,
    required this.message,
    this.failureType = SyncFailureType.unknown,
  });

  final bool success;
  final String message;
  final SyncFailureType failureType;
}

class SyncPullResult {
  const SyncPullResult({
    required this.success,
    required this.message,
    this.failureType = SyncFailureType.none,
    this.remoteVaultFile,
  });

  final bool success;
  final String message;
  final SyncFailureType failureType;
  final File? remoteVaultFile;
}

enum SyncFailureType {
  none,
  unsupportedPlatform,
  missingDependency,
  notConfigured,
  authentication,
  clone,
  fetch,
  commit,
  push,
  unknown,
}

class SyncEnvironment {
  const SyncEnvironment({required this.ready, required this.message});

  final bool ready;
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

abstract class BaseGitSyncService {
  Future<String?> getRemoteUrl();
  Future<void> setRemoteUrl(String value);
  Future<void> clearRemoteUrl();
  String? validateRemoteUrl(String value);
  bool isSshRepoAddress(String value);
  bool get isSyncSupportedOnCurrentPlatform;
  Future<SyncEnvironment> checkRuntimeDependencies();
  Future<SshKeySetupResult?> prepareSshKeyForRepo(String repoAddress);
  Future<void> clearGeneratedKeysAndLocalRepos();
  Future<SyncPullResult> pullRemoteVault();
  Future<SyncResult> pushLocalVault({required File localVaultFile});
}

class GitSyncServiceImpl implements BaseGitSyncService {
  GitSyncServiceImpl({Directory? storageRootOverride});

  @override
  Future<void> clearGeneratedKeysAndLocalRepos() {
    throw UnsupportedError('Unsupported platform');
  }

  @override
  Future<void> clearRemoteUrl() {
    throw UnsupportedError('Unsupported platform');
  }

  @override
  Future<SyncEnvironment> checkRuntimeDependencies() async {
    return const SyncEnvironment(
      ready: false,
      message: '当前平台不支持 Git 同步',
    );
  }

  @override
  Future<String?> getRemoteUrl() {
    throw UnsupportedError('Unsupported platform');
  }

  @override
  bool get isSyncSupportedOnCurrentPlatform => false;

  @override
  bool isSshRepoAddress(String value) => false;

  @override
  Future<SshKeySetupResult?> prepareSshKeyForRepo(String repoAddress) async {
    return null;
  }

  @override
  Future<void> setRemoteUrl(String value) {
    throw UnsupportedError('Unsupported platform');
  }

  @override
  Future<SyncPullResult> pullRemoteVault() async {
    return const SyncPullResult(
      success: false,
      message: '当前平台不支持 Git 同步',
      failureType: SyncFailureType.unsupportedPlatform,
    );
  }

  @override
  Future<SyncResult> pushLocalVault({required File localVaultFile}) async {
    return const SyncResult(
      success: false,
      message: '当前平台不支持 Git 同步',
      failureType: SyncFailureType.unsupportedPlatform,
    );
  }

  @override
  String? validateRemoteUrl(String value) {
    if (value.trim().isEmpty) {
      return '远端仓库地址不能为空';
    }
    return '当前平台不支持 Git 同步';
  }
}
