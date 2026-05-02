import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/models/password_entry.dart';
import 'package:password_manager/models/vault_data.dart';

void main() {
  test('entry add/remove logic with vault serialization', () {
    final now = DateTime.now().toUtc().toIso8601String();

    final entry1 = PasswordEntry(
      id: '1',
      appName: 'GitHub',
      username: 'alice',
      password: 'p@ss1',
      note: 'work',
      createdAt: now,
      updatedAt: now,
    );

    final entry2 = PasswordEntry(
      id: '2',
      appName: 'Gmail',
      username: 'bob',
      password: 'p@ss2',
      note: 'personal',
      createdAt: now,
      updatedAt: now,
    );

    final added = <PasswordEntry>[entry1, entry2];
    expect(added.length, 2);
    expect(added.map((e) => e.appName), containsAll(<String>['GitHub', 'Gmail']));

    final removed = added.where((e) => e.id != '1').toList();
    expect(removed.length, 1);
    expect(removed.first.id, '2');

    final vault = VaultData(
      version: 1,
      entries: removed,
      lastModifiedAt: now,
      deviceId: 'test-device',
    );

    final decoded = VaultData.fromJson(vault.toJson());
    expect(decoded.version, 1);
    expect(decoded.entries.length, 1);
    expect(decoded.entries.first.username, 'bob');
    expect(decoded.deviceId, 'test-device');
  });
}
