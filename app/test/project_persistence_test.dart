import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/canvas/canvas_viewport_screen.dart';
import 'package:kadra_app/src/projects/in_memory_project_repository.dart';
import 'package:kadra_app/src/projects/models/project_summary.dart';
import 'package:kadra_app/src/projects/native_storage_project_repository.dart';
import 'package:kadra_app/src/projects/project_auto_saver.dart';
import 'package:kadra_app/src/projects/project_hub_view.dart';
import 'package:kadra_app/src/projects/projects_provider.dart';
import 'package:kadra_app/src/providers.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

final class _FakeProjectStorageGateway implements ProjectStorageGateway {
  final Map<String, StoredProjectMeta> _metas = <String, StoredProjectMeta>{};
  final Map<String, String> _jsons = <String, String>{};
  bool failNextSave = false;

  @override
  Future<StoredProjectMeta> createStoredProject({
    required String id,
    required String title,
    required int width,
    required int height,
    required String mode,
  }) async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final StoredProjectMeta meta = StoredProjectMeta(
      id: id,
      title: title,
      width: width,
      height: height,
      mode: mode,
      createdAtMs: now,
      updatedAtMs: now,
      snapshotCount: 1,
    );
    _metas[id] = meta;
    _jsons[id] = '{"id":"$id","title":"$title"}';
    return meta;
  }

  @override
  Future<bool> deleteStoredProject(String id) async {
    _jsons.remove(id);
    return _metas.remove(id) != null;
  }

  @override
  Future<StoredProjectMeta?> getStoredProjectMeta(String id) async =>
      _metas[id];

  @override
  Future<List<StoredProjectMeta>> listStoredProjects() async {
    final List<StoredProjectMeta> items = _metas.values.toList()
      ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return items;
  }

  @override
  Future<String> loadProjectJson(String id) async {
    final String? data = _jsons[id];
    if (data == null) throw StateError('Missing $id');
    return data;
  }

  @override
  Future<StoredProjectMeta> saveProjectJson(String projectJson) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('Simulated disk write error');
    }
    final StoredProjectMeta first = _metas.values.first;
    _jsons[first.id] = projectJson;
    final StoredProjectMeta updated = StoredProjectMeta(
      id: first.id,
      title: first.title,
      width: first.width,
      height: first.height,
      mode: first.mode,
      createdAtMs: first.createdAtMs,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      snapshotCount: first.snapshotCount + 1,
    );
    _metas[first.id] = updated;
    return updated;
  }
}

final class _FailingSaveRepository extends InMemoryProjectRepository {
  _FailingSaveRepository({super.initialProjects});

  bool failSaves = true;
  int saveCalls = 0;

  @override
  bool get isPersistent => true;

  @override
  Future<ProjectSummary> saveProjectJson(String id, String projectJson) async {
    saveCalls += 1;
    if (failSaves) {
      throw StateError('Disk full');
    }
    return super.saveProjectJson(id, projectJson);
  }
}

void main() {
  group('ProjectAutoSaver', () {
    test('debounces rapid mutations into a single persist call', () async {
      int persistCount = 0;
      String? lastSaved;
      int version = 0;

      final ProjectAutoSaver saver = ProjectAutoSaver(
        supplyJson: () async => '{"v":$version}',
        persistJson: (String json) async {
          persistCount += 1;
          lastSaved = json;
        },
        isPersistent: true,
        debounceDuration: const Duration(milliseconds: 40),
      );

      version = 1;
      saver.markDirty();
      version = 2;
      saver.markDirty();
      version = 3;
      saver.markDirty();

      expect(saver.isDirty, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(persistCount, 1);
      expect(lastSaved, '{"v":3}');
      expect(saver.isDirty, isFalse);
      expect(saver.lastError, isNull);
      saver.dispose();
    });

    test(
      'surfaces write error without clearing dirty and supports retry',
      () async {
        bool shouldFail = true;
        int attempts = 0;

        final ProjectAutoSaver saver = ProjectAutoSaver(
          supplyJson: () async => '{"v":1}',
          persistJson: (String json) async {
            attempts += 1;
            if (shouldFail) {
              throw StateError('Simulated I/O failure');
            }
          },
          isPersistent: true,
          debounceDuration: const Duration(seconds: 5),
        );

        saver.markDirty();
        final bool firstResult = await saver.flush();
        expect(firstResult, isFalse);
        expect(attempts, 1);
        expect(saver.isDirty, isTrue);
        expect(saver.lastError, contains('Simulated I/O failure'));

        shouldFail = false;
        final bool retryResult = await saver.retry();
        expect(retryResult, isTrue);
        expect(attempts, 2);
        expect(saver.isDirty, isFalse);
        expect(saver.lastError, isNull);
        saver.dispose();
      },
    );
  });

  group('NativeStorageProjectRepository', () {
    test('CRUD and search delegate to ProjectStorageGateway', () async {
      final _FakeProjectStorageGateway gateway = _FakeProjectStorageGateway();
      final NativeStorageProjectRepository repo =
          NativeStorageProjectRepository(storage: gateway);

      expect(repo.isPersistent, isTrue);
      final ProjectSummary created = await repo.createProject(
        title: 'Poster Alpha',
        width: 1080,
        height: 1350,
        mode: 'design',
      );
      expect(created.title, 'Poster Alpha');

      final List<ProjectSummary> all = await repo.listProjects();
      expect(all, hasLength(1));
      expect(await repo.listProjects(query: 'alpha'), hasLength(1));
      expect(await repo.listProjects(query: 'missing'), isEmpty);

      final String? loaded = await repo.loadProjectJson(created.id);
      expect(loaded, contains('Poster Alpha'));

      await repo.saveProjectJson(created.id, '{"id":"${created.id}","v":2}');
      expect(await repo.loadProjectJson(created.id), contains('"v":2'));

      await repo.deleteProject(created.id);
      expect(await repo.listProjects(), isEmpty);
    });
  });

  group('Persistence UI & Error Surfacing', () {
    testWidgets(
      'ProjectHubView shows ephemeral banner for in-memory repo and hides it for persistent repo',
      (WidgetTester tester) async {
        final InMemoryProjectRepository memoryRepo = InMemoryProjectRepository(
          initialProjects: const <ProjectSummary>[],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              engineGatewayProvider.overrideWithValue(FakeEngineGateway()),
              projectRepositoryProvider.overrideWithValue(memoryRepo),
            ],
            child: AppThemeScope(
              data: AppThemeData.dark(),
              child: const Directionality(
                textDirection: TextDirection.ltr,
                child: ProjectHubView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('ephemeral-storage-banner')),
          findsOneWidget,
        );

        final NativeStorageProjectRepository persistentRepo =
            NativeStorageProjectRepository(
              storage: _FakeProjectStorageGateway(),
            );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              engineGatewayProvider.overrideWithValue(FakeEngineGateway()),
              projectRepositoryProvider.overrideWithValue(persistentRepo),
            ],
            child: AppThemeScope(
              data: AppThemeData.dark(),
              child: const Directionality(
                textDirection: TextDirection.ltr,
                child: ProjectHubView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('ephemeral-storage-banner')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'CanvasViewportScreen surfaces save error on close instead of failing silently',
      (WidgetTester tester) async {
        final DateTime now = DateTime.now();
        final _FailingSaveRepository failingRepo = _FailingSaveRepository(
          initialProjects: <ProjectSummary>[
            ProjectSummary(
              id: 'proj-err',
              title: 'Error Test',
              width: 1080,
              height: 1080,
              mode: 'design',
              createdAt: now,
              updatedAt: now,
            ),
          ],
        );
        bool closed = false;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              engineGatewayProvider.overrideWithValue(FakeEngineGateway()),
              projectRepositoryProvider.overrideWithValue(failingRepo),
            ],
            child: AppThemeScope(
              data: AppThemeData.dark(),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: SizedBox(
                  width: 1280,
                  height: 800,
                  child: CanvasViewportScreen(
                    projectId: 'proj-err',
                    onClose: () => closed = true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Trigger a real document mutation via the layer visibility toggle.
        final Finder visibilityBtn = find.bySemanticsLabel(RegExp('Hide|Show'));
        expect(visibilityBtn, findsWidgets);
        await tester.tap(visibilityBtn.first);
        await tester.pumpAndSettle();

        // Attempt to close editor -> flush fails -> error banner shown & stays open.
        await tester.tap(find.bySemanticsLabel('Close Editor'));
        await tester.pumpAndSettle();

        expect(closed, isFalse);
        expect(
          find.byKey(const ValueKey<String>('project-save-error-banner')),
          findsOneWidget,
        );
        expect(find.textContaining('Disk full'), findsOneWidget);

        // Recover disk and click Retry -> error clears, then Close succeeds.
        failingRepo.failSaves = false;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('project-save-error-banner')),
          findsNothing,
        );

        await tester.tap(find.bySemanticsLabel('Close Editor'));
        await tester.pumpAndSettle();
        expect(closed, isTrue);
      },
    );
  });
}
