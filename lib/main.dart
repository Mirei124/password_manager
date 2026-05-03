import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';

import 'app_root.dart';

void main() {
  runApp(const PasswordManagerApp());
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
