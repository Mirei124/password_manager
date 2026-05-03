import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/models/password_entry.dart';
import 'package:password_manager/models/vault_data.dart';

void main() {
  test('entry matching and vault serialization work', () {
    final now = DateTime.now().toUtc().toIso8601String();
    final entry = PasswordEntry(
      id: '1',
      appName: 'GitHub',
      username: 'alice',
      password: 'p@ss',
      note: 'work account',
      createdAt: now,
      updatedAt: now,
    );

    expect(entry.matches('git'), true);
    expect(entry.matches('alice'), true);
    expect(entry.matches('work'), true);
    expect(entry.matches('gmail'), false);

    final vault = VaultData(
      version: 2,
      entries: [entry],
      lastModifiedAt: now,
      deviceId: 'device-1',
    );
    final decoded = VaultData.fromJson(vault.toJson());

    expect(decoded.version, 2);
    expect(decoded.entries.single.appName, 'GitHub');
    expect(decoded.deviceId, 'device-1');
  });
}
