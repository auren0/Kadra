import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/canvas/canvas_viewport_screen.dart';
import 'package:kadra_app/src/canvas/models/canvas_document_models.dart';
import 'package:kadra_app/src/projects/in_memory_project_repository.dart';
import 'package:kadra_app/src/projects/models/project_summary.dart';
import 'package:kadra_app/src/projects/projects_provider.dart';
import 'package:kadra_app/src/providers.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

final class _TrackingSaveRepository extends InMemoryProjectRepository {
  _TrackingSaveRepository({
    super.initialProjects,
    Map<String, String>? initialJsons,
  }) {
    if (initialJsons != null) {
      _initialJsons.addAll(initialJsons);
    }
  }

  final Map<String, String> _initialJsons = <String, String>{};
  final List<String> savedJsons = <String>[];

  @override
  bool get isPersistent => true;

  @override
  Future<String?> loadProjectJson(String id) async {
    return (await super.loadProjectJson(id)) ?? _initialJsons[id];
  }

  @override
  Future<ProjectSummary> saveProjectJson(String id, String projectJson) async {
    savedJsons.add(projectJson);
    return super.saveProjectJson(id, projectJson);
  }
}

Map<String, dynamic> _transform(
  double x,
  double y,
  double width,
  double height,
) => <String, dynamic>{
  'position': <String, dynamic>{
    'type': 'static',
    'value': <String, dynamic>{'x': x, 'y': y},
  },
  'size': <String, dynamic>{'width': width, 'height': height},
  'scale': <String, dynamic>{
    'type': 'static',
    'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
  },
  'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
  'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
};

String _buildTestProjectJson({
  required String id,
  required List<Map<String, dynamic>> nodes,
}) {
  return jsonEncode(<String, dynamic>{
    'id': id,
    'schema_version': 1,
    'title': 'Add Delete Test',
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
        'nodes': nodes,
      },
    ],
  });
}

Map<String, dynamic> _shapeNode({
  required String id,
  required String name,
  String? parentId,
  bool isLocked = false,
  int zIndex = 0,
}) => <String, dynamic>{
  'id': id,
  'name': name,
  'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
  'track_id': null,
  'parent_id': parentId,
  'transform': _transform(300, 300, 120, 120),
  'opacity': <String, dynamic>{'type': 'static', 'value': 1.0},
  'blend_mode': 'normal',
  'is_visible': true,
  'is_locked': isLocked,
  'z_index': zIndex,
  'kind': <String, dynamic>{
    'kind': 'shape',
    'data': <String, dynamic>{
      'shape_type': <String, dynamic>{'kind': 'rectangle'},
      'fill': <String, dynamic>{
        'type': 'solid',
        'color': <String, dynamic>{'r': 79, 'g': 70, 'b': 229, 'a': 255},
      },
      'stroke': null,
    },
  },
};

Map<String, dynamic> _groupNode({
  required String id,
  required String name,
  required List<String> childrenIds,
  bool isLocked = false,
  int zIndex = 0,
}) => <String, dynamic>{
  'id': id,
  'name': name,
  'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
  'track_id': null,
  'parent_id': null,
  'transform': _transform(300, 300, 200, 200),
  'opacity': <String, dynamic>{'type': 'static', 'value': 1.0},
  'blend_mode': 'normal',
  'is_visible': true,
  'is_locked': isLocked,
  'z_index': zIndex,
  'kind': <String, dynamic>{
    'kind': 'group',
    'data': <String, dynamic>{'children_ids': childrenIds},
  },
};

Widget _buildTestApp({
  required _TrackingSaveRepository repo,
  required FakeEngineGateway engine,
  required String projectId,
}) {
  return ProviderScope(
    overrides: [
      projectRepositoryProvider.overrideWithValue(repo),
      engineGatewayProvider.overrideWithValue(engine),
    ],
    child: WidgetsApp(
      color: const Color(0xFF7A5CFA),
      home: AppThemeScope(
        data: AppThemeData.dark(density: AppDensity.compact),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: CanvasViewportScreen(projectId: projectId),
        ),
      ),
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
          PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (BuildContext context, _, _) => builder(context),
          ),
    ),
  );
}

void main() {
  group('Canvas Add & Delete Objects (WidgetTester)', () {
    testWidgets(
      'toolbar adds rectangle, ellipse, and text at visible center, selects each, and autosaves',
      (WidgetTester tester) async {
        final DateTime now = DateTime.now();
        final String initialJson = _buildTestProjectJson(
          id: 'proj-add',
          nodes: <Map<String, dynamic>>[],
        );
        final _TrackingSaveRepository repo = _TrackingSaveRepository(
          initialProjects: <ProjectSummary>[
            ProjectSummary(
              id: 'proj-add',
              title: 'Add Test',
              width: 1080,
              height: 1080,
              mode: 'design',
              createdAt: now,
              updatedAt: now,
            ),
          ],
          initialJsons: <String, String>{'proj-add': initialJson},
        );
        final FakeEngineGateway engine = FakeEngineGateway();

        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          _buildTestApp(repo: repo, engine: engine, projectId: 'proj-add'),
        );
        await tester.pumpAndSettle();

        // Add Rectangle
        await tester.tap(
          find.byKey(const ValueKey<String>('toolbar-add-rectangle')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Rectangle 1'), findsWidgets);

        // Add Ellipse
        await tester.tap(
          find.byKey(const ValueKey<String>('toolbar-add-ellipse')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Ellipse 1'), findsWidgets);

        // Add Text
        await tester.tap(
          find.byKey(const ValueKey<String>('toolbar-add-text')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Text 1'), findsWidgets);

        // Wait for debounced autosave (600ms)
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle();

        expect(repo.savedJsons, isNotEmpty);
        final DocumentSnapshot savedDoc = DocumentSnapshot.fromJson(
          jsonDecode(repo.savedJsons.last) as Map<String, dynamic>,
        );
        final List<NodeSnapshot> nodes = savedDoc.primarySceneNodes;
        expect(nodes, hasLength(3));
        expect((nodes[0].kind as ShapeNodeSnapshot).shapeType, 'rectangle');
        expect((nodes[1].kind as ShapeNodeSnapshot).shapeType, 'ellipse');
        expect((nodes[2].kind as TextNodeSnapshot).text, 'New Text');

        // Each created node sits at the visible viewport center (near 540, 540 on fitToScreen)
        for (final NodeSnapshot n in nodes) {
          expect(n.transform.posX, closeTo(540.0, 2.0));
          expect(n.transform.posY, closeTo(540.0, 2.0));
        }

        // Last added node ('Text 1') is immediately selected -> Inspector shows Typography section
        expect(find.text('Typography'), findsOneWidget);

        // Undo removes Text 1 (1 action = 1 Undo)
        await tester.tap(find.bySemanticsLabel('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('Text 1'), findsNothing);
        expect(find.text('Ellipse 1'), findsWidgets);

        await engine.dispose();
      },
    );

    testWidgets(
      'Delete button, Delete/Backspace keys, and text input guard work as specified',
      (WidgetTester tester) async {
        final DateTime now = DateTime.now();
        final String initialJson = _buildTestProjectJson(
          id: 'proj-del',
          nodes: <Map<String, dynamic>>[
            _shapeNode(id: 'n1', name: 'Rect One', zIndex: 0),
            _shapeNode(id: 'n2', name: 'Rect Two', zIndex: 1),
            _shapeNode(id: 'n3', name: 'Rect Three', zIndex: 2),
          ],
        );
        final _TrackingSaveRepository repo = _TrackingSaveRepository(
          initialProjects: <ProjectSummary>[
            ProjectSummary(
              id: 'proj-del',
              title: 'Delete Test',
              width: 1080,
              height: 1080,
              mode: 'design',
              createdAt: now,
              updatedAt: now,
            ),
          ],
          initialJsons: <String, String>{'proj-del': initialJson},
        );
        final FakeEngineGateway engine = FakeEngineGateway();

        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          _buildTestApp(repo: repo, engine: engine, projectId: 'proj-del'),
        );
        await tester.pumpAndSettle();

        // Select Rect Two in LayerTreePanel and delete via toolbar Delete button
        await tester.tap(find.text('Rect Two'));
        await tester.pumpAndSettle();

        // Verify typing in an inspector AppTextField + Backspace/Delete does NOT delete node
        final Finder hexField = find.byType(EditableText).first;
        await tester.tap(hexField);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        expect(find.text('Rect Two'), findsWidgets);

        // Now tap Delete button on toolbar -> deletes Rect Two
        await tester.tap(
          find.byKey(const ValueKey<String>('toolbar-delete-selection')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Rect Two'), findsNothing);

        // Undo restores Rect Two at the exact same index in layer order [n1, n2, n3]
        await tester.tap(find.bySemanticsLabel('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('Rect Two'), findsWidgets);

        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle();
        final DocumentSnapshot restoredDoc = DocumentSnapshot.fromJson(
          jsonDecode(repo.savedJsons.last) as Map<String, dynamic>,
        );
        expect(
          restoredDoc.primarySceneNodes.map((NodeSnapshot n) => n.id).toList(),
          equals(<String>['n1', 'n2', 'n3']),
        );

        // Select Rect Three (focus moves to LayerTreePanel row, not EditableText) and press Delete key
        await tester.tap(find.text('Rect Three'));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        expect(find.text('Rect Three'), findsNothing);

        // Select Rect One and press Backspace key
        await tester.tap(find.text('Rect One'));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pumpAndSettle();
        expect(find.text('Rect One'), findsNothing);

        // Wait for autosave debounce and verify deletions persisted
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle();
        expect(repo.savedJsons, isNotEmpty);
        final DocumentSnapshot savedDoc = DocumentSnapshot.fromJson(
          jsonDecode(repo.savedJsons.last) as Map<String, dynamic>,
        );
        expect(savedDoc.primarySceneNodes, hasLength(1));
        expect(savedDoc.primarySceneNodes.first.id, 'n2');

        await engine.dispose();
      },
    );

    testWidgets(
      'effectively locked nodes cannot be deleted, and unlocked group deletion removes children with 1 Undo',
      (WidgetTester tester) async {
        final DateTime now = DateTime.now();
        final String initialJson = _buildTestProjectJson(
          id: 'proj-grp',
          nodes: <Map<String, dynamic>>[
            _groupNode(
              id: 'grp-locked',
              name: 'Locked Group',
              childrenIds: <String>['child-in-locked'],
              isLocked: true,
              zIndex: 0,
            ),
            _shapeNode(
              id: 'child-in-locked',
              name: 'Protected Child',
              parentId: 'grp-locked',
              isLocked: false,
              zIndex: 0,
            ),
            _groupNode(
              id: 'grp-open',
              name: 'Open Group',
              childrenIds: <String>['child-a', 'child-b'],
              isLocked: false,
              zIndex: 1,
            ),
            _shapeNode(
              id: 'child-a',
              name: 'Child A',
              parentId: 'grp-open',
              zIndex: 0,
            ),
            _shapeNode(
              id: 'child-b',
              name: 'Child B',
              parentId: 'grp-open',
              zIndex: 1,
            ),
            _shapeNode(
              id: 'direct-locked',
              name: 'Direct Locked',
              isLocked: true,
              zIndex: 2,
            ),
          ],
        );
        final _TrackingSaveRepository repo = _TrackingSaveRepository(
          initialProjects: <ProjectSummary>[
            ProjectSummary(
              id: 'proj-grp',
              title: 'Group Delete Test',
              width: 1080,
              height: 1080,
              mode: 'design',
              createdAt: now,
              updatedAt: now,
            ),
          ],
          initialJsons: <String, String>{'proj-grp': initialJson},
        );
        final FakeEngineGateway engine = FakeEngineGateway();

        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          _buildTestApp(repo: repo, engine: engine, projectId: 'proj-grp'),
        );
        await tester.pumpAndSettle();

        // 1. Select child inside locked group -> Delete key & Delete button must NOT delete it
        await tester.tap(find.text('Protected Child'));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('toolbar-delete-selection')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Protected Child'), findsWidgets);
        expect(find.text('Locked Group'), findsWidgets);

        // 1b. Select directly locked node -> Delete key & Delete button must NOT delete it
        await tester.tap(find.text('Direct Locked'));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('toolbar-delete-selection')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Direct Locked'), findsWidgets);

        // 2. Select unlocked group -> Delete removes Open Group AND Child A & Child B
        await tester.tap(find.text('Open Group'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('toolbar-delete-selection')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Open Group'), findsNothing);
        expect(find.text('Child A'), findsNothing);
        expect(find.text('Child B'), findsNothing);

        // 3. Single Undo restores Open Group + Child A + Child B
        await tester.tap(find.bySemanticsLabel('Undo'));
        await tester.pumpAndSettle();

        expect(find.text('Open Group'), findsWidgets);
        expect(find.text('Child A'), findsWidgets);
        expect(find.text('Child B'), findsWidgets);

        await engine.dispose();
      },
    );
  });
}
