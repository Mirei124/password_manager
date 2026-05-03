import 'dart:ffi';
import 'dart:io';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:git2dart/git2dart.dart';
import 'package:path_provider/path_provider.dart';

import 'app_root.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initializeProcessEnvironment();
  await PlatformSpecific.androidInitialize();
  runApp(const PasswordManagerApp());
}

Future<void> _initializeProcessEnvironment() async {
  if (!Platform.isAndroid) {
    return;
  }

  final homeDir = await getApplicationDocumentsDirectory();
  final libc = DynamicLibrary.process();
  final setenvNative = libc.lookupFunction<
    Int32 Function(Pointer<Utf8>, Pointer<Utf8>, Int32),
    int Function(Pointer<Utf8>, Pointer<Utf8>, int)
  >('setenv');

  final key = 'HOME'.toNativeUtf8();
  final value = homeDir.path.toNativeUtf8();
  try {
    setenvNative(key, value, 1);
  } finally {
    malloc.free(key);
    malloc.free(value);
  }
}

class PasswordManagerApp extends StatelessWidget {
  const PasswordManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final lightScheme =
            lightDynamic ??
            ColorScheme.fromSeed(seedColor: const Color(0xFF0B6E4F));
        final darkScheme =
            darkDynamic ??
            ColorScheme.fromSeed(
              seedColor: const Color(0xFF0B6E4F),
              brightness: Brightness.dark,
            );
        return MaterialApp(
          title: 'Password Manager',
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: lightScheme,
            scaffoldBackgroundColor: const Color(0xFFF7F5EF),
            inputDecorationTheme: const InputDecorationTheme(
              border: OutlineInputBorder(),
            ),
          ),
          darkTheme: ThemeData(useMaterial3: true, colorScheme: darkScheme),
          home: const AppRoot(),
        );
      },
    );
  }
}
