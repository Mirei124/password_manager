import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_on_dart/git_on_dart.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('debug clone operation for remote repo', () async {
    final url = Platform.environment['PM_TEST_REPO_URL'];
    if (url == null || url.trim().isEmpty) {
      fail('请设置环境变量 PM_TEST_REPO_URL 后再运行该测试');
    }

    final timeoutSeconds = int.tryParse(
          Platform.environment['PM_TEST_CLONE_TIMEOUT_SECONDS'] ?? '',
        ) ??
        30;

    final keyPath = Platform.environment['PM_TEST_SSH_KEY_PATH']?.trim();
    final passphrase = Platform.environment['PM_TEST_SSH_KEY_PASSPHRASE']?.trim();
    final credentials = (keyPath != null && keyPath.isNotEmpty)
        ? SshCredentials(
            privateKeyPath: keyPath,
            passphrase: passphrase == null || passphrase.isEmpty ? null : passphrase,
          )
        : null;

    final tempDir = await Directory.systemTemp.createTemp('pm_clone_debug_');
    final watch = Stopwatch()..start();

    try {
      final clone = await CloneOperation()
          .clone(
            url: url.trim(),
            path: tempDir.path,
            bare: true,
            credentials: credentials,
          )
          .timeout(Duration(seconds: timeoutSeconds));
      watch.stop();

      // ignore: avoid_print
      print('CLONE_DEBUG elapsed_ms=${watch.elapsedMilliseconds}');
      // ignore: avoid_print
      print('CLONE_DEBUG success=${clone.success}');
      // ignore: avoid_print
      print('CLONE_DEBUG error=${clone.error}');

      expect(clone.success, true, reason: 'clone failed: ${clone.error}');
    } on TimeoutException catch (_) {
      watch.stop();
      fail('CLONE_DEBUG timeout after ${watch.elapsedMilliseconds}ms');
    } finally {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });
}
