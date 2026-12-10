import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:kadra_engine/kadra_engine.dart';

/// Alignment guide line drawn across the canvas to visualize a snap match.
class SnapGuideLine {
  const SnapGuideLine({
    required this.isVertical,
    required this.position,
    required this.start,
    required this.end,
  });

  /// Whether this is a vertical alignment guide (constant x coordinate).
  final bool isVertical;

  /// Coordinate on the perpendicular axis (x for vertical, y for horizontal).
  final double position;

  /// Starting point along the guide line.
  final double start;

  /// Ending point along the guide line.
  final double end;
}

/// Output of smart snapping computation containing adjusted delta and active guide lines.
class SnapResult {
  const SnapResult({
    required this.snappedDelta,
    this.activeGuides = const <SnapGuideLine>[],
    this.snappedX = false,
    this.snappedY = false,
  });

  /// Delta offset adjusted to snap to candidate edges/centers.
  final Offset snappedDelta;

  /// Active visual guide lines to draw on canvas overlay.
  final List<SnapGuideLine> activeGuides;

  /// Whether horizontal snapping occurred.
  final bool snappedX;

  /// Whether vertical snapping occurred.
  final bool snappedY;
}

/// Calculates smart snapping alignments against canvas edges and other scene nodes.
class SmartSnappingComputer {
  const SmartSnappingComputer({this.screenThreshold = 7.0});

  /// Snapping activation distance in screen pixels.
  final double screenThreshold;

  /// Computes snapping for a candidate transformed bounding box.
  SnapResult computeSnap({
    required Rect candidateBox,
    required double scale,
    required Size canvasSize,
    required List<EngineNodeBounds> otherNodes,
    bool enabled = true,
  }) {
    if (!enabled || scale <= 0) {
      return SnapResult(snappedDelta: Offset.zero);
    }

    final double thresholdCanvas = screenThreshold / scale;
    final List<SnapGuideLine> guides = <SnapGuideLine>[];

    // Collect X targets: [Canvas left, Canvas center, Canvas right, and each other node's left, center, right]
    final List<_SnapTarget> xTargets = <_SnapTarget>[
      _SnapTarget(position: 0.0, startY: 0.0, endY: canvasSize.height),
      _SnapTarget(
        position: canvasSize.width / 2.0,
        startY: 0.0,
        endY: canvasSize.height,
      ),
      _SnapTarget(
        position: canvasSize.width,
        startY: 0.0,
        endY: canvasSize.height,
      ),
    ];

    final List<_SnapTarget> yTargets = <_SnapTarget>[
      _SnapTarget(position: 0.0, startX: 0.0, endX: canvasSize.width),
      _SnapTarget(
        position: canvasSize.height / 2.0,
        startX: 0.0,
        endX: canvasSize.width,
      ),
      _SnapTarget(
        position: canvasSize.height,
        startX: 0.0,
        endX: canvasSize.width,
      ),
    ];

    for (final EngineNodeBounds node in otherNodes) {
      if (!node.isVisible) continue;

      // X targets from node
      xTargets.add(
        _SnapTarget(
          position: node.aabbX,
          startY: node.aabbY,
          endY: node.aabbBottom,
        ),
      );
      xTargets.add(
        _SnapTarget(
          position: node.centerX,
          startY: node.aabbY,
          endY: node.aabbBottom,
        ),
      );
      xTargets.add(
        _SnapTarget(
          position: node.aabbRight,
          startY: node.aabbY,
          endY: node.aabbBottom,
        ),
      );

      // Y targets from node
      yTargets.add(
        _SnapTarget(
          position: node.aabbY,
          startX: node.aabbX,
          endX: node.aabbRight,
        ),
      );
      yTargets.add(
        _SnapTarget(
          position: node.centerY,
          startX: node.aabbX,
          endX: node.aabbRight,
        ),
      );
      yTargets.add(
        _SnapTarget(
          position: node.aabbBottom,
          startX: node.aabbX,
          endX: node.aabbRight,
        ),
      );
    }

    // Evaluate horizontal (X) snapping: test candidate left, center, right
    final List<double> candidateXPoints = <double>[
      candidateBox.left,
      candidateBox.center.dx,
      candidateBox.right,
    ];

    double bestDeltaX = 0.0;
    double minDiffX = thresholdCanvas;
    _SnapTarget? bestTargetX;
    double? matchedCandX;

    for (final double candX in candidateXPoints) {
      for (final _SnapTarget target in xTargets) {
        final double diff = target.position - candX;
        if (diff.abs() < minDiffX) {
          minDiffX = diff.abs();
          bestDeltaX = diff;
          bestTargetX = target;
          matchedCandX = candX;
        }
      }
    }

    final bool snappedX = bestTargetX != null;
    if (snappedX && matchedCandX != null) {
      final double lineStart = math.min(
        bestTargetX.startY ?? 0.0,
        candidateBox.top,
      );
      final double lineEnd = math.max(
        bestTargetX.endY ?? canvasSize.height,
        candidateBox.bottom,
      );
      guides.add(
        SnapGuideLine(
          isVertical: true,
          position: bestTargetX.position,
          start: lineStart,
          end: lineEnd,
        ),
      );
    }

    // Evaluate vertical (Y) snapping: test candidate top, center, bottom
    final List<double> candidateYPoints = <double>[
      candidateBox.top,
      candidateBox.center.dy,
      candidateBox.bottom,
    ];

    double bestDeltaY = 0.0;
    double minDiffY = thresholdCanvas;
    _SnapTarget? bestTargetY;
    double? matchedCandY;

    for (final double candY in candidateYPoints) {
      for (final _SnapTarget target in yTargets) {
        final double diff = target.position - candY;
        if (diff.abs() < minDiffY) {
          minDiffY = diff.abs();
          bestDeltaY = diff;
          bestTargetY = target;
          matchedCandY = candY;
        }
      }
    }

    final bool snappedY = bestTargetY != null;
    if (snappedY && matchedCandY != null) {
      final double lineStart = math.min(
        bestTargetY.startX ?? 0.0,
        candidateBox.left,
      );
      final double lineEnd = math.max(
        bestTargetY.endX ?? canvasSize.width,
        candidateBox.right,
      );
      guides.add(
        SnapGuideLine(
          isVertical: false,
          position: bestTargetY.position,
          start: lineStart,
          end: lineEnd,
        ),
      );
    }

    return SnapResult(
      snappedDelta: Offset(bestDeltaX, bestDeltaY),
      activeGuides: guides,
      snappedX: snappedX,
      snappedY: snappedY,
    );
  }
}

class _SnapTarget {
  const _SnapTarget({
    required this.position,
    this.startX,
    this.endX,
    this.startY,
    this.endY,
  });

  final double position;
  final double? startX;
  final double? endX;
  final double? startY;
  final double? endY;
}
