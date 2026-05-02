import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/vault_data.dart';

class VaultService {
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Pbkdf2 _pbkdf2 = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 120000, bits: 256);

  late File vaultFile;
  late String deviceId;
  String? masterPassword;

  Future<void> init() async {
    final dir = await getApplicationDocumentsDirectory();
    vaultFile = File('${dir.path}/vault.enc');
    final prefs = await SharedPreferences.getInstance();
    deviceId = prefs.getString('device_id') ?? const Uuid().v4();
    await prefs.setString('device_id', deviceId);
  }

  Future<bool> vaultExists() async {
    return vaultFile.exists();
  }

  Future<void> createVault(String password) async {
    masterPassword = password;
    final data = VaultData(version: 1, entries: const [], lastModifiedAt: DateTime.now().toUtc().toIso8601String(), deviceId: deviceId);
    await save(data);
  }

  Future<void> changeMasterPassword(String newPassword, VaultData currentData) async {
    masterPassword = newPassword;
    await save(currentData);
  }

  Future<VaultData> unlock(String password) async {
    final raw = jsonDecode(await vaultFile.readAsString()) as Map<String, dynamic>;
    final salt = base64Decode(raw['salt'] as String);
    final nonce = base64Decode(raw['nonce'] as String);
    final cipherText = base64Decode(raw['cipherText'] as String);
    final macBytes = base64Decode(raw['mac'] as String);

    final key = await _deriveKey(password, salt);
    final secretBox = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    final plainBytes = await _aesGcm.decrypt(secretBox, secretKey: key);

    masterPassword = password;
    final jsonMap = jsonDecode(utf8.decode(plainBytes)) as Map<String, dynamic>;
    return VaultData.fromJson(jsonMap);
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
    final secretBox = await _aesGcm.encrypt(plainBytes, secretKey: key, nonce: nonce);

    final fileBody = {
      'formatVersion': 1,
      'kdf': {
        'name': 'PBKDF2-HMAC-SHA256',
        'iterations': 120000,
        'bits': 256,
      },
      'salt': base64Encode(salt),
      'nonce': base64Encode(secretBox.nonce),
      'cipherText': base64Encode(secretBox.cipherText),
      'mac': base64Encode(secretBox.mac.bytes),
    };

    final temp = File('${vaultFile.path}.tmp');
    await temp.writeAsString(jsonEncode(fileBody), flush: true);
    if (await vaultFile.exists()) {
      await vaultFile.delete();
    }
    await temp.rename(vaultFile.path);
  }

  Future<SecretKey> _deriveKey(String password, List<int> salt) async {
    return _pbkdf2.deriveKeyFromPassword(password: password, nonce: salt);
  }

  List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  void lock() {
    masterPassword = null;
  }
}
