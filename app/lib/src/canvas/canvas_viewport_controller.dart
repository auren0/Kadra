import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Camera controller managing interactive pan, zoom around focal point,
/// and coordinate transformations for [CanvasViewport] on top of [Matrix4].
class CanvasViewportController extends ChangeNotifier {
  CanvasViewportController({
    double initialScale = 1.0,
    Offset initialTranslation = Offset.zero,
    this.minScale = 0.05,
    this.maxScale = 32.0,
  }) : _scale = initialScale.clamp(minScale, maxScale),
       _translation = initialTranslation;

  final double minScale;
  final double maxScale;

  double _scale;
  Offset _translation;
  Size? viewportSize;
  Size? canvasSize;

  /// Current zoom factor (1.0 = 100%).
  double get scale => _scale;

  set scale(double value) {
    final double clamped = value.clamp(minScale, maxScale);
    if (_scale != clamped) {
      _scale = clamped;
      notifyListeners();
    }
  }

  /// Current viewport translation offset in screen pixels.
  Offset get translation => _translation;

  set translation(Offset value) {
    if (_translation != value) {
      _translation = value;
      notifyListeners();
    }
  }

  /// Rounded zoom percentage (e.g. 100 for 1.0x).
  int get zoomPercentage => (_scale * 100).round();

  /// 4x4 Transformation matrix representing the current camera transform.
  Matrix4 get transformMatrix {
    final Matrix4 m = Matrix4.identity();
    m.translateByDouble(_translation.dx, _translation.dy, 0.0, 1.0);
    m.scaleByDouble(_scale, _scale, 1.0, 1.0);
    return m;
  }

  /// Inverse 4x4 transformation matrix mapping screen coordinates to canvas space.
  Matrix4 get inverseTransformMatrix => Matrix4.inverted(transformMatrix);

  /// Converts a screen pixel coordinate to canvas document space.
  Offset screenToCanvas(Offset screenPoint) {
    if (_scale == 0) return Offset.zero;
    return (screenPoint - _translation) / _scale;
  }

  /// Converts a canvas document coordinate to screen pixel space.
  Offset canvasToScreen(Offset canvasPoint) {
    return _translation + canvasPoint * _scale;
  }

  /// Returns the canvas-space coordinate of the current visible viewport center.
  ///
  /// Falls back to [fallbackCanvasSize] / [canvasSize] center when layout has
  /// not completed yet.
  Offset visibleCenterInCanvas({Size? fallbackCanvasSize}) {
    final Size? vSize = viewportSize;
    if (vSize != null && vSize.width > 0 && vSize.height > 0) {
      return screenToCanvas(Offset(vSize.width / 2, vSize.height / 2));
    }
    final Size? cSize = fallbackCanvasSize ?? canvasSize;
    if (cSize != null && cSize.width > 0 && cSize.height > 0) {
      return Offset(cSize.width / 2, cSize.height / 2);
    }
    return Offset.zero;
  }

  /// Pans the camera by the given screen [delta].
  void pan(Offset delta) {
    _translation += delta;
    notifyListeners();
  }

  /// Multiplies the current scale by [factor] keeping the canvas point under [focalPoint] invariant.
  void zoom(double factor, {Offset focalPoint = Offset.zero}) {
    if (factor <= 0 || factor.isNaN || factor.isInfinite) return;

    final double oldScale = _scale;
    final double newScale = (_scale * factor).clamp(minScale, maxScale);
    if (newScale == oldScale) return;

    final double effectiveFactor = newScale / oldScale;
    _translation = focalPoint - (focalPoint - _translation) * effectiveFactor;
    _scale = newScale;
    notifyListeners();
  }

  /// Sets the absolute [newScale] relative to [focalPoint].
  void setScale(double newScale, {Offset focalPoint = Offset.zero}) {
    if (_scale <= 0) return;
    zoom(newScale / _scale, focalPoint: focalPoint);
  }

  /// Fits the canvas inside [viewportSize] with comfortable [padding], centering it.
  void fitToScreen({
    required Size viewportSize,
    required Size canvasSize,
    double padding = 32.0,
  }) {
    this.viewportSize = viewportSize;
    this.canvasSize = canvasSize;

    if (canvasSize.width <= 0 ||
        canvasSize.height <= 0 ||
        viewportSize.width <= 0 ||
        viewportSize.height <= 0) {
      return;
    }

    final double availWidth = math.max(10.0, viewportSize.width - padding * 2);
    final double availHeight = math.max(
      10.0,
      viewportSize.height - padding * 2,
    );

    final double scaleX = availWidth / canvasSize.width;
    final double scaleY = availHeight / canvasSize.height;
    final double fitScale = math.min(scaleX, scaleY).clamp(minScale, maxScale);

    _scale = fitScale;
    _translation = Offset(
      (viewportSize.width - canvasSize.width * _scale) / 2,
      (viewportSize.height - canvasSize.height * _scale) / 2,
    );
    notifyListeners();
  }

  /// Resets zoom to 100% (1.0), centering the canvas in the viewport if sizes are known.
  void resetZoom({Size? viewportSize, Size? canvasSize}) {
    final Size? vSize = viewportSize ?? this.viewportSize;
    final Size? cSize = canvasSize ?? this.canvasSize;

    _scale = 1.0;
    if (vSize != null &&
        cSize != null &&
        vSize.width > 0 &&
        vSize.height > 0 &&
        cSize.width > 0 &&
        cSize.height > 0) {
      _translation = Offset(
        (vSize.width - cSize.width) / 2,
        (vSize.height - cSize.height) / 2,
      );
    } else {
      _translation = Offset.zero;
    }
    notifyListeners();
  }
}
