import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/canvas/controller/canvas_editor_controller.dart';
import 'package:kadra_app/src/canvas/inspector/alignment_section.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

String _sampleProjectJson() => jsonEncode(<String, dynamic>{
  'id': 'proj-align-layout',
  'schema_version': 1,
  'title': 'Align Layout',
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
      'nodes': <dynamic>[
        <String, dynamic>{
          'id': 'n1',
          'name': 'Box',
          'time_range': <String, dynamic>{'start': 0, 'duration': 5000000},
          'track_id': null,
          'parent_id': null,
          'transform': <String, dynamic>{
            'position': <String, dynamic>{
              'type': 'static',
              'value': <String, dynamic>{'x': 200.0, 'y': 200.0},
            },
            'size': <String, dynamic>{'width': 100.0, 'height': 100.0},
            'scale': <String, dynamic>{
              'type': 'static',
              'value': <String, dynamic>{'x': 1.0, 'y': 1.0},
            },
            'rotation_deg': <String, dynamic>{'type': 'static', 'value': 0.0},
            'anchor': <String, dynamic>{'x': 0.5, 'y': 0.5},
          },
          'opacity': <String, dynamic>{'type': 'static', 'value': 1.0},
          'blend_mode': 'normal',
          'is_visible': true,
          'is_locked': false,
          'z_index': 0,
          'kind': <String, dynamic>{
            'kind': 'shape',
            'data': <String, dynamic>{
              'shape_type': <String, dynamic>{'kind': 'rectangle'},
              'fill': <String, dynamic>{
                'type': 'solid',
                'color': <String, dynamic>{
                  'r': 79,
                  'g': 70,
                  'b': 229,
                  'a': 255,
                },
              },
              'stroke': null,
            },
          },
        },
      ],
    },
  ],
});

void main() {
  for (final AppDensity density in <AppDensity>[
    AppDensity.comfortable,
    AppDensity.compact,
  ]) {
    testWidgets(
      'AlignmentSection fits without overflow at <= 260px in ${density.name} density and buttons work',
      (WidgetTester tester) async {
        final FakeEngineGateway engine = FakeEngineGateway();
        final String json = _sampleProjectJson();
        final EngineDocumentSession docSession = await engine.openDocument(
          json: json,
        );
        final EngineRenderSession renderSession = await engine
            .openSessionFromJson(projectJson: json, width: 1080, height: 1080);

        final CanvasEditorController ctrl = CanvasEditorController(
          documentSession: docSession,
          renderSession: renderSession,
        );
        await ctrl.initialize();
        ctrl.selectionModel.selectSingle('n1');

        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xFF7A5CFA),
            home: AppThemeScope(
              data: AppThemeData.dark(density: density),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 260,
                    child: AlignmentSection(controller: ctrl),
                  ),
                ),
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
        );
        await tester.pumpAndSettle();

        // Tap first and last alignment buttons to confirm all remain clickable
        await tester.tap(find.bySemanticsLabel('Align Left'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Align Bottom'));
        await tester.pumpAndSettle();
        expect(ctrl.undoCount, 2);

        ctrl.dispose();
        await docSession.close();
        await renderSession.close();
        await engine.dispose();
      },
    );
  }
}
