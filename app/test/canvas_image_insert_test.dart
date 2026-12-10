import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/canvas/canvas_viewport_screen.dart';
import 'package:kadra_app/src/canvas/models/canvas_document_models.dart';
import 'package:kadra_app/src/canvas/widgets/insert_image_dialog.dart';
import 'package:kadra_app/src/projects/in_memory_project_repository.dart';
import 'package:kadra_app/src/projects/models/project_summary.dart';
import 'package:kadra_app/src/projects/projects_provider.dart';
import 'package:kadra_app/src/providers.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

final class _TrackingSaveRepo extends InMemoryProjectRepository {
  _TrackingSaveRepo({super.initialProjects, required this.initialJson});

  final String initialJson;
  final List<String> savedJsons = <String>[];

  @override
  bool get isPersistent => true;

  @override
  Future<String?> loadProjectJson(String id) async {
    return (await super.loadProjectJson(id)) ?? initialJson;
  }

  @override
  Future<ProjectSummary> saveProjectJson(String id, String projectJson) async {
    savedJsons.add(projectJson);
    return super.saveProjectJson(id, projectJson);
  }
}

void main() {
  group('Canvas Image Insertion & Web Capability Notice', () {
    testWidgets(
      'inserts image from asset library preserving aspect ratio with 1 Undo and autosaves',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeEngineGateway engine = FakeEngineGateway();
        final AssetImportResult imported = await engine.importAsset(
          filePath: '/tmp/photo.png',
          preferredName: 'Hero Photo.png',
        );

        final DateTime now = DateTime.now();
        final String initialJson = jsonEncode(<String, dynamic>{
          'id': 'proj-img-ui',
          'schema_version': 1,
          'title': 'Image UI Test',
          'settings': <String, dynamic>{
            'width': 1080,
            'height': 1080,
            'frame_rate': <String, dynamic>{'numerator': 30, 'denominator': 1},
            'color_space': 'srgb',
            'sample_rate': 48000,
            'mode': 'design',
            'background_color': <String, dynamic>{
              'r': 255,
              'g': 255,
              'b': 255,
              'a': 255,
            },
          },
          'created_at_ms': 1000,
          'updated_at_ms': 1000,
          'assets': <dynamic>[],
          'scenes': <dynamic>[
            <String, dynamic>{
              'id': 'scene-page-1',
              'name': 'Page 1',
              'duration': 5000000,
              'tracks': <dynamic>[],
              'nodes': <dynamic>[],
            },
          ],
        });

        final _TrackingSaveRepo repo = _TrackingSaveRepo(
          initialProjects: <ProjectSummary>[
            ProjectSummary(
              id: 'proj-img-ui',
              title: 'Image UI Test',
              width: 1080,
              height: 1080,
              mode: 'design',
              createdAt: now,
              updatedAt: now,
            ),
          ],
          initialJson: initialJson,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              engineGatewayProvider.overrideWithValue(engine),
              projectRepositoryProvider.overrideWithValue(repo),
            ],
            child: WidgetsApp(
              color: const Color(0xFF7A5CFA),
              home: AppThemeScope(
                data: AppThemeData.dark(density: AppDensity.compact),
                child: const Directionality(
                  textDirection: TextDirection.ltr,
                  child: CanvasViewportScreen(projectId: 'proj-img-ui'),
                ),
              ),
              pageRouteBuilder:
                  <T>(RouteSettings settings, WidgetBuilder builder) =>
                      PageRouteBuilder<T>(
                        settings: settings,
                        pageBuilder: (BuildContext context, _, _) =>
                            builder(context),
                      ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap Image button in toolbar -> opens Insert Image dialog
        await tester.tap(
          find.byKey(const ValueKey<String>('toolbar-add-image')),
        );
        await tester.pumpAndSettle();

        // Tap the imported asset in the dialog
        await tester.tap(
          find.byKey(
            ValueKey<String>('insert-image-item-${imported.record.id}'),
          ),
        );
        await tester.pumpAndSettle();

        // Image layer appears in LayerTreePanel and is selected
        expect(find.text('Hero Photo.png'), findsWidgets);

        // Wait for debounced autosave and verify aspect ratio (FakeRenderSession returns 800x600 => 4:3)
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle();

        expect(repo.savedJsons, isNotEmpty);
        final Map<String, dynamic> savedMap =
            jsonDecode(repo.savedJsons.last) as Map<String, dynamic>;
        final DocumentSnapshot savedDoc = DocumentSnapshot.fromJson(savedMap);
        expect(savedDoc.primarySceneNodes, hasLength(1));
        final NodeSnapshot imgNode = savedDoc.primarySceneNodes.first;
        expect(imgNode.kind, isA<ImageNodeSnapshot>());
        expect(
          imgNode.transform.width / imgNode.transform.height,
          closeTo(4.0 / 3.0, 0.01),
        );
        expect((savedMap['assets'] as List<dynamic>), hasLength(1));

        // 1 Undo removes the inserted image node cleanly
        await tester.tap(find.bySemanticsLabel('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('Hero Photo.png'), findsNothing);

        await engine.dispose();
      },
    );

    testWidgets('Web insert image dialog shows honest capability notice', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: WidgetsApp(
            color: const Color(0xFF7A5CFA),
            home: AppThemeScope(
              data: AppThemeData.dark(density: AppDensity.compact),
              child: Builder(
                builder: (BuildContext context) {
                  return Center(
                    child: AppButton(
                      label: 'Open Web Image Dialog',
                      onPressed: () {
                        showInsertImageDialog(
                          context,
                          isWebOverride: true,
                          onSelectAsset: (_) async {},
                        );
                      },
                    ),
                  );
                },
              ),
            ),
            pageRouteBuilder:
                <T>(RouteSettings settings, WidgetBuilder builder) =>
                    PageRouteBuilder<T>(
                      settings: settings,
                      pageBuilder: (BuildContext context, _, _) =>
                          builder(context),
                    ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Web Image Dialog'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('web-image-limitation-notice')),
        findsOneWidget,
      );
    });
  });
}
