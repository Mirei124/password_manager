import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:password_manager/models/vault_data.dart';
import 'package:password_manager/services/vault_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('create, unlock and change password lifecycle works', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('vault_lifecycle');
    final service = VaultService(storageRootOverride: sandbox);
    await service.init();

    await service.createVault('secret-1');
    expect(await service.vaultExists(), true);

    final createdData = await service.unlock('secret-1');
    expect(createdData.entries, isEmpty);
    expect(createdData.version, 2);

    final updatedData = createdData.copyWith(
      lastModifiedAt: DateTime.now().toUtc().toIso8601String(),
    );
    await service.changeMasterPassword('secret-2', updatedData);
    service.lock();

    await expectLater(service.unlock('secret-1'), throwsA(isA<Object>()));
    expect(service.masterPassword, isNull);

    final unlockedWithNewPassword = await service.unlock('secret-2');
    expect(unlockedWithNewPassword.version, 2);
  });

  test('vault file does not expose plaintext fields', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final sandbox = await _createSandbox('vault_ciphertext');
    final service = VaultService(storageRootOverride: sandbox);
    await service.init();
    await service.createVault('secret');

    final plainData = VaultData.empty(deviceId: service.deviceId).copyWith(
      entries: const [],
      lastModifiedAt: DateTime.now().toUtc().toIso8601String(),
    );
    await service.save(plainData);

    final rawText = await service.vaultFile.readAsString();
    expect(rawText.contains('entries'), false);
    expect(() => jsonDecode(rawText), returnsNormally);
  });
}

Future<Directory> _createSandbox(String name) async {
  final root = Directory('.tmp_sync_test_repos');
  if (!await root.exists()) {
    await root.create(recursive: true);
  }
  final dir = Directory('${root.path}/$name');
  if (await dir.exists()) {
    await dir.delete(recursive: true);
  }
  await dir.create(recursive: true);
  return dir;
}
