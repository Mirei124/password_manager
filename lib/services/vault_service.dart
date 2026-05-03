import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/vault_data.dart';

class VaultService {
  VaultService({Directory? storageRootOverride})
    : _storageRootOverride = storageRootOverride;

  static const _deviceIdKey = 'device_id';
  static const _formatVersion = 2;

  final Directory? _storageRootOverride;
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Pbkdf2 _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 120000,
    bits: 256,
  );

  late File vaultFile;
  late String deviceId;
  String? masterPassword;

  Future<void> init() async {
    final storageRoot =
        _storageRootOverride ?? await getApplicationDocumentsDirectory();
    await storageRoot.create(recursive: true);
    vaultFile = File('${storageRoot.path}/vault.enc');

    final prefs = await SharedPreferences.getInstance();
    final existingDeviceId = prefs.getString(_deviceIdKey);
    if (existingDeviceId != null && existingDeviceId.isNotEmpty) {
      deviceId = existingDeviceId;
      return;
    }

    deviceId = const Uuid().v4();
    await prefs.setString(_deviceIdKey, deviceId);
  }

  Future<bool> vaultExists() async {
    return vaultFile.exists();
  }

  Future<void> createVault(String password) async {
    masterPassword = password;
    await save(VaultData.empty(deviceId: deviceId));
  }

  Future<VaultData> unlock(String password) async {
    final payload = await _readVaultPayload(vaultFile, password);
    masterPassword = password;
    return payload;
  }

  Future<VaultData> readVaultFile(File file) async {
    final password = masterPassword;
    if (password == null) {
      throw StateError('Vault is locked');
    }
    return _readVaultPayload(file, password);
  }

  Future<void> save(VaultData data) async {
    final password = masterPassword;
    if (password == null) {
      throw StateError('Vault is locked');
    }

    final salt = _randomBytes(16);
    final nonce = _randomBytes(12);
    final key = await _deriveKey(password, salt);
    final plainBytes = utf8.encode(jsonEncode(data.toJson()));
    final secretBox = await _aesGcm.encrypt(
      plainBytes,
      secretKey: key,
      nonce: nonce,
    );

    final fileBody = {
      'formatVersion': _formatVersion,
      'algorithm': 'AES-256-GCM',
      'kdf': {'name': 'PBKDF2-HMAC-SHA256', 'iterations': 120000, 'bits': 256},
      'crypto': {
        'salt': base64Encode(salt),
        'nonce': base64Encode(secretBox.nonce),
        'cipherText': base64Encode(secretBox.cipherText),
        'mac': base64Encode(secretBox.mac.bytes),
      },
    };

    final tempFile = File('${vaultFile.path}.tmp');
    await tempFile.writeAsString(jsonEncode(fileBody), flush: true);
    if (await vaultFile.exists()) {
      await vaultFile.delete();
    }
    await tempFile.rename(vaultFile.path);
  }

  Future<void> changeMasterPassword(
    String newPassword,
    VaultData currentData,
  ) async {
    masterPassword = newPassword;
    await save(currentData);
  }

  Future<void> deleteAllData() async {
    if (await vaultFile.exists()) {
      await vaultFile.delete();
    }
    masterPassword = null;

    final prefs = await SharedPreferences.getInstance();
    deviceId = const Uuid().v4();
    await prefs.setString(_deviceIdKey, deviceId);
  }

  Future<SecretKey> _deriveKey(String password, List<int> salt) {
    return _pbkdf2.deriveKeyFromPassword(password: password, nonce: salt);
  }

  Future<VaultData> _readVaultPayload(File file, String password) async {
    final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    if (raw['formatVersion'] != _formatVersion) {
      throw const FormatException('Unsupported vault format');
    }

    final crypto = raw['crypto'] as Map<String, dynamic>;
    final salt = base64Decode(crypto['salt'] as String);
    final nonce = base64Decode(crypto['nonce'] as String);
    final cipherText = base64Decode(crypto['cipherText'] as String);
    final macBytes = base64Decode(crypto['mac'] as String);

    final key = await _deriveKey(password, salt);
    final secretBox = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    final plainBytes = await _aesGcm.decrypt(secretBox, secretKey: key);
    final payload = jsonDecode(utf8.decode(plainBytes)) as Map<String, dynamic>;
    return VaultData.fromJson(payload);
  }

  List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  void lock() {
    masterPassword = null;
  }
}
