import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_app/src/projects/in_memory_project_repository.dart';
import 'package:kadra_app/src/projects/models/project_summary.dart';
import 'package:kadra_app/src/projects/project_hub_view.dart';
import 'package:kadra_app/src/projects/project_repository.dart';
import 'package:kadra_app/src/projects/projects_provider.dart';
import 'package:kadra_app/src/projects/widgets/crash_recovery_banner.dart';
import 'package:kadra_app/src/projects/widgets/project_card.dart';
import 'package:kadra_app/src/providers.dart';
import 'package:kadra_design/kadra_design.dart';
import 'package:kadra_engine/kadra_engine.dart';

Widget _buildHub({
  ProjectRepository? repository,
  EngineGateway? gateway,
  AppThemeData? theme,
  Size size = const Size(1200, 800),
  ValueChanged<ProjectSummary>? onOpenProject,
}) {
  return ProviderScope(
    overrides: [
      projectRepositoryProvider.overrideWithValue(
        repository ?? InMemoryProjectRepository(),
      ),
      engineGatewayProvider.overrideWithValue(gateway ?? FakeEngineGateway()),
    ],
    child: WidgetsApp(
      color: const Color(0xFF7A5CFA),
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: AppThemeScope(
          data: theme ?? AppThemeData.light(),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: ProjectHubView(onOpenProject: onOpenProject),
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
  group('ProjectHubView', () {
    testWidgets('1. Empty project list shows empty state', (
      WidgetTester tester,
    ) async {
      final InMemoryProjectRepository repo = InMemoryProjectRepository(
        initialProjects: <ProjectSummary>[],
      );

      await tester.pumpWidget(_buildHub(repository: repo));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('empty-projects-view')),
        findsOneWidget,
      );
      expect(find.text('No projects yet'), findsOneWidget);
      expect(find.byType(ProjectCard), findsNothing);
    });

    testWidgets(
      '2. Displays project cards with titles, dimensions and badges',
      (WidgetTester tester) async {
        await tester.pumpWidget(_buildHub());
        await tester.pumpAndSettle();

        expect(find.text('Summer Sale Promo'), findsOneWidget);
        expect(find.text('Product Launch Intro'), findsOneWidget);
        expect(find.text('Feature Showcase Reel'), findsOneWidget);
        expect(find.text('1080 × 1080'), findsWidgets);
        expect(find.byType(ProjectCard), findsNWidgets(3));
      },
    );

    testWidgets('3. Adaptive grid adjusts layout across screen sizes', (
      WidgetTester tester,
    ) async {
      // Desktop wide
      await tester.pumpWidget(_buildHub(size: const Size(1440, 900)));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('projects-grid')),
        findsOneWidget,
      );

      // Narrow mobile
      await tester.pumpWidget(_buildHub(size: const Size(400, 800)));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('projects-grid')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('4. Open New Project dialog on clicking button', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildHub());
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(AppButton, 'New Project').first);
      await tester.pumpAndSettle();

      expect(find.byType(AppDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.text('New Project'),
        ),
        findsOneWidget,
      );
      expect(find.text('Project Title'), findsOneWidget);
      expect(find.text('Canvas Preset'), findsOneWidget);
    });

    testWidgets('5. Selecting presets updates dimensions display', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildHub());
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(AppButton, 'New Project').first);
      await tester.pumpAndSettle();

      // Tap Story / Reel
      await tester.tap(find.text('Story / Reel'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.textContaining('1080 × 1920'),
        ),
        findsWidgets,
      );

      // Tap YouTube
      await tester.tap(find.text('YouTube'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.textContaining('1920 × 1080'),
        ),
        findsWidgets,
      );

      // Tap Presentation 16:9
      await tester.tap(find.text('Presentation 16:9'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.textContaining('1920 × 1080'),
        ),
        findsWidgets,
      );

      // Tap Instagram Post
      await tester.tap(find.text('Instagram Post'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.textContaining('1080 × 1080'),
        ),
        findsWidgets,
      );

      // Tap Custom
      await tester.tap(find.text('Custom'));
      await tester.pump();
      expect(find.text('Width (px)'), findsOneWidget);
      expect(find.text('Height (px)'), findsOneWidget);
    });

    testWidgets('6. Custom dimensions input accepts user numbers', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildHub());
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(AppButton, 'New Project').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Custom'));
      await tester.pump();

      // Enter width 2560 and height 1440
      final Finder widthInput = find.widgetWithText(AppTextField, 'Width (px)');
      final Finder heightInput = find.widgetWithText(
        AppTextField,
        'Height (px)',
      );

      await tester.enterText(
        find.descendant(of: widthInput, matching: find.byType(EditableText)),
        '2560',
      );
      await tester.enterText(
        find.descendant(of: heightInput, matching: find.byType(EditableText)),
        '1440',
      );
      await tester.pump();

      expect(find.text('2560'), findsOneWidget);
      expect(find.text('1440'), findsOneWidget);
    });

    testWidgets('7. Error shown when width is 0 in Custom mode', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildHub());
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(AppButton, 'New Project').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Custom'));
      await tester.pump();

      final Finder widthInput = find.widgetWithText(AppTextField, 'Width (px)');
      await tester.enterText(
        find.descendant(of: widthInput, matching: find.byType(EditableText)),
        '0',
      );
      await tester.pump();

      expect(find.text('Width must be greater than 0'), findsOneWidget);
    });

    testWidgets('8. Error shown when height is negative or invalid', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildHub());
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(AppButton, 'New Project').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Custom'));
      await tester.pump();

      final Finder heightInput = find.widgetWithText(
        AppTextField,
        'Height (px)',
      );
      await tester.enterText(
        find.descendant(of: heightInput, matching: find.byType(EditableText)),
        '-50',
      );
      await tester.pump();

      expect(find.text('Height must be greater than 0'), findsOneWidget);
    });

    testWidgets('9. Successful project creation adds card to list', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildHub());
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(AppButton, 'New Project').first);
      await tester.pumpAndSettle();

      // Enter title
      final Finder titleInput = find.widgetWithText(
        AppTextField,
        'Project Title',
      );
      await tester.enterText(
        find.descendant(of: titleInput, matching: find.byType(EditableText)),
        'My Brand Commercial',
      );
      await tester.tap(find.text('YouTube'));
      await tester.pump();

      await tester.tap(find.widgetWithText(AppButton, 'Create Project'));
      await tester.pumpAndSettle();

      // Dialog is dismissed and new card is visible
      expect(find.byType(AppDialog), findsNothing);
      expect(find.text('My Brand Commercial'), findsOneWidget);
    });

    testWidgets(
      '10. Disabled create button when title is blank or input invalid',
      (WidgetTester tester) async {
        await tester.pumpWidget(_buildHub());
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(AppButton, 'New Project').first);
        await tester.pumpAndSettle();

        final Finder titleInput = find.widgetWithText(
          AppTextField,
          'Project Title',
        );
        await tester.enterText(
          find.descendant(of: titleInput, matching: find.byType(EditableText)),
          '   ',
        );
        await tester.pump();

        final AppButton createButton = tester.widget(
          find.widgetWithText(AppButton, 'Create Project'),
        );
        expect(createButton.onPressed, isNull);
      },
    );

    testWidgets('11. Clicking project card triggers open callback', (
      WidgetTester tester,
    ) async {
      ProjectSummary? openedProject;

      await tester.pumpWidget(
        _buildHub(onOpenProject: (ProjectSummary p) => openedProject = p),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Summer Sale Promo'));
      await tester.pump();

      expect(openedProject, isNotNull);
      expect(openedProject!.title, 'Summer Sale Promo');
    });

    testWidgets(
      '12. Crash recovery banner shows only when recovery state exists',
      (WidgetTester tester) async {
        // No recovery
        final InMemoryProjectRepository normalRepo = InMemoryProjectRepository(
          initialRecoverableProject: null,
        );
        await tester.pumpWidget(_buildHub(repository: normalRepo));
        await tester.pumpAndSettle();
        expect(find.byType(CrashRecoveryBanner), findsNothing);

        // With recovery
        final InMemoryProjectRepository recoveryRepo =
            InMemoryProjectRepository(
              initialRecoverableProject: ProjectSummary(
                id: 'crashed-1',
                title: 'Unsaved Crash Project',
                width: 1080,
                height: 1080,
                mode: 'design',
                hasCrashRecovery: true,
                createdAt: DateTime.now(),
                updatedAt: DateTime.now(),
              ),
            );
        await tester.pumpWidget(_buildHub(repository: recoveryRepo));
        await tester.pumpAndSettle();

        expect(find.byType(CrashRecoveryBanner), findsOneWidget);
        expect(find.text('Unsaved project session detected'), findsOneWidget);
      },
    );

    testWidgets('13. Dismissing recovery banner clears it from UI', (
      WidgetTester tester,
    ) async {
      final InMemoryProjectRepository recoveryRepo = InMemoryProjectRepository(
        initialRecoverableProject: ProjectSummary(
          id: 'crashed-1',
          title: 'Crash Project',
          width: 1920,
          height: 1080,
          mode: 'video',
          hasCrashRecovery: true,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      await tester.pumpWidget(_buildHub(repository: recoveryRepo));
      await tester.pumpAndSettle();

      expect(find.byType(CrashRecoveryBanner), findsOneWidget);

      await tester.tap(find.widgetWithText(AppButton, 'Dismiss'));
      await tester.pumpAndSettle();

      expect(find.byType(CrashRecoveryBanner), findsNothing);
    });

    testWidgets('14. Renders cleanly in both Light and Dark themes', (
      WidgetTester tester,
    ) async {
      for (final Brightness b in <Brightness>[
        Brightness.light,
        Brightness.dark,
      ]) {
        await tester.pumpWidget(
          _buildHub(theme: AppThemeData.forBrightness(b)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('15. Narrow mobile viewport renders without overflow', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildHub(size: const Size(320, 568)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('16. Search filters project list in real time', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildHub());
      await tester.pumpAndSettle();

      expect(find.text('Summer Sale Promo'), findsOneWidget);
      expect(find.text('Product Launch Intro'), findsOneWidget);

      // Search for "Summer"
      final Finder searchInput = find.widgetWithText(
        AppTextField,
        'Search projects by title…',
      );
      await tester.enterText(
        find.descendant(of: searchInput, matching: find.byType(EditableText)),
        'Summer',
      );
      await tester.pumpAndSettle();

      expect(find.text('Summer Sale Promo'), findsOneWidget);
      expect(find.text('Product Launch Intro'), findsNothing);

      // Clear search
      await tester.tap(find.bySemanticsLabel('Clear search'));
      await tester.pumpAndSettle();

      expect(find.text('Summer Sale Promo'), findsOneWidget);
      expect(find.text('Product Launch Intro'), findsOneWidget);
    });
  });
}
