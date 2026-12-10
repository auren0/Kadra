import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Intents of app-level commands. Editor commands (undo, redo, delete…) are
/// declared here so that menus, the command palette and shortcuts share one
/// definition; handlers are bound by the screen that owns the state.
class ToggleThemeIntent extends Intent {
  const ToggleThemeIntent();
}

class NewDesignIntent extends Intent {
  const NewDesignIntent();
}

class NewVideoIntent extends Intent {
  const NewVideoIntent();
}

class OpenProjectIntent extends Intent {
  const OpenProjectIntent();
}

class UndoIntent extends Intent {
  const UndoIntent();
}

class RedoIntent extends Intent {
  const RedoIntent();
}

class CommandPaletteIntent extends Intent {
  const CommandPaletteIntent();
}

/// Stable command identifiers (used for future user-customisable bindings).
enum AppCommandId {
  toggleTheme,
  newDesign,
  newVideo,
  openProject,
  undo,
  redo,
  commandPalette,
}

/// A command definition: id, label, intent and default key binding.
@immutable
final class AppCommand {
  const AppCommand({
    required this.id,
    required this.label,
    required this.intent,
    required this.activators,
  });

  final AppCommandId id;
  final String label;
  final Intent intent;
  final List<SingleActivator> activators;
}

/// Default command table for a platform. Apple platforms use ⌘, others Ctrl.
List<AppCommand> defaultCommands(TargetPlatform platform) {
  final bool apple =
      platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;
  SingleActivator mod(LogicalKeyboardKey key, {bool shift = false}) =>
      SingleActivator(key, meta: apple, control: !apple, shift: shift);

  return <AppCommand>[
    AppCommand(
      id: AppCommandId.toggleTheme,
      label: 'Toggle light/dark theme',
      intent: const ToggleThemeIntent(),
      activators: <SingleActivator>[mod(LogicalKeyboardKey.keyL, shift: true)],
    ),
    AppCommand(
      id: AppCommandId.newDesign,
      label: 'New design',
      intent: const NewDesignIntent(),
      activators: <SingleActivator>[mod(LogicalKeyboardKey.keyN)],
    ),
    AppCommand(
      id: AppCommandId.newVideo,
      label: 'New video',
      intent: const NewVideoIntent(),
      activators: <SingleActivator>[mod(LogicalKeyboardKey.keyN, shift: true)],
    ),
    AppCommand(
      id: AppCommandId.openProject,
      label: 'Open project',
      intent: const OpenProjectIntent(),
      activators: <SingleActivator>[mod(LogicalKeyboardKey.keyO)],
    ),
    AppCommand(
      id: AppCommandId.undo,
      label: 'Undo',
      intent: const UndoIntent(),
      activators: <SingleActivator>[mod(LogicalKeyboardKey.keyZ)],
    ),
    AppCommand(
      id: AppCommandId.redo,
      label: 'Redo',
      intent: const RedoIntent(),
      activators: <SingleActivator>[
        mod(LogicalKeyboardKey.keyZ, shift: true),
        if (!apple) mod(LogicalKeyboardKey.keyY),
      ],
    ),
    AppCommand(
      id: AppCommandId.commandPalette,
      label: 'Command palette',
      intent: const CommandPaletteIntent(),
      activators: <SingleActivator>[mod(LogicalKeyboardKey.keyK)],
    ),
  ];
}

/// Flattens commands into a [Shortcuts] map.
Map<ShortcutActivator, Intent> shortcutsFor(List<AppCommand> commands) =>
    <ShortcutActivator, Intent>{
      for (final AppCommand c in commands)
        for (final SingleActivator a in c.activators) a: c.intent,
    };
