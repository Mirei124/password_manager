import 'dart:io';

import 'git_sync_service_stub.dart';

BaseGitSyncService createGitSyncService({Directory? storageRootOverride}) {
  return GitSyncServiceImpl(storageRootOverride: storageRootOverride);
}
