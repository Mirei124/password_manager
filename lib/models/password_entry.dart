class PasswordEntry {
  const PasswordEntry({
    required this.id,
    required this.appName,
    required this.username,
    required this.password,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String appName;
  final String username;
  final String password;
  final String note;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'appName': appName,
        'username': username,
        'password': password,
        'note': note,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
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
    );
  }
}
