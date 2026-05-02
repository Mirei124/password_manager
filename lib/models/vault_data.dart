import 'password_entry.dart';

class VaultData {
  const VaultData({
    required this.version,
    required this.entries,
    required this.lastModifiedAt,
    required this.deviceId,
  });

  final int version;
  final List<PasswordEntry> entries;
  final String lastModifiedAt;
  final String deviceId;

  Map<String, dynamic> toJson() => {
        'version': version,
        'entries': entries.map((e) => e.toJson()).toList(),
        'meta': {'lastModifiedAt': lastModifiedAt, 'deviceId': deviceId},
      };

  static VaultData fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>;
    return VaultData(
      version: json['version'] as int,
      entries: (json['entries'] as List).map((e) => PasswordEntry.fromJson(e as Map<String, dynamic>)).toList(),
      lastModifiedAt: meta['lastModifiedAt'] as String,
      deviceId: meta['deviceId'] as String,
    );
  }
}
