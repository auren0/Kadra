import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

import '../commands/app_commands.dart';
import '../providers.dart';
import 'models/project_summary.dart';
import 'projects_provider.dart';
import 'widgets/crash_recovery_banner.dart';
import 'widgets/new_project_dialog.dart';
import 'widgets/project_card.dart';

/// Main screen of Kadra Project Hub.
///
/// Provides recent projects management, search, adaptive card grid,
/// crash recovery banner, and new project preset creation.
class ProjectHubView extends ConsumerStatefulWidget {
  const ProjectHubView({super.key, this.onOpenProject});

  /// Optional callback invoked when a project is opened.
  final ValueChanged<ProjectSummary>? onOpenProject;

  @override
  ConsumerState<ProjectHubView> createState() => _ProjectHubViewState();
}

class _ProjectHubViewState extends ConsumerState<ProjectHubView> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_handleSearch);
  }

  @override
  void dispose() {
    _searchController.removeListener(_handleSearch);
    _searchController.dispose();
    super.dispose();
  }

  void _handleSearch() {
    ref
        .read(projectSearchQueryProvider.notifier)
        .updateQuery(_searchController.text);
  }

  void _openNewProjectDialog() {
    showNewProjectDialog(
      context,
      onCreate:
          ({
            required String title,
            required int width,
            required int height,
            required String mode,
          }) {
            return ref
                .read(projectsListProvider.notifier)
                .createProject(
                  title: title,
                  width: width,
                  height: height,
                  mode: mode,
                );
          },
    );
  }

  void _handleOpen(ProjectSummary project) {
    ref.read(activeProjectIdProvider.notifier).open(project.id);
    widget.onOpenProject?.call(project);
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;
    final bool dark = theme.brightness == Brightness.dark;

    final AsyncValue<List<ProjectSummary>> projectsAsync = ref.watch(
      projectsListProvider,
    );
    final AsyncValue<ProjectSummary?> recoveryAsync = ref.watch(
      crashRecoveryProvider,
    );
    final AsyncValue<EngineInfo> engine = ref.watch(engineInfoProvider);
    final EngineStatus engineStatus = ref.watch(engineStatusProvider);
    final bool isPersistentStorage = ref.watch(
      projectRepositoryProvider.select((repo) => repo.isPersistent),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Hub Header
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Kadra', style: theme.typography.display),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'Free, local-first design & video editor',
                      style: theme.typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              AppIconButton(
                icon: dark ? AppIcons.themeLight : AppIcons.themeDark,
                semanticLabel: dark
                    ? 'Switch to light theme'
                    : 'Switch to dark theme',
                onPressed: () =>
                    Actions.invoke(context, const ToggleThemeIntent()),
              ),
              const SizedBox(width: AppSpacing.md),
              AppButton(
                label: 'New Project',
                icon: AppIcons.add,
                variant: AppButtonVariant.primary,
                onPressed: _openNewProjectDialog,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Engine Status Indicator
          AppSurface(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: <Widget>[
                AppIcon(
                  switch (engineStatus) {
                    EngineStatus.ready => AppIcons.checkmark,
                    EngineStatus.degraded => AppIcons.warning,
                    EngineStatus.failed => AppIcons.error,
                    EngineStatus.initializing => AppIcons.info,
                  },
                  size: AppIconSize.sm,
                  color: switch (engineStatus) {
                    EngineStatus.ready => colors.accent,
                    EngineStatus.degraded => colors.warning,
                    EngineStatus.failed => colors.danger,
                    EngineStatus.initializing => colors.textSecondary,
                  },
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    switch (engine) {
                      AsyncData<EngineInfo>(:final EngineInfo value) =>
                        'Engine: ${value.backend} ${value.version}',
                      AsyncError<EngineInfo>(:final Object error) =>
                        'Engine error: $error',
                      _ => 'Engine: starting…',
                    },
                    key: const ValueKey<String>('engine-status'),
                    style: theme.typography.mono,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Non-persistent storage notice (Web or in-memory fallback)
          if (!isPersistentStorage) ...<Widget>[
            AppSurface(
              key: const ValueKey<String>('ephemeral-storage-banner'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  AppIcon(
                    AppIcons.warning,
                    size: AppIconSize.sm,
                    color: colors.warning,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      kIsWeb
                          ? 'Web preview uses in-memory storage: projects will not be saved after page reload.'
                          : 'In-memory storage active: projects will not be saved to disk.',
                      style: theme.typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],

          // Crash Recovery Banner (Shown only if present)
          recoveryAsync.maybeWhen(
            data: (ProjectSummary? project) {
              if (project == null) return const SizedBox.shrink();
              return CrashRecoveryBanner(
                project: project,
                onRecover: () {
                  ref.read(crashRecoveryProvider.notifier).recover();
                },
                onDismiss: () {
                  ref.read(crashRecoveryProvider.notifier).dismiss();
                },
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),

          // Search Bar
          Row(
            children: <Widget>[
              Expanded(
                child: AppTextField(
                  controller: _searchController,
                  placeholder: 'Search projects by title…',
                  prefix: AppIcon(
                    AppIcons.search,
                    size: AppIconSize.sm,
                    color: colors.textSecondary,
                  ),
                  suffix: _searchController.text.isNotEmpty
                      ? AppIconButton(
                          icon: AppIcons.close,
                          semanticLabel: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                          },
                        )
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),

          // Recent Projects Section Header
          Row(
            children: <Widget>[
              Expanded(
                child: Text('Recent Projects', style: theme.typography.heading),
              ),
              projectsAsync.maybeWhen(
                data: (List<ProjectSummary> projects) => Text(
                  '${projects.length} ${projects.length == 1 ? 'project' : 'projects'}',
                  style: theme.typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                orElse: () => const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Projects Grid or Empty / Loading / Error State
          projectsAsync.when(
            loading: () => Container(
              height: 200,
              alignment: Alignment.center,
              child: Text(
                'Loading projects…',
                style: theme.typography.body.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
            error: (Object error, _) => AppSurface(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: <Widget>[
                  AppIcon(
                    AppIcons.error,
                    color: colors.danger,
                    size: AppIconSize.md,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'Failed to load projects: $error',
                      style: theme.typography.body.copyWith(
                        color: colors.danger,
                      ),
                    ),
                  ),
                  AppButton(
                    label: 'Retry',
                    variant: AppButtonVariant.secondary,
                    onPressed: () {
                      ref.read(projectsListProvider.notifier).refresh();
                    },
                  ),
                ],
              ),
            ),
            data: (List<ProjectSummary> projects) {
              if (projects.isEmpty) {
                return _EmptyProjectsView(
                  onNewProject: _openNewProjectDialog,
                  isSearchFiltered: _searchController.text.trim().isNotEmpty,
                );
              }

              return LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double width = constraints.maxWidth;
                  final int crossAxisCount = width < 540
                      ? 1
                      : width < 880
                      ? 2
                      : width < 1200
                      ? 3
                      : 4;

                  return GridView.builder(
                    key: const ValueKey<String>('projects-grid'),
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: AppSpacing.md,
                      mainAxisSpacing: AppSpacing.md,
                      childAspectRatio: 1.25,
                    ),
                    itemCount: projects.length,
                    itemBuilder: (BuildContext context, int index) {
                      final ProjectSummary project = projects[index];
                      return ProjectCard(project: project, onOpen: _handleOpen);
                    },
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _EmptyProjectsView extends StatelessWidget {
  const _EmptyProjectsView({
    required this.onNewProject,
    required this.isSearchFiltered,
  });

  final VoidCallback onNewProject;
  final bool isSearchFiltered;

  @override
  Widget build(BuildContext context) {
    final AppThemeData theme = AppTheme.of(context);
    final AppColors colors = theme.colors;

    return Container(
      key: const ValueKey<String>('empty-projects-view'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xxxl,
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: colors.surfaceSunken,
              shape: BoxShape.circle,
              border: Border.all(color: colors.border),
            ),
            child: Center(
              child: AppIcon(
                AppIcons.folderOpen,
                size: AppIconSize.lg,
                color: colors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            isSearchFiltered ? 'No matching projects found' : 'No projects yet',
            style: theme.typography.title,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            isSearchFiltered
                ? 'Try a different search term or clear the filter.'
                : 'Create your first graphic design or video project to get started.',
            style: theme.typography.caption.copyWith(
              color: colors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'New Project',
            icon: AppIcons.add,
            variant: AppButtonVariant.primary,
            onPressed: onNewProject,
          ),
        ],
      ),
    );
  }
}
