import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'canvas_viewport_controller.dart';

/// Painter that renders a subpixel-stable pixel grid and canvas outline border.
///
/// Designed with performance and visual clarity in mind:
/// - Only draws lines within the visible screen viewport clip.
/// - Lines snap cleanly to canvas integer coordinates without drift or jitter.
/// - Fades out seamlessly below scale 4.0 to eliminate visual noise and moiré patterns.
class PixelGridPainter extends CustomPainter {
  PixelGridPainter({
    required this.controller,
    required this.canvasSize,
    required this.gridColor,
    required this.majorGridColor,
    required this.canvasBorderColor,
    this.canvasShadowColor = const Color(0x33000000),
  }) : super(repaint: controller);

  final CanvasViewportController controller;
  final Size canvasSize;
  final Color gridColor;
  final Color majorGridColor;
  final Color canvasBorderColor;
  final Color canvasShadowColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (canvasSize.width <= 0 || canvasSize.height <= 0) return;

    final double scale = controller.scale;
    final Offset translation = controller.translation;

    // Canvas rectangle in screen pixel coordinates
    final Rect canvasScreenRect = Rect.fromLTWH(
      translation.dx,
      translation.dy,
      canvasSize.width * scale,
      canvasSize.height * scale,
    );

    // Visible viewport rectangle
    final Rect viewportRect = Rect.fromLTWH(0, 0, size.width, size.height);
    final Rect visibleScreenRect = canvasScreenRect.intersect(viewportRect);

    // 1. Draw subtle drop shadow around canvas
    if (canvasScreenRect.width > 0 && canvasScreenRect.height > 0) {
      final Paint shadowPaint = Paint()
        ..color = canvasShadowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 8.0);
      canvas.drawRect(canvasScreenRect, shadowPaint);
    }

    // 2. Draw canvas outline border
    final Paint borderPaint = Paint()
      ..color = canvasBorderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRect(canvasScreenRect, borderPaint);

    // If canvas is completely outside viewport, no grid lines to draw
    if (visibleScreenRect.isEmpty ||
        visibleScreenRect.width <= 0 ||
        visibleScreenRect.height <= 0) {
      return;
    }

    // 3. Pixel Grid: only draw if scale >= 4.0
    if (scale >= 4.0) {
      final double gridAlpha = ((scale - 4.0) / 4.0).clamp(0.0, 1.0);
      final Color effectiveGridColor = gridColor.withValues(
        alpha: (gridColor.a * gridAlpha).clamp(0.0, 1.0),
      );
      final Color effectiveMajorColor = majorGridColor.withValues(
        alpha: (majorGridColor.a * gridAlpha).clamp(0.0, 1.0),
      );

      final Paint minorPaint = Paint()
        ..color = effectiveGridColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5;

      final Paint majorPaint = Paint()
        ..color = effectiveMajorColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;

      // Determine visible integer range of canvas coordinates
      final Offset topLeft = controller.screenToCanvas(
        visibleScreenRect.topLeft,
      );
      final Offset bottomRight = controller.screenToCanvas(
        visibleScreenRect.bottomRight,
      );

      final int startX = math.max(0, topLeft.dx.floor());
      final int endX = math.min(
        canvasSize.width.toInt(),
        bottomRight.dx.ceil(),
      );
      final int startY = math.max(0, topLeft.dy.floor());
      final int endY = math.min(
        canvasSize.height.toInt(),
        bottomRight.dy.ceil(),
      );

      final double screenTop = canvasScreenRect.top;
      final double screenBottom = canvasScreenRect.bottom;
      final double screenLeft = canvasScreenRect.left;
      final double screenRight = canvasScreenRect.right;

      // Clip grid lines to the canvas area
      canvas.save();
      canvas.clipRect(canvasScreenRect);

      // Vertical lines
      for (int x = startX; x <= endX; x++) {
        final double screenX = translation.dx + x * scale;
        final bool isMajor = (x % 10 == 0);
        canvas.drawLine(
          Offset(screenX, screenTop),
          Offset(screenX, screenBottom),
          isMajor ? majorPaint : minorPaint,
        );
      }

      // Horizontal lines
      for (int y = startY; y <= endY; y++) {
        final double screenY = translation.dy + y * scale;
        final bool isMajor = (y % 10 == 0);
        canvas.drawLine(
          Offset(screenLeft, screenY),
          Offset(screenRight, screenY),
          isMajor ? majorPaint : minorPaint,
        );
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant PixelGridPainter oldDelegate) {
    return oldDelegate.controller.scale != controller.scale ||
        oldDelegate.controller.translation != controller.translation ||
        oldDelegate.canvasSize != canvasSize ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.canvasBorderColor != canvasBorderColor;
  }
}
