import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_design/kadra_design.dart';

Widget _host(Widget child, {AppThemeData? theme}) {
  return WidgetsApp(
    color: const Color(0xFF7A5CFA),
    builder: (BuildContext context, Widget? _) => AppThemeScope(
      data: theme ?? AppThemeData.light(),
      child: Center(child: child),
    ),
  );
}

void main() {
  group('AppIcons', () {
    test('every glyph has distinct regular and filled variants', () {
      for (final AppIconGlyph g in AppIcons.all) {
        expect(g.regular20, isNot(equals(g.filled20)), reason: g.name);
        expect(g.regular24, isNot(equals(g.filled24)), reason: g.name);
        expect(g.regular20.fontPackage, 'fluentui_system_icons');
      }
    });

    test('glyph names are unique', () {
      final Set<String> names = AppIcons.all.map((g) => g.name).toSet();
      expect(names.length, AppIcons.all.length);
    });

    test('resolve picks the 20 px master for small sizes', () {
      const AppIconGlyph g = AppIcons.play;
      expect(g.resolve(size: 16), g.regular20);
      expect(g.resolve(size: 20, filled: true), g.filled20);
      expect(g.resolve(size: 24), g.regular24);
      expect(g.resolve(size: 32, filled: true), g.filled24);
    });
  });

  group('AppBreakpoints', () {
    test('classifies widths', () {
      expect(AppBreakpoints.classify(390), WindowClass.compact);
      expect(AppBreakpoints.classify(600), WindowClass.medium);
      expect(AppBreakpoints.classify(1024), WindowClass.expanded);
      expect(AppBreakpoints.classify(1920), WindowClass.large);
      expect(WindowClass.large.atLeast(WindowClass.medium), isTrue);
    });
  });

  group('AppThemeData', () {
    test('light and dark differ and keep brightness', () {
      final AppThemeData light = AppThemeData.light();
      final AppThemeData dark = AppThemeData.dark();
      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
      expect(light, isNot(equals(dark)));
      expect(light, equals(AppThemeData.light()));
      expect(dark.typography.body.color, AppColors.dark.textPrimary);
    });

    test('typography uses platform font when nothing is bundled', () {
      final AppTypography t = AppThemeData.light().typography;
      expect(t.body.fontFamily, isNull);
      expect(t.mono.fontFeatures, isNotEmpty);
    });

    test('typography uses a registered bundled family', () {
      final FontRegistry fonts = FontRegistry(
        roles: <FontRole, FontFamilyDescriptor>{
          FontRole.ui: const FontFamilyDescriptor(
            family: 'TestSans',
            source: FontSource.bundled,
            license: 'OFL-1.1',
          ),
        },
      );
      final AppTypography t = AppThemeData.light(fonts: fonts).typography;
      expect(t.body.fontFamily, 'packages/kadra_design/TestSans');
      expect(t.mono.fontFamily, isNull);
    });
  });

  group('AppButton', () {
    testWidgets('tap invokes onPressed', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(
          AppButton(
            label: 'Export',
            icon: AppIcons.export,
            onPressed: () => taps++,
          ),
        ),
      );
      await tester.tap(find.text('Export'));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('keyboard activation via Enter when focused', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(AppButton(label: 'Go', autofocus: true, onPressed: () => taps++)),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('disabled button ignores taps', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(const AppButton(label: 'Off', onPressed: null)),
      );
      await tester.tap(find.text('Off'), warnIfMissed: false);
      await tester.pump();
      expect(find.text('Off'), findsOneWidget);
    });

    testWidgets('selected AppIconButton shows the filled glyph', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          AppIconButton(
            icon: AppIcons.home,
            semanticLabel: 'Home',
            selected: true,
            onPressed: () {},
          ),
          theme: AppThemeData.dark(),
        ),
      );
      final Icon icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, AppIcons.home.filled20);
    });
  });
}
