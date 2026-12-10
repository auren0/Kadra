import 'dart:convert';
import 'dart:typed_data';

import 'package:kadra_engine/kadra_engine.dart';
import 'package:test/test.dart';

void main() {
  group('FakeRenderGateway & FakeRenderSession', () {
    late FakeRenderGateway gateway;

    setUp(() {
      gateway = FakeRenderGateway();
    });

    tearDown(() async {
      await gateway.dispose();
    });

    test('1. openEmptySession creates session with given dimensions', () async {
      final EngineRenderSession session = await gateway.openEmptySession(
        title: 'Empty Canvas',
        width: 800,
        height: 600,
      );

      expect(session.sessionId, isNotEmpty);
      expect(session.isClosed, isFalse);
      expect(session.width, equals(800));
      expect(session.height, equals(600));

      await session.close();
      expect(session.isClosed, isTrue);
    });

    test('2. renderFrame returns valid RGBA buffer', () async {
      final EngineRenderSession session = await gateway.openEmptySession(
        title: 'Render Test',
        width: 100,
        height: 100,
      );

      final RenderFrame frame = await session.renderFrame(timestampUs: 5000);
      expect(frame.width, equals(100));
      expect(frame.height, equals(100));
      expect(frame.rgbaBytes.length, equals(100 * 100 * 4));
      expect(frame.byteLength, equals(100 * 100 * 4));
      expect(frame.timestampUs, equals(5000));
      expect(frame.renderedNodesCount, equals(0));

      await session.close();
    });

    test('3. resize updates canvas dimensions and future frames', () async {
      final EngineRenderSession session = await gateway.openEmptySession(
        title: 'Resize Test',
        width: 200,
        height: 150,
      );

      await session.resize(width: 400, height: 300);
      expect(session.width, equals(400));
      expect(session.height, equals(300));

      final RenderFrame frame = await session.renderFrame();
      expect(frame.width, equals(400));
      expect(frame.height, equals(300));
      expect(frame.rgbaBytes.length, equals(400 * 300 * 4));

      await session.close();
    });

    test(
      '4. updateDocument updates node count and respects document JSON',
      () async {
        final EngineRenderSession session = await gateway.openEmptySession(
          title: 'Doc Test',
          width: 200,
          height: 200,
        );

        final Map<String, dynamic> doc = <String, dynamic>{
          'id': 'doc_1',
          'title': 'Updated Doc',
          'scenes': <dynamic>[
            <String, dynamic>{
              'id': 's1',
              'nodes': <dynamic>[
                <String, dynamic>{'id': 'n1'},
                <String, dynamic>{'id': 'n2'},
              ],
            },
          ],
        };

        await session.updateDocument(jsonEncode(doc));
        final RenderFrame frame = await session.renderFrame();
        expect(frame.renderedNodesCount, equals(2));

        await session.close();
      },
    );

    test(
      '5. Operations after close throw RenderSessionClosedException',
      () async {
        final EngineRenderSession session = await gateway.openEmptySession(
          title: 'Close Test',
          width: 100,
          height: 100,
        );

        await session.close();
        expect(session.isClosed, isTrue);

        expect(
          () => session.renderFrame(),
          throwsA(isA<RenderSessionClosedException>()),
        );
        expect(
          () => session.resize(width: 200, height: 200),
          throwsA(isA<RenderSessionClosedException>()),
        );
        expect(
          () => session.updateDocument('{}'),
          throwsA(isA<RenderSessionClosedException>()),
        );
      },
    );

    test('6. Invalid dimensions throw RenderException', () async {
      expect(
        () => gateway.openEmptySession(title: 'Bad', width: 0, height: 100),
        throwsA(isA<RenderException>()),
      );
      expect(
        () => gateway.openEmptySession(title: 'Bad', width: 100, height: -1),
        throwsA(isA<RenderException>()),
      );
      expect(
        () => gateway.openEmptySession(title: 'Bad', width: 20000, height: 100),
        throwsA(isA<RenderException>()),
      );

      final EngineRenderSession session = await gateway.openEmptySession(
        title: 'Resize Bad',
        width: 100,
        height: 100,
      );
      expect(
        () => session.resize(width: -10, height: 100),
        throwsA(isA<RenderException>()),
      );
      await session.close();
    });

    test('7. openSessionFromJson parses canvas settings and scenes', () async {
      final Map<String, dynamic> doc = <String, dynamic>{
        'id': 'proj_json',
        'title': 'From JSON',
        'settings': <String, dynamic>{'width': 1920, 'height': 1080},
        'scenes': <dynamic>[
          <String, dynamic>{
            'id': 'scene_1',
            'nodes': <dynamic>[
              <String, dynamic>{'id': 'node_1'},
            ],
          },
        ],
      };

      final EngineRenderSession session = await gateway.openSessionFromJson(
        projectJson: jsonEncode(doc),
      );

      expect(session.width, equals(1920));
      expect(session.height, equals(1080));

      final RenderFrame frame = await session.renderFrame();
      expect(frame.width, equals(1920));
      expect(frame.height, equals(1080));
      expect(frame.renderedNodesCount, equals(1));

      await session.close();
    });

    test('8. listFonts returns loaded fallback font', () async {
      final EngineRenderSession session = await gateway.openEmptySession(
        title: 'Font Test',
      );

      final List<EngineLoadedFont> fonts = await session.listFonts();
      expect(fonts, isNotEmpty);
      expect(fonts.first.family, equals('Noto Sans'));
      expect(fonts.first.isFallback, isTrue);

      await session.close();
    });

    test('9. loadFont registers custom font in session', () async {
      final EngineRenderSession session = await gateway.openEmptySession(
        title: 'Font Test',
      );

      final List<EngineLoadedFont> loaded = await session.loadFont(
        bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
        preferredId: 'custom-heading-font',
      );

      expect(loaded, isNotEmpty);
      expect(loaded.first.id, equals('custom-heading-font'));

      final List<EngineLoadedFont> allFonts = await session.listFonts();
      expect(allFonts.any((f) => f.id == 'custom-heading-font'), isTrue);

      await session.close();
    });

    test('10. syncProjectFonts syncs fonts from asset store', () async {
      final EngineRenderSession session = await gateway.openEmptySession(
        title: 'Font Sync Test',
      );

      final int synced = await session.syncProjectFonts(
        assetStoreRoot: '/tmp/assets',
      );
      expect(synced, greaterThanOrEqualTo(0));

      await session.close();
    });
  });

  group('Engine Gateway Integration', () {
    test('11. FakeEngineGateway implements RenderGateway', () async {
      final FakeEngineGateway engine = FakeEngineGateway();
      expect(engine.renderGateway, isNotNull);

      final EngineRenderSession session = await engine.openEmptySession(
        title: 'Integrated Session',
        width: 500,
        height: 500,
      );
      expect(session.width, equals(500));
      expect(session.height, equals(500));

      final RenderFrame frame = await session.renderFrame();
      expect(frame.rgbaBytes.length, equals(500 * 500 * 4));

      await session.close();
      await engine.dispose();
    });

    test('12. WebEngineGateway throws RenderUnsupportedException', () async {
      final WebEngineGateway webEngine = WebEngineGateway();
      expect(webEngine.renderGateway, isNotNull);

      expect(
        () => webEngine.openEmptySession(title: 'Web', width: 100, height: 100),
        throwsA(isA<RenderUnsupportedException>()),
      );
      expect(
        () => webEngine.openSessionFromJson(projectJson: '{}'),
        throwsA(isA<RenderUnsupportedException>()),
      );

      await webEngine.dispose();
    });

    test('13. DegradedEngineGateway throws StateError', () async {
      final DegradedEngineGateway degraded = DegradedEngineGateway(
        reason: 'Test degraded',
      );
      expect(degraded.renderGateway, isNotNull);

      expect(
        () => degraded.openEmptySession(
          title: 'Degraded',
          width: 100,
          height: 100,
        ),
        throwsA(isA<StateError>()),
      );

      await degraded.dispose();
    });
  });
}
