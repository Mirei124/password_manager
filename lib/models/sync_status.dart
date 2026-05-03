enum SyncStatusType { idle, inProgress, success, failure }

class SyncStatus {
  const SyncStatus({
    required this.type,
    required this.message,
    required this.updatedAt,
  });

  final SyncStatusType type;
  final String message;
  final DateTime updatedAt;

  factory SyncStatus.idle([String message = '尚未同步']) {
    return SyncStatus(
      type: SyncStatusType.idle,
      message: message,
      updatedAt: DateTime.now(),
    );
  }

  factory SyncStatus.inProgress([String message = '同步中...']) {
    return SyncStatus(
      type: SyncStatusType.inProgress,
      message: message,
      updatedAt: DateTime.now(),
    );
  }

  factory SyncStatus.success(String message) {
    return SyncStatus(
      type: SyncStatusType.success,
      message: message,
      updatedAt: DateTime.now(),
    );
  }

  factory SyncStatus.failure(String message) {
    return SyncStatus(
      type: SyncStatusType.failure,
      message: message,
      updatedAt: DateTime.now(),
    );
  }
}
