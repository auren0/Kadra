import 'package:flutter/widgets.dart';

/// Interactive transformation handle types placed around the selection box.
enum TransformHandle {
  topLeft,
  topCenter,
  topRight,
  centerRight,
  bottomRight,
  bottomCenter,
  bottomLeft,
  centerLeft,
  rotate;

  /// System mouse cursor associated with this handle.
  MouseCursor get cursor {
    switch (this) {
      case TransformHandle.topLeft:
      case TransformHandle.bottomRight:
        return SystemMouseCursors.resizeUpLeftDownRight;
      case TransformHandle.topRight:
      case TransformHandle.bottomLeft:
        return SystemMouseCursors.resizeUpRightDownLeft;
      case TransformHandle.topCenter:
      case TransformHandle.bottomCenter:
        return SystemMouseCursors.resizeUpDown;
      case TransformHandle.centerLeft:
      case TransformHandle.centerRight:
        return SystemMouseCursors.resizeLeftRight;
      case TransformHandle.rotate:
        return SystemMouseCursors.click;
    }
  }

  /// Whether this handle represents one of the 4 outer corners.
  bool get isCorner =>
      this == TransformHandle.topLeft ||
      this == TransformHandle.topRight ||
      this == TransformHandle.bottomRight ||
      this == TransformHandle.bottomLeft;

  /// Whether this handle represents one of the 4 edge midpoints.
  bool get isEdge =>
      this == TransformHandle.topCenter ||
      this == TransformHandle.centerRight ||
      this == TransformHandle.bottomCenter ||
      this == TransformHandle.centerLeft;

  /// Whether this handle is the rotation handle.
  bool get isRotate => this == TransformHandle.rotate;

  /// Returns the position of this handle relative to the bounding [box] in canvas space.
  Offset getPosition(Rect box, {double rotateDistance = 24.0}) {
    switch (this) {
      case TransformHandle.topLeft:
        return box.topLeft;
      case TransformHandle.topCenter:
        return box.topCenter;
      case TransformHandle.topRight:
        return box.topRight;
      case TransformHandle.centerRight:
        return box.centerRight;
      case TransformHandle.bottomRight:
        return box.bottomRight;
      case TransformHandle.bottomCenter:
        return box.bottomCenter;
      case TransformHandle.bottomLeft:
        return box.bottomLeft;
      case TransformHandle.centerLeft:
        return box.centerLeft;
      case TransformHandle.rotate:
        return Offset(box.center.dx, box.top - rotateDistance);
    }
  }
}
