/// Pure Dart model representing spatial bounding box, corners, center,
/// and rotation of a scene node in world canvas coordinates.
final class EngineNodeBounds {
  const EngineNodeBounds({
    required this.nodeId,
    this.parentId,
    required this.isVisible,
    required this.isLocked,
    bool? effectiveLocked,
    required this.zIndex,
    required this.aabbX,
    required this.aabbY,
    required this.aabbWidth,
    required this.aabbHeight,
    required this.cornerTlX,
    required this.cornerTlY,
    required this.cornerTrX,
    required this.cornerTrY,
    required this.cornerBrX,
    required this.cornerBrY,
    required this.cornerBlX,
    required this.cornerBlY,
    required this.centerX,
    required this.centerY,
    required this.rotationDeg,
  }) : effectiveLocked = effectiveLocked ?? isLocked;

  /// Identifier of the target scene node.
  final String nodeId;

  /// Optional parent node ID when nested within a group.
  final String? parentId;

  /// Whether the node is visible in the active timeline evaluation.
  final bool isVisible;

  /// Whether the node itself has `is_locked = true`.
  final bool isLocked;

  /// Computed effective lock state accounting for the node and all ancestor groups.
  final bool effectiveLocked;

  /// Whether the node is locked solely via an ancestor group (own `isLocked == false`).
  bool get isLockedByAncestor => effectiveLocked && !isLocked;

  /// Layer sorting order index.
  final int zIndex;

  /// Left position of axis-aligned bounding box.
  final double aabbX;

  /// Top position of axis-aligned bounding box.
  final double aabbY;

  /// Width of axis-aligned bounding box.
  final double aabbWidth;

  /// Height of axis-aligned bounding box.
  final double aabbHeight;

  /// Right position of axis-aligned bounding box.
  double get aabbRight => aabbX + aabbWidth;

  /// Bottom position of axis-aligned bounding box.
  double get aabbBottom => aabbY + aabbHeight;

  /// Four transformed corner coordinates in world space.
  final double cornerTlX;
  final double cornerTlY;
  final double cornerTrX;
  final double cornerTrY;
  final double cornerBrX;
  final double cornerBrY;
  final double cornerBlX;
  final double cornerBlY;

  /// Geometric center in world canvas coordinates.
  final double centerX;
  final double centerY;

  /// Net rotation angle in degrees.
  final double rotationDeg;

  /// Checks if an axis-aligned box (e.g. marquee) intersects this node's bounding box.
  bool intersectsAabb({
    required double left,
    required double top,
    required double right,
    required double bottom,
  }) {
    return aabbX <= right &&
        aabbRight >= left &&
        aabbY <= bottom &&
        aabbBottom >= top;
  }

  /// Checks if an axis-aligned box completely encloses this node's bounding box.
  bool isEnclosedBy({
    required double left,
    required double top,
    required double right,
    required double bottom,
  }) {
    return aabbX >= left &&
        aabbRight <= right &&
        aabbY >= top &&
        aabbBottom <= bottom;
  }
}
