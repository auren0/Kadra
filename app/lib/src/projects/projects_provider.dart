import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kadra_engine/kadra_engine.dart';

import '../providers.dart';
import 'in_memory_project_repository.dart';
import 'models/project_summary.dart';
import 'project_repository.dart';

/// Provider for the abstract [ProjectRepository].
/// Overridable in tests with custom or empty in-memory repository.
final Provider<ProjectRepository> projectRepositoryProvider =
    Provider<ProjectRepository>((Ref ref) {
      return InMemoryProjectRepository();
    });

/// Search query for filtering projects in the Project Hub.
class ProjectSearchNotifier extends Notifier<String> {
  @override
  String build() => '';

  void updateQuery(String query) => state = query;
  void clear() => state = '';
}

final NotifierProvider<ProjectSearchNotifier, String>
projectSearchQueryProvider = NotifierProvider<ProjectSearchNotifier, String>(
  ProjectSearchNotifier.new,
);

/// Asynchronous list of projects managed in Project Hub.
class ProjectsListNotifier extends AsyncNotifier<List<ProjectSummary>> {
  @override
  Future<List<ProjectSummary>> build() async {
    final ProjectRepository repository = ref.watch(projectRepositoryProvider);
    final String query = ref.watch(projectSearchQueryProvider);
    return repository.listProjects(query: query);
  }

  /// Creates a new project and updates the list.
  Future<ProjectSummary> createProject({
    required String title,
    required int width,
    required int height,
    required String mode,
  }) async {
    final ProjectRepository repository = ref.read(projectRepositoryProvider);
    final ProjectSummary newProject = await repository.createProject(
      title: title,
      width: width,
      height: height,
      mode: mode,
    );

    // If active engine gateway supports DocumentGateway, initialize a session
    final EngineGateway gateway = ref.read(engineGatewayProvider);
    if (gateway is DocumentGateway) {
      try {
        await (gateway as DocumentGateway).createDocument(
          id: newProject.id,
          title: newProject.title,
          width: newProject.width,
          height: newProject.height,
        );
      } catch (_) {
        // Degraded or unsupported gateways gracefully handle session creation
      }
    }

    ref.invalidateSelf();
    await future;
    return newProject;
  }

  /// Deletes a project by id.
  Future<void> deleteProject(String id) async {
    final ProjectRepository repository = ref.read(projectRepositoryProvider);
    await repository.deleteProject(id);
    ref.invalidateSelf();
  }

  /// Manually refreshes the project list.
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

final AsyncNotifierProvider<ProjectsListNotifier, List<ProjectSummary>>
projectsListProvider =
    AsyncNotifierProvider<ProjectsListNotifier, List<ProjectSummary>>(
      ProjectsListNotifier.new,
    );

/// Manages crash recovery banner state.
class CrashRecoveryNotifier extends AsyncNotifier<ProjectSummary?> {
  @override
  Future<ProjectSummary?> build() async {
    final ProjectRepository repository = ref.watch(projectRepositoryProvider);
    return repository.getRecoverableProject();
  }

  Future<void> dismiss() async {
    final ProjectRepository repository = ref.read(projectRepositoryProvider);
    await repository.dismissRecovery();
    state = const AsyncData<ProjectSummary?>(null);
  }

  Future<ProjectSummary?> recover() async {
    final ProjectRepository repository = ref.read(projectRepositoryProvider);
    final ProjectSummary? recovered = await repository.recoverProject();
    state = const AsyncData<ProjectSummary?>(null);
    ref.read(projectsListProvider.notifier).refresh();
    return recovered;
  }
}

final AsyncNotifierProvider<CrashRecoveryNotifier, ProjectSummary?>
crashRecoveryProvider =
    AsyncNotifierProvider<CrashRecoveryNotifier, ProjectSummary?>(
      CrashRecoveryNotifier.new,
    );

/// Tracks the ID of the currently opened project in the editor.
class ActiveProjectIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void open(String id) => state = id;
  void close() => state = null;
}

final NotifierProvider<ActiveProjectIdNotifier, String?>
activeProjectIdProvider = NotifierProvider<ActiveProjectIdNotifier, String?>(
  ActiveProjectIdNotifier.new,
);
