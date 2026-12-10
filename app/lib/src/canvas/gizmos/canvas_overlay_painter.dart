import 'package:flutter/widgets.dart';

import '../canvas_viewport_controller.dart';
import '../snapping/smart_snapping.dart';
import 'transform_handle.dart';

/// Custom painter rendering interactive canvas overlay elements:
/// - Active marquee drag selection box.
/// - Collective selection bounding box.
/// - 8 resize handles maintaining constant screen-pixel dimensions.
/// - Rotation handle extended above top-center.
/// - Dynamic smart snapping alignment guides.
class CanvasOverlayPainter extends CustomPainter {
  const CanvasOverlayPainter({
    required this.controller,
    this.selectionBox,
    this.rotationDeg = 0.0,
    this.marqueeBox,
    this.snapGuides = const <SnapGuideLine>[],
    required this.accentColor,
    required this.guideColor,
    required this.handleFillColor,
    this.handleSize = 8.0,
    this.rotateHandleDistance = 24.0,
    this.isSelectionLocked = false,
  }) : super(repaint: controller);

  final CanvasViewportController controller;
  final Rect? selectionBox;
  final double rotationDeg;
  final Rect? marqueeBox;
  final List<SnapGuideLine> snapGuides;
  final Color accentColor;
  final Color guideColor;
  final Color handleFillColor;
  final double handleSize;
  final double rotateHandleDistance;
  final bool isSelectionLocked;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Draw Marquee Selection Box if active
    if (marqueeBox != null) {
      _paintMarquee(canvas);
    }

    // 2. Draw Smart Snapping Guide Lines
    if (snapGuides.isNotEmpty) {
      _paintSnapGuides(canvas);
    }

    // 3. Draw Selection Bounding Box & Transform Gizmos
    if (selectionBox != null && !selectionBox!.isEmpty) {
      _paintGizmos(canvas);
    }
  }

  void _paintMarquee(Canvas canvas) {
    final Rect m = marqueeBox!;
    final Offset screenTopLeft = controller.canvasToScreen(m.topLeft);
    final Offset screenBottomRight = controller.canvasToScreen(m.bottomRight);
    final Rect screenRect = Rect.fromPoints(screenTopLeft, screenBottomRight);

    final Paint fillPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.15)
      ..style = PaintingStyle.fill;

    final Paint borderPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawRect(screenRect, fillPaint);
    canvas.drawRect(screenRect, borderPaint);
  }

  void _paintSnapGuides(Canvas canvas) {
    final Paint guidePaint = Paint()
      ..color = guideColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final SnapGuideLine guide in snapGuides) {
      Offset p1;
      Offset p2;

      if (guide.isVertical) {
        p1 = controller.canvasToScreen(Offset(guide.position, guide.start));
        p2 = controller.canvasToScreen(Offset(guide.position, guide.end));
      } else {
        p1 = controller.canvasToScreen(Offset(guide.start, guide.position));
        p2 = controller.canvasToScreen(Offset(guide.end, guide.position));
      }

      canvas.drawLine(p1, p2, guidePaint);
    }
  }

  void _paintGizmos(Canvas canvas) {
    final Rect box = selectionBox!;

    final Offset screenTL = controller.canvasToScreen(box.topLeft);
    final Offset screenBR = controller.canvasToScreen(box.bottomRight);

    final Rect screenBox = Rect.fromLTRB(
      screenTL.dx,
      screenTL.dy,
      screenBR.dx,
      screenBR.dy,
    );

    // Selection border stroke
    final Paint borderPaint = Paint()
      ..color = isSelectionLocked
          ? accentColor.withValues(alpha: 0.55)
          : accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawRect(screenBox, borderPaint);

    // Locked selections display only a non-interactive bounding outline (no resize/rotate handles).
    if (isSelectionLocked) {
      return;
    }

    // Stem line connecting top-center to rotation handle
    final Offset tcScreen = controller.canvasToScreen(box.topCenter);
    final Offset rotScreen = Offset(
      tcScreen.dx,
      tcScreen.dy - rotateHandleDistance,
    );

    final Paint stemPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawLine(tcScreen, rotScreen, stemPaint);

    // Paint 8 resize handles
    final Paint handleFill = Paint()
      ..color = handleFillColor
      ..style = PaintingStyle.fill;

    final Paint handleStroke = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (final TransformHandle handle in TransformHandle.values) {
      if (handle == TransformHandle.rotate) continue;

      final Offset posCanvas = handle.getPosition(box);
      final Offset posScreen = controller.canvasToScreen(posCanvas);
      final Rect handleRect = Rect.fromCenter(
        center: posScreen,
        width: handleSize,
        height: handleSize,
      );

      canvas.drawRect(handleRect, handleFill);
      canvas.drawRect(handleRect, handleStroke);
    }

    // Paint circular rotation handle
    canvas.drawCircle(rotScreen, handleSize / 2.0, handleFill);
    canvas.drawCircle(rotScreen, handleSize / 2.0, handleStroke);
  }

  /// Hit-tests a screen point against the gizmo handles.
  TransformHandle? hitTestHandle(
    Offset screenPoint, {
    double hitRadius = 10.0,
  }) {
    if (selectionBox == null || selectionBox!.isEmpty) return null;

    final Rect box = selectionBox!;

    // 1. Check rotation handle first
    final Offset tcScreen = controller.canvasToScreen(box.topCenter);
    final Offset rotScreen = Offset(
      tcScreen.dx,
      tcScreen.dy - rotateHandleDistance,
    );
    if ((screenPoint - rotScreen).distance <= hitRadius) {
      return TransformHandle.rotate;
    }

    // 2. Check 8 resize handles
    for (final TransformHandle handle in TransformHandle.values) {
      if (handle == TransformHandle.rotate) continue;
      final Offset posCanvas = handle.getPosition(box);
      final Offset posScreen = controller.canvasToScreen(posCanvas);
      if ((screenPoint - posScreen).distance <= hitRadius) {
        return handle;
      }
    }

    return null;
  }

  @override
  bool shouldRepaint(covariant CanvasOverlayPainter oldDelegate) {
    return oldDelegate.selectionBox != selectionBox ||
        oldDelegate.marqueeBox != marqueeBox ||
        oldDelegate.snapGuides != snapGuides ||
        oldDelegate.rotationDeg != rotationDeg ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.guideColor != guideColor ||
        oldDelegate.handleFillColor != handleFillColor ||
        oldDelegate.isSelectionLocked != isSelectionLocked;
  }
}
