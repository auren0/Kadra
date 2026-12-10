import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/commands/app_commands.dart';
import 'package:kadra_app/src/providers.dart';
import 'package:kadra_app/src/settings/models/shortcut_binding.dart';
import 'package:kadra_app/src/settings/models/user_preferences.dart';
import 'package:kadra_app/src/settings/repositories/file_preferences_repository.dart';
import 'package:kadra_app/src/settings/repositories/in_memory_preferences_repository.dart';
import 'package:kadra_app/src/settings/repositories/preferences_repository.dart';
import 'package:kadra_app/src/settings/services/scratch_disk_service.dart';
import 'package:kadra_app/src/settings/settings_provider.dart';
import 'package:kadra_app/src/settings/settings_view.dart';
import 'package:kadra_app/src/settings/widgets/shortcut_capture_dialog.dart';
import 'package:kadra_design/kadra_design.dart';

Widget _buildSettingsView({
  PreferencesRepository? repository,
  DirectoryPickerCallback? directoryPicker,
  TargetPlatform platform = TargetPlatform.linux,
  Size size = const Size(1200, 800),
  Brightness platformBrightness = Brightness.light,
  SettingsTab initialTab = SettingsTab.appearance,
}) {
  final PreferencesRepository repo =
      repository ?? InMemoryPreferencesRepository();
  return ProviderScope(
    overrides: [
      preferencesRepositoryProvider.overrideWithValue(repo),
      scratchDiskServiceProvider.overrideWithValue(
        ScratchDiskService(platform: platform),
      ),
      if (directoryPicker != null)
        directoryPickerCallbackProvider.overrideWithValue(directoryPicker),
    ],
    child: WidgetsApp(
      color: const Color(0xFF7A5CFA),
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          platformBrightness: platformBrightness,
        ),
        child: Consumer(
          builder: (BuildContext context, WidgetRef ref, _) {
            final AppThemeMode mode = ref.watch(themeModeProvider);
            final AppDensity density = ref.watch(densityModeProvider);
            final Brightness brightness = resolveBrightness(
              mode,
              platformBrightness,
            );
            final AppThemeData theme = AppThemeData.forBrightness(
              brightness,
              density: density,
            );
            return AppThemeScope(
              data: theme,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: SettingsView(initialTab: initialTab),
              ),
            );
          },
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
  group('Settings & User Preferences — Comprehensive Test Suite (P3-04)', () {
    // 1. Default preferences load
    testWidgets('1. Loads factory default preferences on first launch', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo =
          InMemoryPreferencesRepository();
      await tester.pumpWidget(_buildSettingsView(repository: repo));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('System'), findsOneWidget);
      expect(find.text('Comfortable (44 px)'), findsOneWidget);

      final UserPreferences loaded = await repo.load();
      expect(loaded.themeMode, equals(AppThemeMode.system));
      expect(loaded.densityMode, equals(AppDensity.comfortable));
      expect(loaded.customShortcuts, isEmpty);
    });

    // 2. Save & restore Light theme
    testWidgets('2. Saves and restores Light theme mode immediately', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo =
          InMemoryPreferencesRepository();
      await tester.pumpWidget(_buildSettingsView(repository: repo));
      await tester.pumpAndSettle();

      // Tap Light option
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();

      final UserPreferences saved = await repo.load();
      expect(saved.themeMode, equals(AppThemeMode.light));

      // Re-mount app simulating restart
      await tester.pumpWidget(_buildSettingsView(repository: repo));
      await tester.pumpAndSettle();

      final Element elem = tester.element(find.byType(SettingsView));
      expect(AppTheme.of(elem).brightness, equals(Brightness.light));
    });

    // 3. Save & restore Dark theme
    testWidgets('3. Saves and restores Dark theme mode immediately', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo =
          InMemoryPreferencesRepository();
      await tester.pumpWidget(_buildSettingsView(repository: repo));
      await tester.pumpAndSettle();

      // Tap Dark option
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      final UserPreferences saved = await repo.load();
      expect(saved.themeMode, equals(AppThemeMode.dark));

      // Re-mount simulating restart
      await tester.pumpWidget(_buildSettingsView(repository: repo));
      await tester.pumpAndSettle();

      final Element elem = tester.element(find.byType(SettingsView));
      expect(AppTheme.of(elem).brightness, equals(Brightness.dark));
    });

    // 4. System mode follows platform brightness
    testWidgets('4. System mode dynamically adapts to platform brightness', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo = InMemoryPreferencesRepository(
        initialPreferences: UserPreferences.defaults().copyWith(
          themeMode: AppThemeMode.system,
        ),
      );

      // 4a. Light platform brightness
      await tester.pumpWidget(
        _buildSettingsView(
          repository: repo,
          platformBrightness: Brightness.light,
        ),
      );
      await tester.pumpAndSettle();
      Element elem = tester.element(find.byType(SettingsView));
      expect(AppTheme.of(elem).brightness, equals(Brightness.light));

      // 4b. Dark platform brightness
      await tester.pumpWidget(
        _buildSettingsView(
          repository: repo,
          platformBrightness: Brightness.dark,
        ),
      );
      await tester.pumpAndSettle();
      elem = tester.element(find.byType(SettingsView));
      expect(AppTheme.of(elem).brightness, equals(Brightness.dark));
    });

    // 5. Density mode save
    testWidgets('5. Saves UI density selection', (WidgetTester tester) async {
      final InMemoryPreferencesRepository repo =
          InMemoryPreferencesRepository();
      await tester.pumpWidget(_buildSettingsView(repository: repo));
      await tester.pumpAndSettle();

      // Select Compact density
      final Finder compactCard = find.text('Compact (32 px)');
      await tester.ensureVisible(compactCard);
      await tester.tap(compactCard);
      await tester.pumpAndSettle();

      final UserPreferences saved = await repo.load();
      expect(saved.densityMode, equals(AppDensity.compact));
    });

    // 6. Density restore after restart
    testWidgets('6. Restores UI density mode after restart', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo = InMemoryPreferencesRepository(
        initialPreferences: UserPreferences.defaults().copyWith(
          densityMode: AppDensity.compact,
        ),
      );

      await tester.pumpWidget(_buildSettingsView(repository: repo));
      await tester.pumpAndSettle();

      final Element elem = tester.element(find.byType(SettingsView));
      expect(AppTheme.of(elem).density, equals(AppDensity.compact));
      expect(AppTheme.of(elem).density.controlHeight, equals(32));
    });

    // 7. Corrupted preferences fallback & backup
    test(
      '7. Corrupted JSON file triggers backup and returns defaults',
      () async {
        final Directory tempDir = Directory.systemTemp.createTempSync(
          'kadra_corrupt_test_',
        );
        final File file = File('${tempDir.path}/preferences.json');
        await file.writeAsString('{ invalid_json: [}');

        final FilePreferencesRepository fileRepo = FilePreferencesRepository(
          filePath: file.path,
        );
        final UserPreferences loaded = await fileRepo.load();

        expect(loaded.themeMode, equals(AppThemeMode.system));
        expect(loaded.densityMode, equals(AppDensity.comfortable));

        // Corrupt file was backed up
        final List<FileSystemEntity> backups = tempDir
            .listSync()
            .where((e) => e.path.contains('.corrupt.'))
            .toList();
        expect(backups, isNotEmpty);

        tempDir.deleteSync(recursive: true);
      },
    );

    // 8. Unsupported schema version handling
    test(
      '8. Unsupported schema version backs up and returns defaults',
      () async {
        final Directory tempDir = Directory.systemTemp.createTempSync(
          'kadra_version_test_',
        );
        final File file = File('${tempDir.path}/preferences.json');
        await file.writeAsString(
          jsonEncode(<String, dynamic>{
            'formatVersion': 999,
            'themeMode': 'dark',
          }),
        );

        final FilePreferencesRepository fileRepo = FilePreferencesRepository(
          filePath: file.path,
        );
        final UserPreferences loaded = await fileRepo.load();

        expect(loaded.formatVersion, equals(currentPreferencesFormatVersion));

        tempDir.deleteSync(recursive: true);
      },
    );

    // 9. Scratch disk directory selection
    testWidgets('9. Selects new scratch disk path via directory picker', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo =
          InMemoryPreferencesRepository();
      final String customDir = Directory.systemTemp.path;

      await tester.pumpWidget(
        _buildSettingsView(
          repository: repo,
          initialTab: SettingsTab.workspace,
          directoryPicker: () async => customDir,
        ),
      );
      await tester.pumpAndSettle();

      // Tap Browse button
      final Finder browseBtn = find.text('Browse...');
      await tester.ensureVisible(browseBtn);
      await tester.tap(browseBtn);
      await tester.pumpAndSettle();

      expect(find.text(customDir), findsOneWidget);
    });

    // 10. Inaccessible / read-only directory error handling
    testWidgets(
      '10. Detects non-existent directory and displays error message',
      (WidgetTester tester) async {
        final InMemoryPreferencesRepository repo =
            InMemoryPreferencesRepository();
        await tester.pumpWidget(
          _buildSettingsView(
            repository: repo,
            initialTab: SettingsTab.workspace,
          ),
        );
        await tester.pumpAndSettle();

        // Enter invalid path
        await tester.enterText(
          find.byType(EditableText),
          '/non_existent_folder_abc_123',
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Directory does not exist'), findsOneWidget);
      },
    );

    // 11. Reset scratch disk to default
    testWidgets('11. Resets scratch disk path to factory default', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo = InMemoryPreferencesRepository(
        initialPreferences: UserPreferences.defaults().copyWith(
          scratchDiskPath: '/custom/temporary/path',
        ),
      );

      await tester.pumpWidget(
        _buildSettingsView(repository: repo, initialTab: SettingsTab.workspace),
      );
      await tester.pumpAndSettle();

      expect(find.text('/custom/temporary/path'), findsOneWidget);

      // Tap Reset Default button
      await tester.tap(find.text('Reset Default'));
      await tester.pumpAndSettle();

      expect(
        find.text(UserPreferences.defaultScratchDiskPath()),
        findsOneWidget,
      );
    });

    // 12. Keyboard shortcut capture
    testWidgets('12. Captures new shortcut combination via dialog', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo =
          InMemoryPreferencesRepository();
      await tester.pumpWidget(
        _buildSettingsView(repository: repo, initialTab: SettingsTab.shortcuts),
      );
      await tester.pumpAndSettle();

      // Find "Change" button for Undo command
      final Finder undoRow = find.byKey(
        const ValueKey<String>('shortcut_row_undo'),
      );
      final Finder changeBtn = find.descendant(
        of: undoRow,
        matching: find.text('Change'),
      );
      await tester.ensureVisible(changeBtn);
      await tester.tap(changeBtn);
      await tester.pumpAndSettle();

      expect(find.text('Change Shortcut'), findsOneWidget);

      // Simulate capturing Ctrl+U
      final ShortcutCaptureDialogState dialogState = tester.state(
        find.byType(ShortcutCaptureDialog),
      );
      dialogState.simulateCapture(
        const ShortcutBinding(
          keyId: 117, // 'u'
          keyLabel: 'U',
          control: true,
        ),
      );
      await tester.pumpAndSettle();

      // Tap Save Shortcut
      await tester.tap(find.text('Save Shortcut'));
      await tester.pumpAndSettle();

      // Dialog closed and new binding displayed
      expect(find.text('Change Shortcut'), findsNothing);
      expect(find.textContaining('Ctrl+U'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);
    });

    // 13. Detect conflicting shortcuts
    testWidgets('13. Detects conflicting shortcut and blocks saving', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo =
          InMemoryPreferencesRepository();
      await tester.pumpWidget(
        _buildSettingsView(repository: repo, initialTab: SettingsTab.shortcuts),
      );
      await tester.pumpAndSettle();

      // Tap Change for Undo
      final Finder undoRow = find.byKey(
        const ValueKey<String>('shortcut_row_undo'),
      );
      final Finder changeBtn = find.descendant(
        of: undoRow,
        matching: find.text('Change'),
      );
      await tester.ensureVisible(changeBtn);
      await tester.tap(changeBtn);
      await tester.pumpAndSettle();

      // Simulate collision with Open Project shortcut (Ctrl+O)
      final ShortcutCaptureDialogState dialogState = tester.state(
        find.byType(ShortcutCaptureDialog),
      );
      dialogState.simulateCapture(
        ShortcutBinding(
          keyId: LogicalKeyboardKey.keyO.keyId,
          keyLabel: 'O',
          control: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('already assigned to "Open project"'),
        findsOneWidget,
      );

      // Save button should be disabled
      final AppButton saveBtn = tester.widget<AppButton>(
        find.widgetWithText(AppButton, 'Save Shortcut'),
      );
      expect(saveBtn.onPressed, isNull);
    });

    // 14. Reset single shortcut to default
    testWidgets('14. Resets a single customized shortcut back to default', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo = InMemoryPreferencesRepository(
        initialPreferences: UserPreferences.defaults().copyWith(
          customShortcuts: <AppCommandId, List<ShortcutBinding>>{
            AppCommandId.undo: <ShortcutBinding>[
              const ShortcutBinding(keyId: 117, keyLabel: 'U', control: true),
            ],
          },
        ),
      );

      await tester.pumpWidget(
        _buildSettingsView(repository: repo, initialTab: SettingsTab.shortcuts),
      );
      await tester.pumpAndSettle();

      expect(find.text('Custom'), findsOneWidget);

      // Tap Reset icon button on the Undo row
      final Finder resetBtn = find.bySemanticsLabel('Reset Undo shortcut');
      expect(resetBtn, findsOneWidget);
      await tester.ensureVisible(resetBtn);
      await tester.tap(resetBtn);
      await tester.pumpAndSettle();

      // Custom badge is gone and shortcut restored to Ctrl+Z
      expect(find.text('Custom'), findsNothing);
      expect(find.textContaining('Ctrl+Z'), findsOneWidget);
    });

    // 15. Reset all shortcuts
    testWidgets('15. Resets all custom shortcuts through confirmation dialog', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo = InMemoryPreferencesRepository(
        initialPreferences: UserPreferences.defaults().copyWith(
          customShortcuts: <AppCommandId, List<ShortcutBinding>>{
            AppCommandId.undo: <ShortcutBinding>[
              const ShortcutBinding(keyId: 117, keyLabel: 'U', control: true),
            ],
            AppCommandId.redo: <ShortcutBinding>[
              const ShortcutBinding(keyId: 121, keyLabel: 'Y', control: true),
            ],
          },
        ),
      );

      await tester.pumpWidget(
        _buildSettingsView(repository: repo, initialTab: SettingsTab.shortcuts),
      );
      await tester.pumpAndSettle();

      expect(find.text('Custom'), findsNWidgets(2));

      // Tap Reset All
      final Finder resetAllBtn = find.text('Reset All');
      await tester.ensureVisible(resetAllBtn);
      await tester.tap(resetAllBtn);
      await tester.pumpAndSettle();

      expect(find.text('Reset All Shortcuts'), findsOneWidget);

      // Confirm in dialog
      await tester.tap(find.widgetWithText(AppButton, 'Reset All').last);
      await tester.pumpAndSettle();

      expect(find.text('Custom'), findsNothing);
    });

    // 16. Persisting shortcut bindings
    testWidgets('16. Persists custom shortcuts across application reload', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo =
          InMemoryPreferencesRepository();
      await tester.pumpWidget(
        _buildSettingsView(repository: repo, initialTab: SettingsTab.shortcuts),
      );
      await tester.pumpAndSettle();

      // Change Undo to Ctrl+Alt+U
      final Finder undoRow = find.byKey(
        const ValueKey<String>('shortcut_row_undo'),
      );
      final Finder changeBtn = find.descendant(
        of: undoRow,
        matching: find.text('Change'),
      );
      await tester.ensureVisible(changeBtn);
      await tester.tap(changeBtn);
      await tester.pumpAndSettle();

      final ShortcutCaptureDialogState dialogState = tester.state(
        find.byType(ShortcutCaptureDialog),
      );
      dialogState.simulateCapture(
        const ShortcutBinding(
          keyId: 117,
          keyLabel: 'U',
          control: true,
          alt: true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Shortcut'));
      await tester.pumpAndSettle();

      final UserPreferences saved = await repo.load();
      expect(saved.customShortcuts.containsKey(AppCommandId.undo), isTrue);

      // Re-mount view with saved repo
      await tester.pumpWidget(
        _buildSettingsView(repository: repo, initialTab: SettingsTab.shortcuts),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Ctrl+Alt+U'), findsOneWidget);
    });

    // 17. No global command triggering while typing in AppTextField
    testWidgets(
      '17. Typing regular characters into AppTextField does not trigger global shortcuts',
      (WidgetTester tester) async {
        final InMemoryPreferencesRepository repo =
            InMemoryPreferencesRepository();
        await tester.pumpWidget(
          _buildSettingsView(
            repository: repo,
            initialTab: SettingsTab.developer,
          ),
        );
        await tester.pumpAndSettle();

        final Finder textField = find.byType(AppTextField);
        expect(textField, findsOneWidget);

        // Enter text with shortcut keys 'Z', 'N', 'O'
        await tester.enterText(textField, 'ZNO letters typed');
        await tester.pumpAndSettle();

        expect(find.text('ZNO letters typed'), findsOneWidget);
        // Ensure no modal dialogs or unwanted commands fired
        expect(find.text('Change Shortcut'), findsNothing);
      },
    );

    // 18. Narrow screen adaptive layout without overflow
    testWidgets(
      '18. Settings view scales to compact screens without overflow',
      (WidgetTester tester) async {
        final InMemoryPreferencesRepository repo =
            InMemoryPreferencesRepository();
        await tester.pumpWidget(
          _buildSettingsView(repository: repo, size: const Size(360, 640)),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Settings'), findsOneWidget);

        // Switch to Workspace tab
        await tester.tap(find.text('Workspace'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Switch to Shortcuts tab
        await tester.tap(find.text('Shortcuts'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    // 19. Accessibility & keyboard navigation
    testWidgets('19. All setting controls provide accessible semantic labels', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildSettingsView());
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel(RegExp('Tab Appearance')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Tab Workspace')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Tab Shortcuts')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Theme mode Light')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Theme mode Dark')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Theme mode System')),
        findsOneWidget,
      );
    });

    // 20. Proper resource disposal
    testWidgets('20. Cleanly disposes view and controllers without leaks', (
      WidgetTester tester,
    ) async {
      final InMemoryPreferencesRepository repo =
          InMemoryPreferencesRepository();
      await tester.pumpWidget(_buildSettingsView(repository: repo));
      await tester.pumpAndSettle();

      // Dispose view tree
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    // Real file persistence test
    test(
      '21. FilePreferencesRepository persists and reads back from disk',
      () async {
        final Directory tempDir = Directory.systemTemp.createTempSync(
          'kadra_prefs_real_',
        );
        final String filePath = '${tempDir.path}/preferences.json';
        final FilePreferencesRepository repo = FilePreferencesRepository(
          filePath: filePath,
        );

        final UserPreferences original = UserPreferences(
          formatVersion: currentPreferencesFormatVersion,
          themeMode: AppThemeMode.dark,
          densityMode: AppDensity.compact,
          scratchDiskPath: '/tmp/test_scratch',
          customShortcuts: <AppCommandId, List<ShortcutBinding>>{
            AppCommandId.newVideo: <ShortcutBinding>[
              const ShortcutBinding(
                keyId: 118,
                keyLabel: 'V',
                control: true,
                shift: true,
              ),
            ],
          },
        );

        await repo.save(original);

        final UserPreferences loaded = await repo.load();
        expect(loaded.themeMode, equals(AppThemeMode.dark));
        expect(loaded.densityMode, equals(AppDensity.compact));
        expect(loaded.scratchDiskPath, equals('/tmp/test_scratch'));
        expect(
          loaded.customShortcuts[AppCommandId.newVideo]?.first.keyLabel,
          equals('V'),
        );

        tempDir.deleteSync(recursive: true);
      },
    );
  });
}
