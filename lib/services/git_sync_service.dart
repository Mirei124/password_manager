import 'dart:io';

import 'git_sync_service_stub.dart';
import 'git_sync_service_factory_stub.dart'
    if (dart.library.io) 'git_sync_service_factory_io.dart' as git_service_factory;

export 'git_sync_service_stub.dart';

class GitSyncService implements BaseGitSyncService {
  GitSyncService({Directory? storageRootOverride})
    : _delegate = git_service_factory.createGitSyncService(
        storageRootOverride: storageRootOverride,
      );

  final BaseGitSyncService _delegate;

  @override
  Future<String?> getRemoteUrl() => _delegate.getRemoteUrl();

  @override
  Future<void> setRemoteUrl(String value) => _delegate.setRemoteUrl(value);

  @override
  Future<void> clearRemoteUrl() => _delegate.clearRemoteUrl();

  @override
  String? validateRemoteUrl(String value) => _delegate.validateRemoteUrl(value);

  @override
  bool isSshRepoAddress(String value) => _delegate.isSshRepoAddress(value);

  @override
  bool get isSyncSupportedOnCurrentPlatform =>
      _delegate.isSyncSupportedOnCurrentPlatform;

  @override
  Future<SyncEnvironment> checkRuntimeDependencies() =>
      _delegate.checkRuntimeDependencies();

  @override
  Future<SshKeySetupResult?> prepareSshKeyForRepo(String repoAddress) =>
      _delegate.prepareSshKeyForRepo(repoAddress);

  @override
  Future<void> clearGeneratedKeysAndLocalRepos() =>
      _delegate.clearGeneratedKeysAndLocalRepos();

  @override
  Future<SyncPullResult> pullRemoteVault() => _delegate.pullRemoteVault();

  @override
  Future<SyncResult> pushLocalVault({required File localVaultFile}) =>
      _delegate.pushLocalVault(localVaultFile: localVaultFile);
}
