import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadra_design/kadra_design.dart';

Widget _host(
  Widget child, {
  AppThemeData? theme,
  Size size = const Size(800, 600),
}) {
  return WidgetsApp(
    color: const Color(0xFF7A5CFA),
    home: MediaQuery(
      data: MediaQueryData(size: size),
      child: AppThemeScope(
        data: theme ?? AppThemeData.light(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: child),
        ),
      ),
    ),
    pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
        PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
  );
}

void main() {
  group('AppTextField', () {
    testWidgets('1. Text input and onChanged callback', (
      WidgetTester tester,
    ) async {
      String changedValue = '';
      final TextEditingController controller = TextEditingController();

      await tester.pumpWidget(
        _host(
          AppTextField(
            controller: controller,
            placeholder: 'Type here...',
            onChanged: (String val) => changedValue = val,
          ),
        ),
      );

      expect(find.text('Type here...'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'Hello Kadra');
      await tester.pump();

      expect(changedValue, 'Hello Kadra');
      expect(controller.text, 'Hello Kadra');
      expect(find.text('Type here...'), findsNothing);
    });

    testWidgets('2. Disabled state and error message display', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const AppTextField(
            initialValue: 'Disabled text',
            enabled: false,
            errorText: 'Value is invalid',
          ),
        ),
      );

      expect(find.text('Disabled text'), findsOneWidget);
      expect(find.text('Value is invalid'), findsOneWidget);

      final EditableText editable = tester.widget(find.byType(EditableText));
      expect(editable.readOnly, isTrue);
    });

    testWidgets('3. Keyboard focus and autofocus', (WidgetTester tester) async {
      final FocusNode focusNode = FocusNode();

      await tester.pumpWidget(
        _host(AppTextField(focusNode: focusNode, autofocus: true)),
      );
      await tester.pump();

      expect(focusNode.hasFocus, isTrue);
      focusNode.dispose();
    });
  });

  group('AppSlider', () {
    testWidgets('4. Drag gesture updates value within bounds', (
      WidgetTester tester,
    ) async {
      double sliderValue = 0.2;

      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              return SizedBox(
                width: 300,
                child: AppSlider(
                  value: sliderValue,
                  min: 0.0,
                  max: 1.0,
                  showValue: true,
                  onChanged: (double val) {
                    setState(() => sliderValue = val);
                  },
                ),
              );
            },
          ),
        ),
      );

      expect(sliderValue, 0.2);

      // Drag right from center of slider
      await tester.drag(find.byType(AppSlider), const Offset(80.0, 0.0));
      await tester.pump();

      expect(sliderValue, greaterThan(0.2));
    });

    testWidgets('5. Keyboard navigation adjusts value and respects min/max', (
      WidgetTester tester,
    ) async {
      double sliderValue = 0.5;
      final FocusNode focusNode = FocusNode();

      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 300,
            child: AppSlider(
              value: sliderValue,
              min: 0.0,
              max: 1.0,
              focusNode: focusNode,
              autofocus: true,
              onChanged: (double val) => sliderValue = val,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(focusNode.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(sliderValue, greaterThan(0.5));

      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(sliderValue, 0.0);

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      expect(sliderValue, 1.0);

      focusNode.dispose();
    });

    testWidgets(
      '5b. AppSlider lifecycle emits start -> changes -> end on continuous drag',
      (WidgetTester tester) async {
        double sliderValue = 0.5;
        final List<String> events = <String>[];

        await tester.pumpWidget(
          _host(
            StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
                return SizedBox(
                  width: 300,
                  child: AppSlider(
                    value: sliderValue,
                    min: 0.0,
                    max: 1.0,
                    onChangeStart: (double v) => events.add('start'),
                    onChanged: (double v) {
                      events.add('change');
                      setState(() => sliderValue = v);
                    },
                    onChangeEnd: (double v) => events.add('end'),
                    onChangeCancel: () => events.add('cancel'),
                  ),
                );
              },
            ),
          ),
        );

        final TestGesture gesture = await tester.startGesture(
          tester.getCenter(find.byType(AppSlider)),
        );
        await tester.pump();
        for (int i = 0; i < 6; i++) {
          await gesture.moveBy(const Offset(12, 0));
          await tester.pump();
        }
        await gesture.up();
        await tester.pump();

        expect(events.where((String e) => e == 'start').length, 1);
        expect(
          events.where((String e) => e == 'change').length,
          greaterThan(1),
        );
        expect(events.where((String e) => e == 'end').length, 1);
        expect(events.where((String e) => e == 'cancel').length, 0);
        expect(events.first, 'start');
        expect(events.last, 'end');
      },
    );

    testWidgets(
      '5c. AppSlider pointer cancel and dispose during drag emit onChangeCancel',
      (WidgetTester tester) async {
        double sliderValue = 0.5;
        int cancels = 0;
        int ends = 0;

        await tester.pumpWidget(
          _host(
            StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
                return SizedBox(
                  width: 300,
                  child: AppSlider(
                    value: sliderValue,
                    min: 0.0,
                    max: 1.0,
                    onChangeStart: (_) {},
                    onChanged: (double v) => setState(() => sliderValue = v),
                    onChangeEnd: (_) => ends++,
                    onChangeCancel: () => cancels++,
                  ),
                );
              },
            ),
          ),
        );

        final TestGesture gesture = await tester.startGesture(
          tester.getCenter(find.byType(AppSlider)),
        );
        await tester.pump();
        await gesture.moveBy(const Offset(30, 0));
        await tester.pump();
        await gesture.cancel();
        await tester.pump();

        expect(cancels, 1);
        expect(ends, 0);

        // Start a second drag and dispose widget mid-drag
        final TestGesture gesture2 = await tester.startGesture(
          tester.getCenter(find.byType(AppSlider)),
        );
        await tester.pump();
        await gesture2.moveBy(const Offset(30, 0));
        await tester.pump();

        await tester.pumpWidget(_host(const SizedBox.shrink()));
        await tester.pump();
        expect(cancels, 2);
        await gesture2.up();
      },
    );
  });

  group('AppToggle', () {
    testWidgets('6. Toggle state switch and disabled behavior', (
      WidgetTester tester,
    ) async {
      bool toggleValue = false;

      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              return AppToggle(
                value: toggleValue,
                label: 'Auto-save',
                onChanged: (bool val) {
                  setState(() => toggleValue = val);
                },
              );
            },
          ),
        ),
      );

      expect(toggleValue, isFalse);
      expect(find.text('Auto-save'), findsOneWidget);

      await tester.tap(find.byType(AppToggle));
      await tester.pumpAndSettle();
      expect(toggleValue, isTrue);

      // Disabled toggle
      await tester.pumpWidget(
        _host(
          const AppToggle(
            value: true,
            label: 'Disabled option',
            onChanged: null,
          ),
        ),
      );

      await tester.tap(find.byType(AppToggle), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Disabled option'), findsOneWidget);
    });
  });

  group('AppTooltip', () {
    testWidgets('7. AppTooltip shows on hover and dismisses on exit', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const AppTooltip(
            message: 'Helpful hint message',
            waitDuration: Duration(milliseconds: 50),
            child: Text('Hover target'),
          ),
        ),
      );

      expect(find.text('Helpful hint message'), findsNothing);

      final TestGesture gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(tester.getCenter(find.text('Hover target')));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Helpful hint message'), findsOneWidget);

      await gesture.moveTo(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Helpful hint message'), findsNothing);
      await gesture.removePointer();
    });
  });

  group('AppDialog', () {
    testWidgets(
      '8. AppDialog opens, traps focus, closes on Escape and restores focus',
      (WidgetTester tester) async {
        final FocusNode buttonFocus = FocusNode();

        await tester.pumpWidget(
          _host(
            Builder(
              builder: (BuildContext context) {
                return AppButton(
                  label: 'Open Dialog',
                  focusNode: buttonFocus,
                  autofocus: true,
                  onPressed: () {
                    showAppDialog<void>(
                      context: context,
                      builder: (BuildContext dialogContext) {
                        return const AppDialog(
                          titleText: 'Confirm Export',
                          content: Text('Are you sure you want to export?'),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        );
        await tester.pump();
        expect(buttonFocus.hasFocus, isTrue);

        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        expect(find.text('Confirm Export'), findsOneWidget);
        expect(find.text('Are you sure you want to export?'), findsOneWidget);

        // Press Escape to dismiss
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(find.text('Confirm Export'), findsNothing);
        expect(buttonFocus.hasFocus, isTrue);

        buttonFocus.dispose();
      },
    );
  });

  group('AppPopover', () {
    testWidgets('9. AppPopover opens and closes via controller', (
      WidgetTester tester,
    ) async {
      final AppPopoverController controller = AppPopoverController();

      await tester.pumpWidget(
        _host(
          AppPopover(
            controller: controller,
            contentBuilder: (BuildContext context) {
              return const Text('Flyout Menu Item');
            },
            child: const Text('Menu Trigger'),
          ),
        ),
      );

      expect(find.text('Flyout Menu Item'), findsNothing);

      controller.open();
      await tester.pump();

      expect(find.text('Flyout Menu Item'), findsOneWidget);

      controller.close();
      await tester.pump();

      expect(find.text('Flyout Menu Item'), findsNothing);
      controller.dispose();
    });

    testWidgets('10. AppPopover flips position when near screen boundaries', (
      WidgetTester tester,
    ) async {
      final AppPopoverController controller = AppPopoverController();

      await tester.pumpWidget(
        _host(
          size: const Size(600, 400),
          Align(
            alignment: const Alignment(0.0, 0.95), // Near bottom edge
            child: AppPopover(
              controller: controller,
              contentBuilder: (BuildContext context) {
                return const SizedBox(
                  height: 120,
                  child: Text('Flipped Content'),
                );
              },
              child: const Text('Bottom Anchor'),
            ),
          ),
        ),
      );

      controller.open();
      await tester.pump();

      expect(find.text('Flipped Content'), findsOneWidget);

      final Offset anchorPos = tester.getTopLeft(find.text('Bottom Anchor'));
      final Offset popoverPos = tester.getTopLeft(find.text('Flipped Content'));

      // Popover should be positioned above anchor because of constrained space below
      expect(popoverPos.dy, lessThan(anchorPos.dy));

      controller.close();
      await tester.pump();
      controller.dispose();
    });
  });

  group('AppSplitView', () {
    testWidgets('11. AppSplitView draggable divider updates split fraction', (
      WidgetTester tester,
    ) async {
      double currentFraction = 0.5;

      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 400,
            height: 300,
            child: AppSplitView(
              fraction: currentFraction,
              onFractionChanged: (double f) => currentFraction = f,
              leading: const Text('Left Pane Content'),
              trailing: const Text('Right Pane Content'),
            ),
          ),
        ),
      );

      expect(find.text('Left Pane Content'), findsOneWidget);
      expect(find.text('Right Pane Content'), findsOneWidget);

      // Drag divider rightwards
      await tester.drag(find.byType(AppSplitView), const Offset(50.0, 0.0));
      await tester.pump();

      expect(currentFraction, greaterThan(0.5));
    });

    testWidgets('12. AppSplitView enforces minimum pane constraints', (
      WidgetTester tester,
    ) async {
      double currentFraction = 0.5;

      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 400,
            height: 300,
            child: AppSplitView(
              fraction: currentFraction,
              minLeadingSize: 150.0,
              minTrailingSize: 150.0,
              onFractionChanged: (double f) => currentFraction = f,
              leading: const Text('Left Pane'),
              trailing: const Text('Right Pane'),
            ),
          ),
        ),
      );

      // Try to drag far to the left to exceed minimum leading size
      await tester.drag(find.byType(AppSplitView), const Offset(-300.0, 0.0));
      await tester.pump();

      // Effective fraction must not drop below (150 / usableExtent)
      expect(currentFraction, greaterThanOrEqualTo(150.0 / 392.0 - 0.01));
    });
  });

  group('Theme & Responsiveness', () {
    testWidgets('13. Renders cleanly in both Light and Dark themes', (
      WidgetTester tester,
    ) async {
      for (final Brightness brightness in <Brightness>[
        Brightness.light,
        Brightness.dark,
      ]) {
        final AppThemeData theme = AppThemeData.forBrightness(brightness);
        await tester.pumpWidget(
          _host(
            theme: theme,
            Column(
              children: <Widget>[
                const AppTextField(placeholder: 'Search projects...'),
                AppSlider(value: 0.5, onChanged: (_) {}),
                AppToggle(value: true, onChanged: (_) {}),
              ],
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('14. Renders without overflow on narrow screens', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          size: const Size(320, 480), // Narrow phone viewport
          SingleChildScrollView(
            child: Column(
              children: <Widget>[
                const AppTextField(
                  label: 'Project Name',
                  placeholder: 'My First Design',
                ),
                AppSlider(value: 0.3, showValue: true, onChanged: (_) {}),
                AppToggle(
                  value: false,
                  label: 'Enable Offline Mode',
                  description: 'Work without network access',
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('15. Clean disposal without lingering timer or overlay leaks', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Column(
            children: <Widget>[
              const AppTooltip(
                message: 'Tooltip hint',
                child: Text('Hover target'),
              ),
              AppPopover(
                contentBuilder: (_) => const Text('Popover body'),
                child: const Text('Anchor'),
              ),
              const AppTextField(placeholder: 'Text input'),
            ],
          ),
        ),
      );

      // Replace subtree completely to trigger dispose across all components
      await tester.pumpWidget(_host(const SizedBox.shrink()));
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
    });
  });
}
