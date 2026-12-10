import 'dart:convert';
import 'dart:io';

import 'package:kadra_engine/kadra_engine.dart';
import 'package:test/test.dart';

void main() {
  group(
    'Native Rust FFI Project Storage Persistence (Linux)',
    () {
      late Directory tempDir;

      setUp(() {
        tempDir = Directory.systemTemp.createTempSync(
          'kadra_project_storage_ffi_test_',
        );
      });

      tearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      test(
        'create, modify via DocumentSession, save, close, reopen and compare',
        () async {
          // 1. First app session: create project, modify document, save, close.
          final NativeEngineGateway gateway1 = await NativeEngineGateway.create(
            storageDir: tempDir.path,
          );
          try {
            final StoredProjectMeta created = await gateway1
                .createStoredProject(
                  id: 'proj-restart-1',
                  title: 'Restart Persistence Test',
                  width: 1920,
                  height: 1080,
                  mode: 'design',
                );
            expect(created.id, 'proj-restart-1');
            expect(created.title, 'Restart Persistence Test');
            expect(created.width, 1920);
            expect(created.height, 1080);
            expect(created.mode, 'design');
            expect(created.snapshotCount, 1);

            // Confirm SQLite database file exists inside tempDir only.
            expect(File('${tempDir.path}/kadra.db').existsSync(), isTrue);

            final String initialJson = await gateway1.loadProjectJson(
              created.id,
            );
            final EngineDocumentSession doc1 = await gateway1.openDocument(
              json: initialJson,
            );
            try {
              await doc1.applyDocumentOp(
                DocumentOp.updateNodeName(
                  sceneId: 'scene-page-1',
                  nodeId: 'node-card-bg',
                  newName: 'Persisted Card Name',
                  oldName: 'Background Card',
                ),
              );
              await doc1.applyDocumentOp(
                DocumentOp.updateVisibility(
                  sceneId: 'scene-page-1',
                  nodeId: 'node-card-bg',
                  isVisible: false,
                  oldIsVisible: true,
                ),
              );

              final String modifiedJson = await doc1.getJson();
              final StoredProjectMeta saved = await gateway1.saveProjectJson(
                modifiedJson,
              );
              expect(saved.snapshotCount, 2);
            } finally {
              await doc1.close();
            }
          } finally {
            await gateway1.dispose();
          }

          // 2. Second app session (fresh gateway on same tempDir): reopen and compare.
          final NativeEngineGateway gateway2 = await NativeEngineGateway.create(
            storageDir: tempDir.path,
          );
          try {
            final List<StoredProjectMeta> projects = await gateway2
                .listStoredProjects();
            expect(projects, hasLength(1));
            expect(projects.first.id, 'proj-restart-1');
            expect(projects.first.title, 'Restart Persistence Test');
            expect(projects.first.width, 1920);
            expect(projects.first.height, 1080);
            expect(projects.first.snapshotCount, 2);

            final String reloadedJson = await gateway2.loadProjectJson(
              'proj-restart-1',
            );
            final Map<String, dynamic> decoded =
                jsonDecode(reloadedJson) as Map<String, dynamic>;
            final List<dynamic> scenes = decoded['scenes'] as List<dynamic>;
            expect(scenes, hasLength(1));
            final List<dynamic> nodes =
                (scenes.first as Map<String, dynamic>)['nodes']
                    as List<dynamic>;
            final Map<String, dynamic> cardNode = nodes.firstWhere(
              (dynamic n) =>
                  (n as Map<String, dynamic>)['id'] == 'node-card-bg',
            ) as Map<String, dynamic>;

            expect(cardNode['name'], 'Persisted Card Name');
            expect(cardNode['is_visible'], isFalse);

            // Reopen in a fresh DocumentSession to verify schema validity.
            final EngineDocumentSession doc2 = await gateway2.openDocument(
              json: reloadedJson,
            );
            expect(await doc2.getJson(), isNotEmpty);
            await doc2.close();
          } finally {
            await gateway2.dispose();
          }
        },
      );

      test(
        'failed save returns error and does not corrupt prior saved snapshot',
        () async {
          final NativeEngineGateway gateway = await NativeEngineGateway.create(
            storageDir: tempDir.path,
          );
          try {
            await gateway.createStoredProject(
              id: 'proj-safe-1',
              title: 'Safe Project',
              width: 1080,
              height: 1080,
              mode: 'design',
            );
            final String validBefore = await gateway.loadProjectJson(
              'proj-safe-1',
            );

            await expectLater(
              gateway.saveProjectJson('{not valid json'),
              throwsA(anything),
            );

            final String stillValid = await gateway.loadProjectJson(
              'proj-safe-1',
            );
            expect(stillValid, equals(validBefore));
          } finally {
            await gateway.dispose();
          }
        },
      );

      test('delete project persists across reopened gateway', () async {
        final NativeEngineGateway gateway1 = await NativeEngineGateway.create(
          storageDir: tempDir.path,
        );
        try {
          await gateway1.createStoredProject(
            id: 'proj-del-1',
            title: 'To Delete',
            width: 800,
            height: 600,
            mode: 'video',
          );
          expect(await gateway1.deleteStoredProject('proj-del-1'), isTrue);
        } finally {
          await gateway1.dispose();
        }

        final NativeEngineGateway gateway2 = await NativeEngineGateway.create(
          storageDir: tempDir.path,
        );
        try {
          expect(await gateway2.listStoredProjects(), isEmpty);
          expect(await gateway2.getStoredProjectMeta('proj-del-1'), isNull);
        } finally {
          await gateway2.dispose();
        }
      });
    },
    skip: !Platform.isLinux
        ? 'Native Linux FFI persistence test runs on Linux only'
        : null,
  );
}
