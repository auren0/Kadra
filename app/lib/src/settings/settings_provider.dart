import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';

import '../commands/app_commands.dart';
import '../commands/shortcut_registry.dart';
import 'models/shortcut_binding.dart';
import 'models/user_preferences.dart';
import 'repositories/file_preferences_repository.dart';
import 'repositories/in_memory_preferences_repository.dart';
import 'repositories/preferences_repository.dart';
import 'services/scratch_disk_service.dart';

/// Type signature for picking a directory path.
typedef DirectoryPickerCallback = Future<String?> Function();

/// Default directory picker invoking [file_selector.getDirectoryPath].
Future<String?> defaultDirectoryPicker() async {
  return getDirectoryPath();
}

/// Provider for directory selection dialog. Can be overridden in tests.
final Provider<DirectoryPickerCallback> directoryPickerCallbackProvider =
    Provider<DirectoryPickerCallback>((Ref ref) => defaultDirectoryPicker);

/// Scratch disk validation service provider.
final Provider<ScratchDiskService> scratchDiskServiceProvider =
    Provider<ScratchDiskService>((Ref ref) => const ScratchDiskService());

/// Resolves the default preferences file path on the host system.
String defaultPreferencesFilePath() {
  if (kIsWeb) return 'preferences.json';

  final Map<String, String> env = Platform.environment;
  if (Platform.isLinux) {
    final String base =
        env['XDG_CONFIG_HOME'] ??
        (env['HOME'] != null ? '${env['HOME']}/.config' : '.');
    return '$base/kadra/preferences.json';
  } else if (Platform.isMacOS) {
    final String home = env['HOME'] ?? '.';
    return '$home/Library/Application Support/kadra/preferences.json';
  } else if (Platform.isWindows) {
    final String appData = env['APPDATA'] ?? '.';
    return '$appData\\kadra\\preferences.json';
  }
  return 'preferences.json';
}

/// Provides the active [PreferencesRepository].
final Provider<PreferencesRepository> preferencesRepositoryProvider =
    Provider<PreferencesRepository>((Ref ref) {
      if (kIsWeb) {
        return InMemoryPreferencesRepository();
      }
      return FilePreferencesRepository(filePath: defaultPreferencesFilePath());
    });

/// Async notifier managing [UserPreferences] state, persistence, and updates.
class UserPreferencesNotifier extends AsyncNotifier<UserPreferences> {
  @override
  Future<UserPreferences> build() async {
    final PreferencesRepository repo = ref.watch(preferencesRepositoryProvider);
    return repo.load();
  }

  /// Updates the active theme mode and persists the preference.
  Future<void> setThemeMode(AppThemeMode mode) async {
    final UserPreferences current = state.value ?? UserPreferences.defaults();
    if (current.themeMode == mode) return;

    final UserPreferences updated = current.copyWith(themeMode: mode);
    state = AsyncData<UserPreferences>(updated);

    final PreferencesRepository repo = ref.read(preferencesRepositoryProvider);
    await repo.save(updated);
  }

  /// Updates the UI density mode and persists the preference.
  Future<void> setDensityMode(AppDensity density) async {
    final UserPreferences current = state.value ?? UserPreferences.defaults();
    if (current.densityMode == density) return;

    final UserPreferences updated = current.copyWith(densityMode: density);
    state = AsyncData<UserPreferences>(updated);

    final PreferencesRepository repo = ref.read(preferencesRepositoryProvider);
    await repo.save(updated);
  }

  /// Updates the scratch disk path and persists the preference.
  Future<void> setScratchDiskPath(String path) async {
    final UserPreferences current = state.value ?? UserPreferences.defaults();
    if (current.scratchDiskPath == path) return;

    final UserPreferences updated = current.copyWith(scratchDiskPath: path);
    state = AsyncData<UserPreferences>(updated);

    final PreferencesRepository repo = ref.read(preferencesRepositoryProvider);
    await repo.save(updated);
  }

  /// Customizes keyboard shortcuts for a specific command.
  Future<void> setCustomShortcut(
    AppCommandId commandId,
    List<ShortcutBinding> bindings,
  ) async {
    final UserPreferences current = state.value ?? UserPreferences.defaults();
    final Map<AppCommandId, List<ShortcutBinding>> updatedShortcuts =
        Map<AppCommandId, List<ShortcutBinding>>.from(current.customShortcuts);

    updatedShortcuts[commandId] = bindings;

    final UserPreferences updated = current.copyWith(
      customShortcuts: updatedShortcuts,
    );
    state = AsyncData<UserPreferences>(updated);

    final PreferencesRepository repo = ref.read(preferencesRepositoryProvider);
    await repo.save(updated);
  }

  /// Resets a single command's shortcut back to factory default.
  Future<void> resetSingleShortcut(AppCommandId commandId) async {
    final UserPreferences current = state.value ?? UserPreferences.defaults();
    if (!current.customShortcuts.containsKey(commandId)) return;

    final Map<AppCommandId, List<ShortcutBinding>> updatedShortcuts =
        Map<AppCommandId, List<ShortcutBinding>>.from(current.customShortcuts);
    updatedShortcuts.remove(commandId);

    final UserPreferences updated = current.copyWith(
      customShortcuts: updatedShortcuts,
    );
    state = AsyncData<UserPreferences>(updated);

    final PreferencesRepository repo = ref.read(preferencesRepositoryProvider);
    await repo.save(updated);
  }

  /// Resets all customized shortcuts back to factory defaults.
  Future<void> resetAllShortcuts() async {
    final UserPreferences current = state.value ?? UserPreferences.defaults();
    if (current.customShortcuts.isEmpty) return;

    final UserPreferences updated = current.copyWith(
      customShortcuts: const <AppCommandId, List<ShortcutBinding>>{},
    );
    state = AsyncData<UserPreferences>(updated);

    final PreferencesRepository repo = ref.read(preferencesRepositoryProvider);
    await repo.save(updated);
  }

  /// Resets all preferences back to factory defaults.
  Future<void> resetToDefaults() async {
    final PreferencesRepository repo = ref.read(preferencesRepositoryProvider);
    final UserPreferences defaults = await repo.resetToDefaults();
    state = AsyncData<UserPreferences>(defaults);
  }
}

/// Provider for user preferences.
final AsyncNotifierProvider<UserPreferencesNotifier, UserPreferences>
userPreferencesProvider =
    AsyncNotifierProvider<UserPreferencesNotifier, UserPreferences>(
      UserPreferencesNotifier.new,
    );

/// Provides the active [AppDensity].
final Provider<AppDensity> densityModeProvider = Provider<AppDensity>((
  Ref ref,
) {
  final AsyncValue<UserPreferences> prefs = ref.watch(userPreferencesProvider);
  return prefs.value?.densityMode ?? AppDensity.comfortable;
});

/// Provides the active [AppShortcutRegistry] combining defaults and user overrides.
final Provider<AppShortcutRegistry> shortcutRegistryProvider =
    Provider<AppShortcutRegistry>((Ref ref) {
      final AsyncValue<UserPreferences> prefs = ref.watch(
        userPreferencesProvider,
      );
      final Map<AppCommandId, List<ShortcutBinding>> custom =
          prefs.value?.customShortcuts ??
          const <AppCommandId, List<ShortcutBinding>>{};
      return AppShortcutRegistry(customBindings: custom);
    });
