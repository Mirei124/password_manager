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

  factory VaultData.empty({required String deviceId}) {
    return VaultData(
      version: 2,
      entries: const [],
      lastModifiedAt: DateTime.now().toUtc().toIso8601String(),
      deviceId: deviceId,
    );
  }

  VaultData copyWith({
    int? version,
    List<PasswordEntry>? entries,
    String? lastModifiedAt,
    String? deviceId,
  }) {
    return VaultData(
      version: version ?? this.version,
      entries: entries ?? this.entries,
      lastModifiedAt: lastModifiedAt ?? this.lastModifiedAt,
      deviceId: deviceId ?? this.deviceId,
    );
  }

  Map<String, dynamic> toJson() => {
    'version': version,
    'entries': entries.map((entry) => entry.toJson()).toList(),
    'meta': {'lastModifiedAt': lastModifiedAt, 'deviceId': deviceId},
  };

  static VaultData fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>;
    final entriesJson = json['entries'] as List<dynamic>? ?? const [];
    return VaultData(
      version: json['version'] as int,
      entries: entriesJson
          .map((entry) => PasswordEntry.fromJson(entry as Map<String, dynamic>))
          .toList(),
      lastModifiedAt: meta['lastModifiedAt'] as String,
      deviceId: meta['deviceId'] as String,
    );
  }
}
