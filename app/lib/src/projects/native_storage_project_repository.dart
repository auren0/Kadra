import 'package:kadra_engine/kadra_engine.dart';

import 'models/project_summary.dart';
import 'project_repository.dart';

/// Persistent [ProjectRepository] backed by Rust `kadra_storage` (SQLite WAL).
final class NativeStorageProjectRepository implements ProjectRepository {
  NativeStorageProjectRepository({required this.storage});

  final ProjectStorageGateway storage;
  static int _idCounter = 0;

  @override
  bool get isPersistent => true;

  @override
  Future<List<ProjectSummary>> listProjects({String? query}) async {
    final List<StoredProjectMeta> metas = await storage.listStoredProjects();
    final List<ProjectSummary> summaries = metas
        .map(_toSummary)
        .toList(growable: false);

    if (query != null && query.trim().isNotEmpty) {
      final String q = query.trim().toLowerCase();
      return summaries
          .where((ProjectSummary p) => p.title.toLowerCase().contains(q))
          .toList(growable: false);
    }
    return summaries;
  }

  @override
  Future<ProjectSummary> createProject({
    required String title,
    required int width,
    required int height,
    required String mode,
  }) async {
    final int nowUs = DateTime.now().microsecondsSinceEpoch;
    _idCounter += 1;
    final String id = 'proj-$nowUs-$_idCounter';
    final StoredProjectMeta meta = await storage.createStoredProject(
      id: id,
      title: title.trim().isEmpty ? 'Untitled Project' : title.trim(),
      width: width,
      height: height,
      mode: mode,
    );
    return _toSummary(meta);
  }

  @override
  Future<void> deleteProject(String id) async {
    await storage.deleteStoredProject(id);
  }

  @override
  Future<ProjectSummary?> getProject(String id) async {
    final StoredProjectMeta? meta = await storage.getStoredProjectMeta(id);
    return meta == null ? null : _toSummary(meta);
  }

  @override
  Future<String?> loadProjectJson(String id) async {
    return storage.loadProjectJson(id);
  }

  @override
  Future<ProjectSummary> saveProjectJson(String id, String projectJson) async {
    final StoredProjectMeta meta = await storage.saveProjectJson(projectJson);
    return _toSummary(meta);
  }

  @override
  Future<ProjectSummary?> getRecoverableProject() async => null;

  @override
  Future<void> dismissRecovery() async {}

  @override
  Future<ProjectSummary?> recoverProject() async => null;

  static ProjectSummary _toSummary(StoredProjectMeta meta) => ProjectSummary(
    id: meta.id,
    title: meta.title,
    width: meta.width,
    height: meta.height,
    mode: meta.mode,
    createdAt: DateTime.fromMillisecondsSinceEpoch(meta.createdAtMs),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(meta.updatedAtMs),
  );
}
