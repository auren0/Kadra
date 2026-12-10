import 'dart:async';

import 'package:flutter/foundation.dart';

/// Asynchronous supplier returning the current serialized project JSON.
typedef ProjectJsonSupplier = Future<String> Function();

/// Asynchronous persister saving the serialized project JSON.
typedef ProjectJsonPersister = Future<void> Function(String json);

/// Coordinates non-blocking, debounced autosave and explicit flush-on-close
/// for an active editor session.
///
/// Guarantees:
/// - Serializes writes so concurrent saves never overlap.
/// - Coalesces rapid mutations during the debounce window and while a save is in flight.
/// - Never swallows write errors: surfaces [lastError] and keeps [isDirty] true.
final class ProjectAutoSaver extends ChangeNotifier {
  ProjectAutoSaver({
    required this.supplyJson,
    required this.persistJson,
    required this.isPersistent,
    this.debounceDuration = const Duration(milliseconds: 600),
  });

  final ProjectJsonSupplier supplyJson;
  final ProjectJsonPersister persistJson;
  final bool isPersistent;
  final Duration debounceDuration;

  Timer? _debounceTimer;
  Future<bool>? _inFlightSave;
  int _mutationSeq = 0;
  bool _isDirty = false;
  bool _isSaving = false;
  String? _lastError;
  DateTime? _lastSavedAt;
  bool _disposed = false;

  /// True when local edits have not yet been persisted.
  bool get isDirty => _isDirty;

  /// True while a save operation is actively running.
  bool get isSaving => _isSaving;

  /// Error message from the most recent failed save attempt, or `null`.
  String? get lastError => _lastError;

  /// Timestamp of the last successful save, or `null` if not yet saved.
  DateTime? get lastSavedAt => _lastSavedAt;

  /// Marks the document dirty and schedules a debounced background save.
  void markDirty() {
    if (_disposed) return;
    _mutationSeq += 1;
    _isDirty = true;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      if (!_disposed && _isDirty) {
        unawaited(_runSaveLoop());
      }
    });
    _safeNotify();
  }

  /// Cancels any pending debounce timer and flushes unsaved changes immediately.
  ///
  /// Returns `true` if all changes are saved cleanly (or nothing was dirty),
  /// and `false` if the save failed (with [lastError] populated).
  Future<bool> flush() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (_disposed) {
      return !_isDirty && _lastError == null;
    }
    if (!_isDirty && _inFlightSave == null) {
      return _lastError == null;
    }
    return _runSaveLoop();
  }

  /// Retries saving immediately after an error.
  Future<bool> retry() {
    if (!_disposed && _lastError != null) {
      _isDirty = true;
    }
    return flush();
  }

  Future<bool> _runSaveLoop() async {
    if (_inFlightSave != null) {
      final bool firstResult = await _inFlightSave!;
      if (_disposed || !_isDirty || !firstResult) {
        return firstResult;
      }
    }

    final Completer<bool> completer = Completer<bool>();
    _inFlightSave = completer.future;

    bool succeeded = true;
    try {
      while (_isDirty && !_disposed) {
        final int targetSeq = _mutationSeq;
        _isSaving = true;
        _safeNotify();

        try {
          final String json = await supplyJson();
          await persistJson(json);
          _lastError = null;
          _lastSavedAt = DateTime.now();
          if (_mutationSeq == targetSeq) {
            _isDirty = false;
          }
        } catch (e) {
          _lastError = e.toString();
          succeeded = false;
          break;
        }
      }
    } finally {
      _isSaving = false;
      _inFlightSave = null;
      _safeNotify();
      if (!completer.isCompleted) {
        completer.complete(succeeded);
      }
    }

    return completer.future;
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    super.dispose();
  }
}
