class PasswordEntry {
  const PasswordEntry({
    required this.id,
    required this.appName,
    required this.username,
    required this.password,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String appName;
  final String username;
  final String password;
  final String note;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  PasswordEntry copyWith({
    String? id,
    String? appName,
    String? username,
    String? password,
    String? note,
    String? createdAt,
    String? updatedAt,
    String? deletedAt,
  }) {
    return PasswordEntry(
      id: id ?? this.id,
      appName: appName ?? this.appName,
      username: username ?? this.username,
      password: password ?? this.password,
      note: note ?? this.note,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  bool get isDeleted => deletedAt != null;

  String get lastChangedAt {
    final deleted = deletedAt;
    if (deleted == null || updatedAt.compareTo(deleted) >= 0) {
      return updatedAt;
    }
    return deleted;
  }

  bool matches(String keyword) {
    final normalized = keyword.trim().toLowerCase();
    if (normalized.isEmpty) {
      return true;
    }
    return appName.toLowerCase().contains(normalized) ||
        username.toLowerCase().contains(normalized) ||
        note.toLowerCase().contains(normalized);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'appName': appName,
    'username': username,
    'password': password,
    'note': note,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'deletedAt': deletedAt,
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
      deletedAt: json['deletedAt'] as String?,
    );
  }

  String mergeKey() {
    return '${appName.trim().toLowerCase()}\n${username.trim().toLowerCase()}';
  }
}
