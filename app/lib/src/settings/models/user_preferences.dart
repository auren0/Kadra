import 'package:flutter/foundation.dart';
import 'package:kadra_design/kadra_design.dart';

import '../../commands/app_commands.dart';
import 'shortcut_binding.dart';

/// Current schema version of stored user preferences.
const int currentPreferencesFormatVersion = 1;

/// Strongly typed user preferences model for Kadra.
///
/// Encapsulates visual settings (theme mode, UI density), workspace paths
/// (scratch disk), and custom keyboard shortcut bindings.
@immutable
class UserPreferences {
  const UserPreferences({
    this.formatVersion = currentPreferencesFormatVersion,
    this.themeMode = AppThemeMode.system,
    this.densityMode = AppDensity.comfortable,
    required this.scratchDiskPath,
    this.customShortcuts = const <AppCommandId, List<ShortcutBinding>>{},
  });

  /// The schema format version for forward/backward compatibility migrations.
  final int formatVersion;

  /// Active theme mode: system, light, or dark.
  final AppThemeMode themeMode;

  /// UI density mode: compact (desktop pointer) or comfortable (touch/default).
  final AppDensity densityMode;

  /// Local path for scratch disk storage (thumbnails, audio cache, proxy media).
  final String scratchDiskPath;

  /// User-customized shortcut bindings overriding defaults for specific commands.
  final Map<AppCommandId, List<ShortcutBinding>> customShortcuts;

  /// Computes default preferences for the given host platform.
  factory UserPreferences.defaults({TargetPlatform? platform}) {
    return UserPreferences(
      formatVersion: currentPreferencesFormatVersion,
      themeMode: AppThemeMode.system,
      densityMode: AppDensity.comfortable,
      scratchDiskPath: defaultScratchDiskPath(platform: platform),
      customShortcuts: const <AppCommandId, List<ShortcutBinding>>{},
    );
  }

  /// Returns the recommended default scratch disk path for the given platform.
  static String defaultScratchDiskPath({TargetPlatform? platform}) {
    final TargetPlatform target = platform ?? defaultTargetPlatform;
    if (kIsWeb) {
      return '/kadra/scratch';
    }

    switch (target) {
      case TargetPlatform.linux:
        return '~/.cache/kadra/scratch';
      case TargetPlatform.macOS:
        return '~/Library/Caches/kadra/scratch';
      case TargetPlatform.windows:
        return '%LOCALAPPDATA%\\kadra\\scratch';
      case TargetPlatform.android:
      case TargetPlatform.iOS:
      case TargetPlatform.fuchsia:
        return 'app_cache/kadra/scratch';
    }
  }

  /// Creates a copy with the given fields replaced.
  UserPreferences copyWith({
    int? formatVersion,
    AppThemeMode? themeMode,
    AppDensity? densityMode,
    String? scratchDiskPath,
    Map<AppCommandId, List<ShortcutBinding>>? customShortcuts,
  }) {
    return UserPreferences(
      formatVersion: formatVersion ?? this.formatVersion,
      themeMode: themeMode ?? this.themeMode,
      densityMode: densityMode ?? this.densityMode,
      scratchDiskPath: scratchDiskPath ?? this.scratchDiskPath,
      customShortcuts: customShortcuts ?? this.customShortcuts,
    );
  }

  /// Serializes preferences to a JSON-compatible map.
  Map<String, dynamic> toJson() {
    final Map<String, dynamic> shortcutsJson = <String, dynamic>{};
    for (final MapEntry<AppCommandId, List<ShortcutBinding>> entry
        in customShortcuts.entries) {
      shortcutsJson[entry.key.name] = entry.value
          .map((b) => b.toJson())
          .toList();
    }

    return <String, dynamic>{
      'formatVersion': formatVersion,
      'themeMode': themeMode.name,
      'densityMode': densityMode.name,
      'scratchDiskPath': scratchDiskPath,
      'customShortcuts': shortcutsJson,
    };
  }

  /// Deserializes preferences from JSON.
  ///
  /// Throws [FormatException] if the schema version is invalid or incompatible.
  factory UserPreferences.fromJson(Map<String, dynamic> json) {
    final int version = json['formatVersion'] as int? ?? 1;
    if (version > currentPreferencesFormatVersion) {
      throw FormatException(
        'Unsupported preferences format version: $version (maximum supported: $currentPreferencesFormatVersion)',
      );
    }

    // Theme mode
    final String themeName = json['themeMode'] as String? ?? 'system';
    final AppThemeMode theme = switch (themeName) {
      'light' => AppThemeMode.light,
      'dark' => AppThemeMode.dark,
      _ => AppThemeMode.system,
    };

    // Density mode
    final String densityName = json['densityMode'] as String? ?? 'comfortable';
    final AppDensity density = switch (densityName) {
      'compact' => AppDensity.compact,
      _ => AppDensity.comfortable,
    };

    // Scratch disk path
    final String scratch =
        json['scratchDiskPath'] as String? ?? defaultScratchDiskPath();

    // Custom shortcuts
    final Map<AppCommandId, List<ShortcutBinding>> shortcuts =
        <AppCommandId, List<ShortcutBinding>>{};
    final dynamic rawShortcuts = json['customShortcuts'];
    if (rawShortcuts is Map<String, dynamic>) {
      for (final MapEntry<String, dynamic> entry in rawShortcuts.entries) {
        final AppCommandId? commandId = _parseCommandId(entry.key);
        if (commandId != null && entry.value is List<dynamic>) {
          final List<ShortcutBinding> bindings = (entry.value as List<dynamic>)
              .whereType<Map<String, dynamic>>()
              .map(ShortcutBinding.fromJson)
              .toList();
          shortcuts[commandId] = bindings;
        }
      }
    }

    return UserPreferences(
      formatVersion: version,
      themeMode: theme,
      densityMode: density,
      scratchDiskPath: scratch,
      customShortcuts: shortcuts,
    );
  }

  static AppCommandId? _parseCommandId(String name) {
    for (final AppCommandId id in AppCommandId.values) {
      if (id.name == name) return id;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserPreferences &&
          runtimeType == other.runtimeType &&
          formatVersion == other.formatVersion &&
          themeMode == other.themeMode &&
          densityMode == other.densityMode &&
          scratchDiskPath == other.scratchDiskPath &&
          mapEquals(customShortcuts, other.customShortcuts);

  @override
  int get hashCode => Object.hash(
    formatVersion,
    themeMode,
    densityMode,
    scratchDiskPath,
    customShortcuts.length,
  );
}
