import 'package:flutter/foundation.dart';

/// Manages interactive selection state for graphic nodes on the active canvas scene.
///
/// Tracks selected node IDs and the primary selection without mutating the serialized
/// project document.
class CanvasSelectionModel extends ChangeNotifier {
  CanvasSelectionModel({Set<String>? initialSelection})
    : _selectedNodeIds = initialSelection != null
          ? Set<String>.from(initialSelection)
          : <String>{},
      _primarySelection = initialSelection?.isNotEmpty == true
          ? initialSelection!.last
          : null;

  final Set<String> _selectedNodeIds;
  String? _primarySelection;

  /// Unmodifiable set of currently selected node IDs.
  Set<String> get selectedNodeIds => Set<String>.unmodifiable(_selectedNodeIds);

  /// Primary or most recently selected node ID.
  String? get primarySelection => _primarySelection;

  /// Whether at least one node is selected.
  bool get hasSelection => _selectedNodeIds.isNotEmpty;

  /// Total count of selected nodes.
  int get selectionCount => _selectedNodeIds.length;

  /// Whether only a single node is selected.
  bool get isSingleSelection => _selectedNodeIds.length == 1;

  /// Whether multiple nodes are selected.
  bool get isMultiSelection => _selectedNodeIds.length > 1;

  /// Checks if a node is currently selected.
  bool isSelected(String nodeId) => _selectedNodeIds.contains(nodeId);

  /// Selects a single node, replacing any prior selection.
  void selectSingle(String nodeId) {
    if (_selectedNodeIds.length == 1 &&
        _selectedNodeIds.first == nodeId &&
        _primarySelection == nodeId) {
      return;
    }
    _selectedNodeIds.clear();
    _selectedNodeIds.add(nodeId);
    _primarySelection = nodeId;
    notifyListeners();
  }

  /// Toggles selection of a node (e.g. for Shift+Click).
  void toggleSelection(String nodeId) {
    if (_selectedNodeIds.contains(nodeId)) {
      _selectedNodeIds.remove(nodeId);
      if (_primarySelection == nodeId) {
        _primarySelection = _selectedNodeIds.isNotEmpty
            ? _selectedNodeIds.last
            : null;
      }
    } else {
      _selectedNodeIds.add(nodeId);
      _primarySelection = nodeId;
    }
    notifyListeners();
  }

  /// Selects multiple nodes (e.g. from marquee selection or batch select).
  void selectMultiple(Iterable<String> nodeIds, {bool additive = false}) {
    if (!additive) {
      _selectedNodeIds.clear();
    }
    for (final String id in nodeIds) {
      _selectedNodeIds.add(id);
    }
    _primarySelection = _selectedNodeIds.isNotEmpty
        ? _selectedNodeIds.last
        : null;
    notifyListeners();
  }

  /// Clears all selection.
  void clearSelection() {
    if (_selectedNodeIds.isEmpty && _primarySelection == null) return;
    _selectedNodeIds.clear();
    _primarySelection = null;
    notifyListeners();
  }
}
