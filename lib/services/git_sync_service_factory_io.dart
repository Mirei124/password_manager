import 'dart:io';

import 'git_sync_service_io.dart' as io_impl;
import 'git_sync_service_stub.dart';

BaseGitSyncService createGitSyncService({Directory? storageRootOverride}) {
  return io_impl.GitSyncServiceImpl(storageRootOverride: storageRootOverride);
}
