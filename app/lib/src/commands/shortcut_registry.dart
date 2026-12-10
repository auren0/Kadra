import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../settings/models/shortcut_binding.dart';
import 'app_commands.dart';

/// Conflict information when attempting to bind a shortcut already in use.
@immutable
class ShortcutConflict {
  const ShortcutConflict({
    required this.collidingCommandId,
    required this.collidingCommandLabel,
    required this.binding,
  });

  final AppCommandId collidingCommandId;
  final String collidingCommandLabel;
  final ShortcutBinding binding;

  String formatMessage(TargetPlatform platform) {
    return 'Shortcut "${binding.format(platform)}" is already assigned to "$collidingCommandLabel".';
  }
}

/// Registry managing active keyboard shortcuts, conflict detection, and user customisations.
class AppShortcutRegistry {
  AppShortcutRegistry({
    TargetPlatform? platform,
    Map<AppCommandId, List<ShortcutBinding>> customBindings =
        const <AppCommandId, List<ShortcutBinding>>{},
  }) : _platform = platform ?? defaultTargetPlatform,
       _customBindings = Map<AppCommandId, List<ShortcutBinding>>.from(
         customBindings,
       ) {
    _defaults = defaultCommands(_platform);
  }

  final TargetPlatform _platform;
  final Map<AppCommandId, List<ShortcutBinding>> _customBindings;
  late final List<AppCommand> _defaults;

  TargetPlatform get platform => _platform;

  /// Returns all registered commands in standard order.
  List<AppCommand> get allCommands => _defaults;

  /// Returns the custom overrides map.
  Map<AppCommandId, List<ShortcutBinding>> get customBindings =>
      Map<AppCommandId, List<ShortcutBinding>>.unmodifiable(_customBindings);

  /// Returns the active bindings for [commandId] (custom if set, otherwise defaults).
  List<ShortcutBinding> getBindingsFor(AppCommandId commandId) {
    final List<ShortcutBinding>? custom = _customBindings[commandId];
    if (custom != null && custom.isNotEmpty) {
      return custom;
    }

    final AppCommand? cmd = _defaults
        .where((c) => c.id == commandId)
        .firstOrNull;
    if (cmd == null) return const <ShortcutBinding>[];

    return cmd.activators.map(ShortcutBinding.fromSingleActivator).toList();
  }

  /// Returns the default factory bindings for [commandId].
  List<ShortcutBinding> getDefaultBindingsFor(AppCommandId commandId) {
    final AppCommand? cmd = _defaults
        .where((c) => c.id == commandId)
        .firstOrNull;
    if (cmd == null) return const <ShortcutBinding>[];
    return cmd.activators.map(ShortcutBinding.fromSingleActivator).toList();
  }

  /// Whether [commandId] currently has custom overrides applied.
  bool isCustomized(AppCommandId commandId) {
    return _customBindings.containsKey(commandId);
  }

  /// Checks if [candidate] conflicts with any command other than [forCommandId].
  ShortcutConflict? checkConflict({
    required AppCommandId forCommandId,
    required ShortcutBinding candidate,
  }) {
    for (final AppCommand cmd in _defaults) {
      if (cmd.id == forCommandId) continue;

      final List<ShortcutBinding> activeBindings = getBindingsFor(cmd.id);
      for (final ShortcutBinding existing in activeBindings) {
        if (existing.matches(candidate)) {
          return ShortcutConflict(
            collidingCommandId: cmd.id,
            collidingCommandLabel: cmd.label,
            binding: candidate,
          );
        }
      }
    }
    return null;
  }

  /// Generates the flattened [Map<ShortcutActivator, Intent>] for Flutter's [Shortcuts] widget.
  Map<ShortcutActivator, Intent> buildShortcutsMap() {
    final Map<ShortcutActivator, Intent> map = <ShortcutActivator, Intent>{};

    for (final AppCommand cmd in _defaults) {
      final List<ShortcutBinding> bindings = getBindingsFor(cmd.id);
      for (final ShortcutBinding binding in bindings) {
        map[binding.toSingleActivator()] = cmd.intent;
      }
    }

    return map;
  }
}
