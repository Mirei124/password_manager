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
    expect(decoded.entries.single.deletedAt, isNull);
  });

  test('mergeByIdentity keeps distinct accounts in the same app', () {
    final local = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'local-1',
          appName: 'GitHub',
          username: 'alice-local',
          password: 'local-pass',
          note: 'local',
          createdAt: '2026-05-03T10:00:00.000Z',
          updatedAt: '2026-05-03T12:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T12:00:00.000Z',
      deviceId: 'local-device',
    );
    final remote = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'remote-1',
          appName: 'GitHub',
          username: 'alice-remote',
          password: 'remote-pass',
          note: 'remote',
          createdAt: '2026-05-03T09:00:00.000Z',
          updatedAt: '2026-05-03T11:00:00.000Z',
        ),
        PasswordEntry(
          id: 'remote-2',
          appName: 'GitHub',
          username: 'bob',
          password: 'github-bob-pass',
          note: '',
          createdAt: '2026-05-03T08:30:00.000Z',
          updatedAt: '2026-05-03T08:30:00.000Z',
        ),
        PasswordEntry(
          id: 'remote-3',
          appName: 'Gmail',
          username: 'bob',
          password: 'gmail-pass',
          note: '',
          createdAt: '2026-05-03T08:00:00.000Z',
          updatedAt: '2026-05-03T08:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T11:00:00.000Z',
      deviceId: 'remote-device',
    );

    final merged = VaultData.mergeByIdentity(
      local: local,
      remote: remote,
      deviceId: 'merged-device',
    );

    expect(merged.entries.length, 4);
    expect(merged.entries.first.appName, 'GitHub');
    expect(merged.entries.first.username, 'alice-local');
    expect(
      merged.entries.any(
        (entry) => entry.appName == 'GitHub' && entry.username == 'bob',
      ),
      true,
    );
    expect(merged.entries.last.appName, 'Gmail');
    expect(merged.deviceId, 'merged-device');
  });

  test('mergeByIdentity keeps newer tombstone over older remote update', () {
    final local = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'local-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'local-pass',
          note: '',
          createdAt: '2026-05-03T10:00:00.000Z',
          updatedAt: '2026-05-03T12:00:00.000Z',
          deletedAt: '2026-05-03T12:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T12:00:00.000Z',
      deviceId: 'local-device',
    );
    final remote = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'remote-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'remote-pass',
          note: '',
          createdAt: '2026-05-03T09:00:00.000Z',
          updatedAt: '2026-05-03T11:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T11:00:00.000Z',
      deviceId: 'remote-device',
    );

    final merged = VaultData.mergeByIdentity(
      local: local,
      remote: remote,
      deviceId: 'merged-device',
    );

    expect(merged.entries.single.isDeleted, true);
    expect(merged.entries.single.deletedAt, '2026-05-03T12:00:00.000Z');
  });

  test('mergeByIdentity keeps newer remote update over older local tombstone', () {
    final local = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'local-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'local-pass',
          note: '',
          createdAt: '2026-05-03T10:00:00.000Z',
          updatedAt: '2026-05-03T10:00:00.000Z',
          deletedAt: '2026-05-03T10:30:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T10:30:00.000Z',
      deviceId: 'local-device',
    );
    final remote = VaultData(
      version: 2,
      entries: const [
        PasswordEntry(
          id: 'remote-1',
          appName: 'GitHub',
          username: 'alice',
          password: 'remote-pass',
          note: 'remote',
          createdAt: '2026-05-03T09:00:00.000Z',
          updatedAt: '2026-05-03T11:00:00.000Z',
        ),
      ],
      lastModifiedAt: '2026-05-03T11:00:00.000Z',
      deviceId: 'remote-device',
    );

    final merged = VaultData.mergeByIdentity(
      local: local,
      remote: remote,
      deviceId: 'merged-device',
    );

    expect(merged.entries.single.isDeleted, false);
    expect(merged.entries.single.password, 'remote-pass');
  });
}
