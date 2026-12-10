import 'document_op.dart';
import 'document_session.dart';

/// Contract for managing Kadra document sessions and operations.
abstract interface class DocumentGateway {
  /// Creates a new document and opens it in an isolated [EngineDocumentSession].
  Future<EngineDocumentSession> createDocument({
    required String id,
    required String title,
    int width = 1080,
    int height = 1080,
  });

  /// Opens an existing document from serialized JSON in an isolated [EngineDocumentSession].
  Future<EngineDocumentSession> openDocument({required String json});

  /// Creates a sample graphic design document session for demo and testing.
  Future<EngineDocumentSession> createSampleDocument({
    required String id,
    required String title,
  });

  /// Applies a typed [DocumentOp] to the provided [session].
  Future<void> applyDocumentOp(EngineDocumentSession session, DocumentOp op);

  /// Undoes the most recent operation on [session].
  Future<void> undo(EngineDocumentSession session);

  /// Redoes the most recently undone operation on [session].
  Future<void> redo(EngineDocumentSession session);

  /// Checks if at least one operation can be undone on [session].
  Future<bool> canUndo(EngineDocumentSession session);

  /// Checks if at least one operation can be redone on [session].
  Future<bool> canRedo(EngineDocumentSession session);

  /// Closes [session] and releases resources.
  Future<void> closeDocument(EngineDocumentSession session);
}
