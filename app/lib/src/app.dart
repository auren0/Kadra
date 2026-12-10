import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';

import 'commands/app_commands.dart';
import 'commands/shortcut_registry.dart';
import 'providers.dart';
import 'settings/settings_provider.dart';
import 'shell/home_shell.dart';

/// Root widget. Uses [WidgetsApp] — no MaterialApp/CupertinoApp (ADR-0002).
class KadraApp extends ConsumerWidget {
  const KadraApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppThemeMode mode = ref.watch(themeModeProvider);
    final AppDensity density = ref.watch(densityModeProvider);
    final AppShortcutRegistry shortcutRegistry = ref.watch(
      shortcutRegistryProvider,
    );
    final Map<ShortcutActivator, Intent> shortcuts = shortcutRegistry
        .buildShortcutsMap();

    return WidgetsApp(
      title: 'Kadra',
      color: AppPalette.accent500,
      debugShowCheckedModeBanner: false,
      initialRoute: '/',
      onGenerateRoute: (RouteSettings settings) => PageRouteBuilder<void>(
        settings: settings,
        pageBuilder: (BuildContext context, _, _) => const HomeShell(),
      ),
      builder: (BuildContext context, Widget? child) {
        final Brightness brightness = resolveBrightness(
          mode,
          MediaQuery.platformBrightnessOf(context),
        );
        final AppThemeData theme = AppThemeData.forBrightness(
          brightness,
          density: density,
        );
        return AppThemeScope(
          data: theme,
          child: Shortcuts(
            shortcuts: shortcuts,
            child: Actions(
              actions: <Type, Action<Intent>>{
                ToggleThemeIntent: CallbackAction<ToggleThemeIntent>(
                  onInvoke: (_) {
                    ref
                        .read(themeModeProvider.notifier)
                        .toggle(MediaQuery.platformBrightnessOf(context));
                    return null;
                  },
                ),
              },
              child: ColoredBox(
                color: theme.colors.background,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}
