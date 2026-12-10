import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/assets/asset_library_view.dart';
import 'package:kadra_app/src/assets/assets_provider.dart';
import 'package:kadra_app/src/assets/widgets/asset_batch_banner.dart';
import 'package:kadra_app/src/assets/widgets/asset_card.dart';
import 'package:kadra_app/src/assets/widgets/asset_drop_zone.dart';
import 'package:kadra_app/src/assets/widgets/asset_empty_view.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

Widget _buildAssetLibrary({
  AssetGateway? gateway,
  FilePickerCallback? pickerCallback,
  Size size = const Size(1200, 800),
  AppThemeData? theme,
}) {
  final AssetGateway effectiveGateway = gateway ?? FakeAssetGateway();
  return ProviderScope(
    overrides: [
      assetGatewayProvider.overrideWithValue(effectiveGateway),
      if (pickerCallback != null)
        filePickerCallbackProvider.overrideWithValue(pickerCallback),
    ],
    child: WidgetsApp(
      color: const Color(0xFF7A5CFA),
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: AppThemeScope(
          data: theme ?? AppThemeData.dark(),
          child: const Directionality(
            textDirection: TextDirection.ltr,
            child: AssetLibraryView(),
          ),
        ),
      ),
      pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
          PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
    ),
  );
}

void main() {
  group('AssetLibraryView — Comprehensive Test Suite (P3-03)', () {
    // 1. Import image file
    testWidgets('1. Import image file classifies as AssetKind.image', (
      WidgetTester tester,
    ) async {
      final FakeAssetGateway gateway = FakeAssetGateway();
      await tester.pumpWidget(
        _buildAssetLibrary(
          gateway: gateway,
          pickerCallback: () async => <String>['/media/photos/landscape.png'],
        ),
      );
      await tester.pumpAndSettle();

      // Tap import button
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();

      expect(find.byType(AssetCard), findsOneWidget);
      expect(find.text('landscape.png'), findsOneWidget);
      expect(find.text('IMAGE'), findsOneWidget);
    });

    // 2. Import audio file
    testWidgets('2. Import audio file classifies as AssetKind.audio', (
      WidgetTester tester,
    ) async {
      final FakeAssetGateway gateway = FakeAssetGateway();
      await tester.pumpWidget(
        _buildAssetLibrary(
          gateway: gateway,
          pickerCallback: () async => <String>['/media/audio/voiceover.mp3'],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();

      expect(find.byType(AssetCard), findsOneWidget);
      expect(find.text('voiceover.mp3'), findsOneWidget);
      expect(find.text('AUDIO'), findsOneWidget);
    });

    // 3. Import video file
    testWidgets('3. Import video file classifies as AssetKind.video', (
      WidgetTester tester,
    ) async {
      final FakeAssetGateway gateway = FakeAssetGateway();
      await tester.pumpWidget(
        _buildAssetLibrary(
          gateway: gateway,
          pickerCallback: () async => <String>['/media/video/cinematic.mp4'],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();

      expect(find.byType(AssetCard), findsOneWidget);
      expect(find.text('cinematic.mp4'), findsOneWidget);
      expect(find.text('VIDEO'), findsOneWidget);
    });

    // 4. Deduplication of identical files
    testWidgets(
      '4. Deduplication of identical files returns existing record without duplication',
      (WidgetTester tester) async {
        final FakeAssetGateway gateway = FakeAssetGateway();
        int callCount = 0;
        await tester.pumpWidget(
          _buildAssetLibrary(
            gateway: gateway,
            pickerCallback: () async {
              callCount++;
              return <String>['/media/video/intro.mp4'];
            },
          ),
        );
        await tester.pumpAndSettle();

        // First import
        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();
        expect(find.byType(AssetCard), findsOneWidget);

        // Second import of the identical file
        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();

        // Still only one asset card
        expect(find.byType(AssetCard), findsOneWidget);
        expect(callCount, equals(2));
        // Check banner indicates deduplication
        expect(find.byType(AssetBatchBanner), findsOneWidget);
        expect(find.textContaining('duplicate'), findsOneWidget);
      },
    );

    // 5. Handling of missing file
    testWidgets('5. Handling of missing file reports clear error in banner', (
      WidgetTester tester,
    ) async {
      final FakeAssetGateway gateway = FakeAssetGateway();
      await tester.pumpWidget(
        _buildAssetLibrary(
          gateway: gateway,
          pickerCallback: () async => <String>[
            '/media/ghost_files/missing_picture.png',
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();

      // No card should be created
      expect(find.byType(AssetCard), findsNothing);
      // Batch banner reports failure
      expect(find.byType(AssetBatchBanner), findsOneWidget);
      expect(find.textContaining('1 file failed'), findsOneWidget);
      expect(find.textContaining('File not found'), findsOneWidget);
    });

    // 6. Error on unsupported format
    testWidgets(
      '6. Error on unsupported format rejects invalid file and reports error',
      (WidgetTester tester) async {
        final FakeAssetGateway gateway = FakeAssetGateway();
        await tester.pumpWidget(
          _buildAssetLibrary(
            gateway: gateway,
            pickerCallback: () async => <String>['/media/docs/readme.txt'],
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();

        expect(find.byType(AssetCard), findsNothing);
        expect(find.byType(AssetBatchBanner), findsOneWidget);
        expect(
          find.textContaining('Unsupported media format or invalid signature'),
          findsOneWidget,
        );
      },
    );

    // 7. SHA-256 verification check
    testWidgets(
      '7. SHA-256 verification check verifies content integrity status',
      (WidgetTester tester) async {
        final FakeAssetGateway gateway = FakeAssetGateway();
        final AssetImportResult res = await gateway.importAsset(
          filePath: '/media/video/clean.mp4',
        );
        expect(res.isDeduplicated, isFalse);

        final AssetIntegrityStatus status = await gateway.verifyAssetIntegrity(
          res.record.id,
        );
        expect(status, equals(AssetIntegrityStatus.valid));
      },
    );

    // 8. Corrupt asset detection
    testWidgets('8. Corrupt asset detection flags corrupted integrity status', (
      WidgetTester tester,
    ) async {
      final FakeAssetGateway gateway = FakeAssetGateway();
      final AssetImportResult res = await gateway.importAsset(
        filePath: '/media/video/corrupt_file.mp4',
      );

      final AssetIntegrityStatus status = await gateway.verifyAssetIntegrity(
        res.record.id,
      );
      expect(status, equals(AssetIntegrityStatus.corrupted));
    });

    // 9. Import multiple files (batch)
    testWidgets(
      '9. Import multiple files simultaneously displays all imported assets',
      (WidgetTester tester) async {
        final FakeAssetGateway gateway = FakeAssetGateway();
        await tester.pumpWidget(
          _buildAssetLibrary(
            gateway: gateway,
            pickerCallback: () async => <String>[
              '/media/img1.png',
              '/media/img2.jpg',
              '/media/audio.wav',
              '/media/clip.mov',
            ],
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();

        expect(find.byType(AssetCard), findsNWidgets(4));
        expect(find.text('img1.png'), findsOneWidget);
        expect(find.text('img2.jpg'), findsOneWidget);
        expect(find.text('audio.wav'), findsOneWidget);
        expect(find.text('clip.mov'), findsOneWidget);
        expect(find.textContaining('Imported 4 files'), findsOneWidget);
      },
    );

    // 10. Error on one file does not break the rest of the batch
    testWidgets(
      '10. Partial batch error imports valid files and reports error',
      (WidgetTester tester) async {
        final FakeAssetGateway gateway = FakeAssetGateway();
        await tester.pumpWidget(
          _buildAssetLibrary(
            gateway: gateway,
            pickerCallback: () async => <String>[
              '/media/valid1.png',
              '/media/broken_unsupported.txt',
              '/media/valid2.mp4',
            ],
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();

        // 2 valid files are imported
        expect(find.byType(AssetCard), findsNWidgets(2));
        expect(find.text('valid1.png'), findsOneWidget);
        expect(find.text('valid2.mp4'), findsOneWidget);

        // Banner shows partial success and details about failed file
        expect(find.byType(AssetBatchBanner), findsOneWidget);
        expect(find.textContaining('Imported 2 files'), findsOneWidget);
        expect(find.textContaining('1 file failed'), findsOneWidget);
        expect(find.textContaining('broken_unsupported.txt'), findsOneWidget);
      },
    );

    // 11. Opening system file picker via button
    testWidgets(
      '11. Opening system file picker via Import button invokes callback',
      (WidgetTester tester) async {
        bool pickerInvoked = false;
        await tester.pumpWidget(
          _buildAssetLibrary(
            pickerCallback: () async {
              pickerInvoked = true;
              return <String>[];
            },
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();

        expect(pickerInvoked, isTrue);
      },
    );

    // 12. Drag-and-drop events (hover highlight & perform drop)
    testWidgets(
      '12. Drag-and-drop events show hover feedback and drop imports file',
      (WidgetTester tester) async {
        final FakeAssetGateway gateway = FakeAssetGateway();
        await tester.pumpWidget(_buildAssetLibrary(gateway: gateway));
        await tester.pumpAndSettle();

        final AssetDropZoneState dropState = tester.state(
          find.byType(AssetDropZone),
        );

        // Simulate hover
        dropState.simulateHover(true);
        await tester.pump();

        expect(find.text('Drop media files to import'), findsOneWidget);

        // Simulate drop
        dropState.simulateDrop(<String>['/dragged/broll.mp4']);
        await tester.pumpAndSettle();

        expect(find.text('broll.mp4'), findsOneWidget);
        expect(find.byType(AssetCard), findsOneWidget);
      },
    );

    // 13. Empty library state
    testWidgets('13. Empty library renders empty view with import prompt', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildAssetLibrary());
      await tester.pumpAndSettle();

      expect(find.byType(AssetEmptyView), findsOneWidget);
      expect(find.text('No media assets yet'), findsOneWidget);
      expect(find.text('Import Media'), findsOneWidget);
      expect(find.byType(AssetCard), findsNothing);
    });

    // 14. Display of imported file cards (name, type, size, formatted date, delete button)
    testWidgets(
      '14. AssetCard displays metadata and delete button removes asset',
      (WidgetTester tester) async {
        final FakeAssetGateway gateway = FakeAssetGateway();
        await tester.pumpWidget(
          _buildAssetLibrary(
            gateway: gateway,
            pickerCallback: () async => <String>['/media/photo.jpg'],
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();

        expect(find.text('photo.jpg'), findsOneWidget);
        expect(find.text('IMAGE'), findsOneWidget);
        expect(find.textContaining('KB'), findsOneWidget);

        // Tap delete button on the card
        final Finder deleteBtn = find.bySemanticsLabel('Delete photo.jpg');
        expect(deleteBtn, findsOneWidget);
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();

        // Card should be gone and empty view restored
        expect(find.byType(AssetCard), findsNothing);
        expect(find.byType(AssetEmptyView), findsOneWidget);
      },
    );

    // 15. Loading and error states
    testWidgets('15. Error state shows failure view and retry button', (
      WidgetTester tester,
    ) async {
      final _ThrowingAssetGateway throwingGateway = _ThrowingAssetGateway();
      await tester.pumpWidget(_buildAssetLibrary(gateway: throwingGateway));
      await tester.pumpAndSettle();

      expect(find.text('Failed to load media assets'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    // 16. Narrow screen layout without overflow
    testWidgets('16. Narrow screen layout renders cleanly without overflow', (
      WidgetTester tester,
    ) async {
      final FakeAssetGateway gateway = FakeAssetGateway();
      await tester.pumpWidget(
        _buildAssetLibrary(
          gateway: gateway,
          size: const Size(360, 640),
          pickerCallback: () async => <String>[
            '/media/mobile_asset_1.png',
            '/media/mobile_asset_2.mp4',
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Asset Library'), findsOneWidget);

      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(AssetCard), findsNWidgets(2));
    });

    // 17. Web build compatibility without direct dart:ffi
    testWidgets(
      '17. WebEngineGateway and FakeAssetGateway work across Web boundaries',
      (WidgetTester tester) async {
        final WebEngineGateway webGateway = WebEngineGateway();
        final EngineInfo info = await webGateway.info();
        expect(info.backend, equals('web-adapter'));

        final FakeAssetGateway fakeGateway = FakeAssetGateway();
        final AssetImportResult res = await fakeGateway.importAsset(
          filePath: '/web/virtual/icon.svg',
        );
        expect(res.record.kind, equals(AssetKind.svg));
        expect(res.record.fileExtension, equals('svg'));
      },
    );

    // 18. Proper resource disposal
    testWidgets('18. Proper resource disposal cleans up without leaks', (
      WidgetTester tester,
    ) async {
      final FakeAssetGateway gateway = FakeAssetGateway();
      await tester.pumpWidget(_buildAssetLibrary(gateway: gateway));
      await tester.pumpAndSettle();

      // Dispose the widget tree
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // Clean up gateway
      await gateway.dispose();
      expect(() => gateway.listAssets(), throwsStateError);
    });

    // Extra: Search filtering and kind pill filtering
    testWidgets(
      '19. Search query and kind filters filter cards interactively',
      (WidgetTester tester) async {
        final FakeAssetGateway gateway = FakeAssetGateway();
        await tester.pumpWidget(
          _buildAssetLibrary(
            gateway: gateway,
            pickerCallback: () async => <String>[
              '/media/beach.png',
              '/media/mountain.jpg',
              '/media/theme.mp3',
              '/media/clip.mp4',
            ],
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Import'));
        await tester.pumpAndSettle();
        expect(find.byType(AssetCard), findsNWidgets(4));

        // Filter by "Images"
        await tester.tap(find.text('Images'));
        await tester.pumpAndSettle();
        expect(find.byType(AssetCard), findsNWidgets(2));
        expect(find.text('beach.png'), findsOneWidget);
        expect(find.text('mountain.jpg'), findsOneWidget);
        expect(find.text('theme.mp3'), findsNothing);

        // Filter by "Videos"
        await tester.tap(find.text('Videos'));
        await tester.pumpAndSettle();
        expect(find.byType(AssetCard), findsNWidgets(1));
        expect(find.text('clip.mp4'), findsOneWidget);

        // Reset to "All"
        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        expect(find.byType(AssetCard), findsNWidgets(4));

        // Enter search query
        await tester.enterText(find.byType(AppTextField), 'mountain');
        await tester.pumpAndSettle();
        expect(find.byType(AssetCard), findsOneWidget);
        expect(find.text('mountain.jpg'), findsOneWidget);
      },
    );
  });
}

class _ThrowingAssetGateway implements AssetGateway {
  @override
  Future<AssetImportResult> importAsset({
    required String filePath,
    String? preferredName,
  }) async {
    throw Exception('Simulated gateway fault');
  }

  @override
  Future<List<AssetRecord>> listAssets() async {
    throw Exception('Simulated gateway load fault');
  }

  @override
  Future<AssetRecord?> getAsset(String assetId) async {
    throw Exception('Simulated gateway fault');
  }

  @override
  Future<AssetIntegrityStatus> verifyAssetIntegrity(String assetId) async {
    throw Exception('Simulated gateway fault');
  }

  @override
  Future<void> removeAsset(String assetId) async {
    throw Exception('Simulated gateway fault');
  }

  @override
  Future<void> dispose() async {}
}
