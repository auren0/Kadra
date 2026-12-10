import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';

import '../assets/asset_library_view.dart';
import '../canvas/canvas_viewport_screen.dart';
import '../projects/project_hub_view.dart';
import '../projects/projects_provider.dart';
import '../settings/settings_view.dart';

enum _Destination { home, projects, assets, settings }

extension on _Destination {
  String get label => switch (this) {
    _Destination.home => 'Home',
    _Destination.projects => 'Projects',
    _Destination.assets => 'Assets',
    _Destination.settings => 'Settings',
  };

  AppIconGlyph get icon => switch (this) {
    _Destination.home => AppIcons.home,
    _Destination.projects => AppIcons.folder,
    _Destination.assets => AppIcons.image,
    _Destination.settings => AppIcons.settings,
  };
}

/// Adaptive application shell (placeholder for the start screen).
///
/// compact → bottom bar · medium → icon rail · expanded/large → sidebar.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  _Destination _selected = _Destination.home;

  void _select(_Destination d) => setState(() => _selected = d);

  @override
  Widget build(BuildContext context) {
    final String? activeProjectId = ref.watch(activeProjectIdProvider);
    if (activeProjectId != null) {
      return SafeArea(child: CanvasViewportScreen(projectId: activeProjectId));
    }

    return SafeArea(
      child: AdaptiveLayout(
        builder: (BuildContext context, WindowClass windowClass) {
          final Widget content = _HomeContent(destination: _selected);
          switch (windowClass) {
            case WindowClass.compact:
              return Column(
                children: <Widget>[
                  Expanded(child: content),
                  _BottomBar(selected: _selected, onSelect: _select),
                ],
              );
            case WindowClass.medium:
              return Row(
                children: <Widget>[
                  _NavRail(
                    selected: _selected,
                    onSelect: _select,
                    extended: false,
                  ),
                  Expanded(child: content),
                ],
              );
            case WindowClass.expanded:
            case WindowClass.large:
              return Row(
                children: <Widget>[
                  _NavRail(
                    selected: _selected,
                    onSelect: _select,
                    extended: true,
                  ),
                  Expanded(child: content),
                ],
              );
          }
        },
      ),
    );
  }
}

class _NavRail extends StatelessWidget {
  const _NavRail({
    required this.selected,
    required this.onSelect,
    required this.extended,
  });

  final _Destination selected;
  final ValueChanged<_Destination> onSelect;
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    return Container(
      key: ValueKey<String>(extended ? 'sidebar' : 'rail'),
      width: extended ? 232 : 72,
      decoration: BoxDecoration(
        color: theme.colors.surface,
        border: Border(right: BorderSide(color: theme.colors.border)),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: extended
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.center,
        children: <Widget>[
          for (final _Destination d in _Destination.values)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: extended
                  ? _SidebarItem(
                      destination: d,
                      selected: d == selected,
                      onTap: () => onSelect(d),
                    )
                  : AppIconButton(
                      icon: d.icon,
                      semanticLabel: d.label,
                      selected: d == selected,
                      onPressed: () => onSelect(d),
                    ),
            ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _Destination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    return AppPressable(
      onPressed: onTap,
      selected: selected,
      builder: (BuildContext context, Set<WidgetState> states) {
        final bool highlight =
            selected ||
            states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed);
        return Container(
          constraints: BoxConstraints(minHeight: theme.density.minHitTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          decoration: BoxDecoration(
            color: highlight ? theme.colors.surfaceHover : null,
            borderRadius: BorderRadius.circular(AppRadii.md),
            boxShadow: states.contains(WidgetState.focused)
                ? <BoxShadow>[
                    BoxShadow(color: theme.colors.focusRing, spreadRadius: 2),
                  ]
                : null,
          ),
          child: Row(
            children: <Widget>[
              AppIcon(
                destination.icon,
                filled: selected,
                color: selected ? theme.colors.accent : null,
              ),
              const SizedBox(width: AppSpacing.md),
              Text(
                destination.label,
                style: selected
                    ? theme.typography.bodyStrong
                    : theme.typography.body,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.selected, required this.onSelect});

  final _Destination selected;
  final ValueChanged<_Destination> onSelect;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    return Container(
      key: const ValueKey<String>('bottom-bar'),
      decoration: BoxDecoration(
        color: theme.colors.surface,
        border: Border(top: BorderSide(color: theme.colors.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          for (final _Destination d in _Destination.values)
            AppIconButton(
              icon: d.icon,
              semanticLabel: d.label,
              selected: d == selected,
              onPressed: () => onSelect(d),
            ),
        ],
      ),
    );
  }
}

class _HomeContent extends StatelessWidget {
  const _HomeContent({required this.destination});

  final _Destination destination;

  @override
  Widget build(BuildContext context) {
    return switch (destination) {
      _Destination.home || _Destination.projects => const ProjectHubView(),
      _Destination.assets => const AssetLibraryView(),
      _Destination.settings => const SettingsView(),
    };
  }
}
