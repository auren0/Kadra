import 'document_op.dart';
import 'engine_node_bounds.dart';

/// Contract representing an active, isolated document session.
///
/// Encapsulates the document state, deterministic reversible operations,
/// undo/redo history stacks, and high-frequency gesture coalescing.
abstract interface class EngineDocumentSession {
  /// Stable project identifier for this document.
  String get id;

  /// Retrieves the serialized JSON snapshot of the current document tree.
  Future<String> getJson();

  /// Applies a reversible mutation to the document using raw JSON string.
  Future<void> applyOp(String opJson);

  /// Applies a typed [DocumentOp] to the document.
  Future<void> applyDocumentOp(DocumentOp op);

  /// Undoes the most recent operation.
  Future<void> undo();

  /// Redoes the most recently undone operation.
  Future<void> redo();

  /// Checks if at least one operation can be undone.
  Future<bool> canUndo();

  /// Checks if at least one operation can be redone.
  Future<bool> canRedo();

  /// Number of operations available on the undo stack.
  Future<int> undoCount();

  /// Number of operations available on the redo stack.
  Future<int> redoCount();

  /// Clears undo and redo history.
  Future<void> clearHistory();

  /// Initiates an interactive gesture session (e.g. pointer drag/rotation).
  Future<void> beginGesture(String label);

  /// Updates in-place preview during an active gesture using raw JSON.
  Future<void> updateGesture(String opJson);

  /// Updates in-place preview during an active gesture using a typed [DocumentOp].
  Future<void> updateGestureOp(DocumentOp op);

  /// Commits the active gesture into a single undo step.
  ///
  /// Returns `true` if an undo record was created, or `false` if suppressed due to zero net delta.
  Future<bool> commitGesture();

  /// Cancels the active gesture, restoring all touched entities to their initial states.
  Future<void> cancelGesture();

  /// Checks whether an interactive gesture is currently in progress.
  Future<bool> isGestureActive();

  /// Hit-tests a 2D point against the active scene, returning the top-most struck node ID.
  Future<String?> hitTest({
    String? sceneId,
    required double x,
    required double y,
    int timestampUs = 0,
  });

  /// Computes world bounds and geometry metadata for all active visual scene nodes.
  Future<List<EngineNodeBounds>> getNodeBounds({
    String? sceneId,
    int timestampUs = 0,
  });

  /// Closes the session and releases native resources.
  Future<void> close();

  /// Whether the session has been closed.
  bool get isClosed;
}
