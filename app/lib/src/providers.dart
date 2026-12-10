import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import 'projects/project_storage_path.dart';
import 'settings/models/user_preferences.dart';
import 'settings/settings_provider.dart';

/// Manages the asynchronous lifecycle, bootstrap, and health status of the engine.
class EngineStateNotifier extends Notifier<EngineState> {
  InitializingEngineGateway? _placeholder;

  @override
  EngineState build() {
    _placeholder = InitializingEngineGateway();
    ref.onDispose(() {
      _placeholder?.dispose();
    });

    // Schedule asynchronous bootstrap without blocking first frame render
    Future<void>.microtask(_bootstrap);

    return EngineState.initializing(_placeholder!);
  }

  Future<void> _bootstrap() async {
    final EngineState bootstrapped = await bootstrapEngineGateway(
      storageDir: defaultProjectStorageDir(),
    );
    ref.onDispose(() {
      bootstrapped.gateway.dispose();
    });
    _placeholder?.complete(bootstrapped.gateway);
    state = bootstrapped;
  }
}

/// Provider for the overall [EngineState] (status, active gateway, info, error).
final NotifierProvider<EngineStateNotifier, EngineState> engineStateProvider =
    NotifierProvider<EngineStateNotifier, EngineState>(EngineStateNotifier.new);

/// Engine gateway provider. In production, driven by [engineStateProvider].
/// In widget tests, can be overridden with `overrides: [engineGatewayProvider.overrideWithValue(FakeEngineGateway())]`.
final Provider<EngineGateway> engineGatewayProvider = Provider<EngineGateway>((
  Ref ref,
) {
  return ref.watch(engineStateProvider).gateway;
});

/// Engine description for status UI.
final FutureProvider<EngineInfo> engineInfoProvider =
    FutureProvider<EngineInfo>(
      (Ref ref) => ref.watch(engineGatewayProvider).info(),
    );

/// Status of the active engine (initializing, ready, degraded, failed).
final Provider<EngineStatus> engineStatusProvider = Provider<EngineStatus>((
  Ref ref,
) {
  final EngineState state = ref.watch(engineStateProvider);
  final EngineGateway activeGateway = ref.watch(engineGatewayProvider);
  if (activeGateway != state.gateway) {
    if (activeGateway is DegradedEngineGateway) {
      return EngineStatus.degraded;
    }
    return EngineStatus.ready;
  }
  return state.status;
});

/// Light/dark/system preference with persistent storage integration.
class ThemeModeNotifier extends Notifier<AppThemeMode> {
  @override
  AppThemeMode build() {
    final UserPreferences? prefs = ref.watch(userPreferencesProvider).value;
    return prefs?.themeMode ?? AppThemeMode.system;
  }

  void set(AppThemeMode mode) {
    state = mode;
    ref.read(userPreferencesProvider.notifier).setThemeMode(mode);
  }

  /// Toggles between explicit light and dark, resolving `system` against
  /// the current platform brightness.
  void toggle(Brightness platformBrightness) {
    final Brightness current = switch (state) {
      AppThemeMode.light => Brightness.light,
      AppThemeMode.dark => Brightness.dark,
      AppThemeMode.system => platformBrightness,
    };
    final AppThemeMode next = current == Brightness.dark
        ? AppThemeMode.light
        : AppThemeMode.dark;
    set(next);
  }
}

final NotifierProvider<ThemeModeNotifier, AppThemeMode> themeModeProvider =
    NotifierProvider<ThemeModeNotifier, AppThemeMode>(ThemeModeNotifier.new);

/// Resolves the effective brightness for a mode.
Brightness resolveBrightness(AppThemeMode mode, Brightness platform) =>
    switch (mode) {
      AppThemeMode.light => Brightness.light,
      AppThemeMode.dark => Brightness.dark,
      AppThemeMode.system => platform,
    };
