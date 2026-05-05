import 'dart:async';

import 'package:flutter/material.dart';

import 'controllers/app_controller.dart';
import 'models/password_entry.dart';
import 'pages/entry_detail_page.dart';
import 'pages/entry_edit_page.dart';
import 'pages/home_page.dart';
import 'pages/settings_page.dart';
import 'pages/setup_page.dart';
import 'pages/unlock_page.dart';

class AppRoot extends StatefulWidget {
  const AppRoot({super.key, this.controller});

  final AppController? controller;

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  late final AppController _controller;
  late final _LifecycleObserver _lifecycleObserver;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? AppController();
    _lifecycleObserver = _LifecycleObserver(
      onPaused: () => unawaited(_controller.recordBackgroundedAt()),
      onResumed: () => unawaited(_controller.applyAutoLockIfNeeded()),
    );
    WidgetsBinding.instance.addObserver(_lifecycleObserver);
    unawaited(_initializeController());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(_lifecycleObserver);
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        switch (_controller.stage) {
          case AppStage.loading:
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          case AppStage.setup:
            return SetupPage(
              busy: _controller.busy,
              onSubmit: _controller.createVault,
            );
          case AppStage.locked:
            return UnlockPage(
              busy: _controller.busy,
              onSubmit: _controller.unlock,
              onResetAllData: _controller.resetAllData,
            );
          case AppStage.unlocked:
            return HomePage(
              entries: _controller.entries,
              busy: _controller.busy,
              syncStatus: _controller.syncStatus,
              syncEnvironment: _controller.syncEnvironment,
              isSyncSupportedOnCurrentPlatform:
                  _controller.isSyncSupportedOnCurrentPlatform,
              onLock: _controller.lock,
              onSync: _controller.sync,
              onOpenSettings: _openSettings,
              onCreateEntry: () => _openEditor(),
              onOpenEntry: _openEntry,
            );
        }
      },
    );
  }

  Future<void> _openEntry(PasswordEntry entry) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EntryDetailPage(
          entry: entry,
          onEdit: () => _openEditor(existing: entry),
          onDelete: () => _controller.deleteEntry(entry.id),
        ),
      ),
    );
  }

  Future<void> _openEditor({PasswordEntry? existing}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EntryEditPage(
          original: existing,
          onSave:
              ({
                required appName,
                required username,
                required password,
                required note,
              }) {
                return _controller.saveEntry(
                  existing: existing,
                  appName: appName,
                  username: username,
                  password: password,
                  note: note,
                );
              },
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsPage(
          busy: _controller.busy,
          initialRemoteUrl: _controller.remoteUrl,
          syncStatus: _controller.syncStatus,
          syncEnvironment: _controller.syncEnvironment,
          isSyncSupportedOnCurrentPlatform:
              _controller.isSyncSupportedOnCurrentPlatform,
          onSaveRemoteUrl: _controller.saveRemoteUrl,
          onPrepareSshKey: _controller.prepareSshPublicKey,
          onChangeMasterPassword: _controller.changeMasterPassword,
          autoLockTimeoutMinutes: _controller.autoLockTimeoutMinutes,
          onUpdateAutoLockTimeout: _controller.updateAutoLockTimeoutMinutes,
          onLock: _controller.lock,
          onResetAllData: _controller.resetAllData,
        ),
      ),
    );
  }

  Future<void> _initializeController() async {
    await _controller.initialize();
    await _controller.applyAutoLockIfNeeded();
  }
}

class _LifecycleObserver extends WidgetsBindingObserver {
  _LifecycleObserver({required this.onPaused, required this.onResumed});

  final VoidCallback onPaused;
  final VoidCallback onResumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        onPaused();
      case AppLifecycleState.resumed:
        onResumed();
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.inactive:
        return;
    }
  }
}
