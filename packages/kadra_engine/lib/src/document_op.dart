import 'dart:convert';

/// Sealed class representing deterministic operations applied to a Kadra document.
sealed class DocumentOp {
  const DocumentOp();

  /// Converts the operation to a JSON-encodable map matching Kadra's Rust schema.
  Map<String, dynamic> toJson();

  /// Serializes the operation to a compact JSON string for FFI transmission.
  String toJsonString() => jsonEncode(toJson());

  /// Renames a scene / page.
  const factory DocumentOp.renameScene({
    required String sceneId,
    required String newName,
    String? oldName,
  }) = RenameSceneOp;

  /// Updates 2D transform of a node.
  const factory DocumentOp.updateTransform({
    required String sceneId,
    required String nodeId,
    required Map<String, dynamic> newTransform,
    required Map<String, dynamic> oldTransform,
  }) = UpdateTransformOp;

  /// Updates opacity of a node.
  const factory DocumentOp.updateOpacity({
    required String sceneId,
    required String nodeId,
    required double newOpacity,
    required double oldOpacity,
  }) = UpdateOpacityOp;

  /// Updates text payload of a text node.
  const factory DocumentOp.updateText({
    required String sceneId,
    required String nodeId,
    required String newText,
    required String oldText,
  }) = UpdateTextOp;

  /// Inserts a new node into a scene.
  const factory DocumentOp.addNode({
    required String sceneId,
    required Map<String, dynamic> node,
    int? index,
  }) = AddNodeOp;

  /// Removes a node from a scene.
  const factory DocumentOp.removeNode({
    required String sceneId,
    required String nodeId,
    int? index,
    Map<String, dynamic>? removedNode,
  }) = RemoveNodeOp;

  /// Updates visibility flag of a node.
  const factory DocumentOp.updateVisibility({
    required String sceneId,
    required String nodeId,
    required bool isVisible,
    bool? oldIsVisible,
  }) = UpdateVisibilityOp;

  /// Updates lock flag of a node.
  const factory DocumentOp.updateLock({
    required String sceneId,
    required String nodeId,
    required bool isLocked,
    bool? oldIsLocked,
  }) = UpdateLockOp;

  /// Updates blend mode of a node.
  const factory DocumentOp.updateBlendMode({
    required String sceneId,
    required String nodeId,
    required String blendMode,
    String? oldBlendMode,
  }) = UpdateBlendModeOp;

  /// Updates display name of a node.
  const factory DocumentOp.updateNodeName({
    required String sceneId,
    required String nodeId,
    required String newName,
    String? oldName,
  }) = UpdateNodeNameOp;

  /// Updates shape geometry, fill, and stroke style of a shape node.
  const factory DocumentOp.updateShapeStyle({
    required String sceneId,
    required String nodeId,
    required Map<String, dynamic> newShape,
    Map<String, dynamic>? oldShape,
  }) = UpdateShapeStyleOp;

  /// Updates typography, alignment, and styling of a text node.
  const factory DocumentOp.updateTextStyle({
    required String sceneId,
    required String nodeId,
    required Map<String, dynamic> newStyle,
    Map<String, dynamic>? oldStyle,
  }) = UpdateTextStyleOp;

  /// Updates media fit mode of an image or video node.
  const factory DocumentOp.updateMediaFit({
    required String sceneId,
    required String nodeId,
    required String newFit,
    String? oldFit,
  }) = UpdateMediaFitOp;

  /// Reorders a node in the scene's hierarchical layer stack.
  const factory DocumentOp.reorderNode({
    required String sceneId,
    required String nodeId,
    required int fromIndex,
    required int toIndex,
    int? toSiblingIndex,
    bool validateParent,
    String? targetParentId,
    bool validateTrack,
    String? targetTrackId,
  }) = ReorderNodeOp;

  /// Registers an asset entry in `project.assets` (idempotent if already registered).
  const factory DocumentOp.registerAsset({
    required Map<String, dynamic> asset,
  }) = RegisterAssetOp;

  /// Inserts a new scene / artboard page into the project.
  const factory DocumentOp.addScene({
    required Map<String, dynamic> scene,
    int? index,
  }) = AddSceneOp;

  /// Duplicates an existing scene with fresh NodeIds and TrackIds.
  const factory DocumentOp.duplicateScene({
    required String sourceSceneId,
    required String newSceneId,
    String? newName,
    int? index,
  }) = DuplicateSceneOp;

  /// Removes a scene / artboard page from the project.
  const factory DocumentOp.removeScene({
    required String sceneId,
    int? index,
    Map<String, dynamic>? removedScene,
  }) = RemoveSceneOp;

  /// Reorders a scene / artboard page in `project.scenes`.
  const factory DocumentOp.reorderScene({
    required String sceneId,
    required int fromIndex,
    required int toIndex,
  }) = ReorderSceneOp;

  /// Groups multiple operations into a single atomic transaction.
  const factory DocumentOp.batch({required List<DocumentOp> operations}) =
      BatchOp;

  /// Custom or raw operation payload.
  const factory DocumentOp.custom({required Map<String, dynamic> rawJson}) =
      CustomDocumentOp;
}

/// Operation renaming a scene.
final class RenameSceneOp extends DocumentOp {
  const RenameSceneOp({
    required this.sceneId,
    required this.newName,
    this.oldName,
  });

  final String sceneId;
  final String newName;
  final String? oldName;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'rename_scene',
    'scene_id': sceneId,
    'new_name': newName,
    if (oldName != null) 'old_name': oldName,
  };
}

/// Operation updating a node's transform.
final class UpdateTransformOp extends DocumentOp {
  const UpdateTransformOp({
    required this.sceneId,
    required this.nodeId,
    required this.newTransform,
    required this.oldTransform,
  });

  final String sceneId;
  final String nodeId;
  final Map<String, dynamic> newTransform;
  final Map<String, dynamic> oldTransform;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'update_transform',
    'scene_id': sceneId,
    'node_id': nodeId,
    'new_transform': newTransform,
    'old_transform': oldTransform,
  };
}

/// Operation updating a node's opacity.
final class UpdateOpacityOp extends DocumentOp {
  const UpdateOpacityOp({
    required this.sceneId,
    required this.nodeId,
    required this.newOpacity,
    required this.oldOpacity,
  });

  final String sceneId;
  final String nodeId;
  final double newOpacity;
  final double oldOpacity;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'update_opacity',
    'scene_id': sceneId,
    'node_id': nodeId,
    'new_opacity': <String, dynamic>{'type': 'static', 'value': newOpacity},
    'old_opacity': <String, dynamic>{'type': 'static', 'value': oldOpacity},
  };
}

/// Operation updating a text node's content.
final class UpdateTextOp extends DocumentOp {
  const UpdateTextOp({
    required this.sceneId,
    required this.nodeId,
    required this.newText,
    required this.oldText,
  });

  final String sceneId;
  final String nodeId;
  final String newText;
  final String oldText;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'update_text',
    'scene_id': sceneId,
    'node_id': nodeId,
    'new_text': newText,
    'old_text': oldText,
  };
}

/// Operation adding a node to a scene.
final class AddNodeOp extends DocumentOp {
  const AddNodeOp({required this.sceneId, required this.node, this.index});

  final String sceneId;
  final Map<String, dynamic> node;
  final int? index;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'add_node',
    'scene_id': sceneId,
    'node': node,
    if (index != null) 'index': index,
  };
}

/// Operation removing a node from a scene.
final class RemoveNodeOp extends DocumentOp {
  const RemoveNodeOp({
    required this.sceneId,
    required this.nodeId,
    this.index,
    this.removedNode,
  });

  final String sceneId;
  final String nodeId;
  final int? index;
  final Map<String, dynamic>? removedNode;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'remove_node',
    'scene_id': sceneId,
    'node_id': nodeId,
    if (index != null) 'index': index,
    if (removedNode != null) 'removed_node': removedNode,
  };
}

/// Operation updating node visibility.
final class UpdateVisibilityOp extends DocumentOp {
  const UpdateVisibilityOp({
    required this.sceneId,
    required this.nodeId,
    required this.isVisible,
    this.oldIsVisible,
  });

  final String sceneId;
  final String nodeId;
  final bool isVisible;
  final bool? oldIsVisible;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'update_visibility',
    'scene_id': sceneId,
    'node_id': nodeId,
    'is_visible': isVisible,
    if (oldIsVisible != null) 'old_is_visible': oldIsVisible,
  };
}

/// Operation updating node lock state.
final class UpdateLockOp extends DocumentOp {
  const UpdateLockOp({
    required this.sceneId,
    required this.nodeId,
    required this.isLocked,
    this.oldIsLocked,
  });

  final String sceneId;
  final String nodeId;
  final bool isLocked;
  final bool? oldIsLocked;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'update_lock',
    'scene_id': sceneId,
    'node_id': nodeId,
    'is_locked': isLocked,
    if (oldIsLocked != null) 'old_is_locked': oldIsLocked,
  };
}

/// Operation updating node blend mode.
final class UpdateBlendModeOp extends DocumentOp {
  const UpdateBlendModeOp({
    required this.sceneId,
    required this.nodeId,
    required this.blendMode,
    this.oldBlendMode,
  });

  final String sceneId;
  final String nodeId;
  final String blendMode;
  final String? oldBlendMode;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'update_blend_mode',
    'scene_id': sceneId,
    'node_id': nodeId,
    'blend_mode': blendMode,
    if (oldBlendMode != null) 'old_blend_mode': oldBlendMode,
  };
}

/// Operation updating node display name.
final class UpdateNodeNameOp extends DocumentOp {
  const UpdateNodeNameOp({
    required this.sceneId,
    required this.nodeId,
    required this.newName,
    this.oldName,
  });

  final String sceneId;
  final String nodeId;
  final String newName;
  final String? oldName;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'update_node_name',
    'scene_id': sceneId,
    'node_id': nodeId,
    'new_name': newName,
    if (oldName != null) 'old_name': oldName,
  };
}

/// Operation updating shape geometry, fill, and stroke.
final class UpdateShapeStyleOp extends DocumentOp {
  const UpdateShapeStyleOp({
    required this.sceneId,
    required this.nodeId,
    required this.newShape,
    this.oldShape,
  });

  final String sceneId;
  final String nodeId;
  final Map<String, dynamic> newShape;
  final Map<String, dynamic>? oldShape;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'update_shape_style',
    'scene_id': sceneId,
    'node_id': nodeId,
    'new_shape': newShape,
    if (oldShape != null) 'old_shape': oldShape,
  };
}

/// Operation updating typography and styling of a text node.
final class UpdateTextStyleOp extends DocumentOp {
  const UpdateTextStyleOp({
    required this.sceneId,
    required this.nodeId,
    required this.newStyle,
    this.oldStyle,
  });

  final String sceneId;
  final String nodeId;
  final Map<String, dynamic> newStyle;
  final Map<String, dynamic>? oldStyle;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'update_text_style',
    'scene_id': sceneId,
    'node_id': nodeId,
    'new_style': newStyle,
    if (oldStyle != null) 'old_style': oldStyle,
  };
}

/// Operation updating media fitting mode.
final class UpdateMediaFitOp extends DocumentOp {
  const UpdateMediaFitOp({
    required this.sceneId,
    required this.nodeId,
    required this.newFit,
    this.oldFit,
  });

  final String sceneId;
  final String nodeId;
  final String newFit;
  final String? oldFit;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'update_media_fit',
    'scene_id': sceneId,
    'node_id': nodeId,
    'new_fit': newFit,
    if (oldFit != null) 'old_fit': oldFit,
  };
}

/// Operation reordering a node in a scene's hierarchical layer stack.
final class ReorderNodeOp extends DocumentOp {
  const ReorderNodeOp({
    required this.sceneId,
    required this.nodeId,
    required this.fromIndex,
    required this.toIndex,
    this.toSiblingIndex,
    this.validateParent = false,
    this.targetParentId,
    this.validateTrack = false,
    this.targetTrackId,
  });

  final String sceneId;
  final String nodeId;
  final int fromIndex;
  final int toIndex;
  final int? toSiblingIndex;
  final bool validateParent;
  final String? targetParentId;
  final bool validateTrack;
  final String? targetTrackId;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'reorder_node',
    'scene_id': sceneId,
    'node_id': nodeId,
    'from_index': fromIndex,
    'to_index': toIndex,
    if (toSiblingIndex != null) 'to_sibling_index': toSiblingIndex,
    if (validateParent) 'validate_parent': true,
    if (validateParent && targetParentId != null)
      'target_parent_id': targetParentId,
    if (validateTrack) 'validate_track': true,
    if (validateTrack && targetTrackId != null)
      'target_track_id': targetTrackId,
  };
}

/// Operation registering an asset entry in `project.assets`.
final class RegisterAssetOp extends DocumentOp {
  const RegisterAssetOp({required this.asset});

  final Map<String, dynamic> asset;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'register_asset',
    'asset': asset,
  };
}

/// Operation inserting a new scene / artboard page into the project.
final class AddSceneOp extends DocumentOp {
  const AddSceneOp({required this.scene, this.index});

  final Map<String, dynamic> scene;
  final int? index;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'add_scene',
    'scene': scene,
    if (index != null) 'index': index,
  };
}

/// Operation duplicating an existing scene with fresh unique NodeIds.
final class DuplicateSceneOp extends DocumentOp {
  const DuplicateSceneOp({
    required this.sourceSceneId,
    required this.newSceneId,
    this.newName,
    this.index,
  });

  final String sourceSceneId;
  final String newSceneId;
  final String? newName;
  final int? index;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'duplicate_scene',
    'source_scene_id': sourceSceneId,
    'new_scene_id': newSceneId,
    if (newName != null) 'new_name': newName,
    if (index != null) 'index': index,
  };
}

/// Operation removing a scene / artboard page from the project.
final class RemoveSceneOp extends DocumentOp {
  const RemoveSceneOp({required this.sceneId, this.index, this.removedScene});

  final String sceneId;
  final int? index;
  final Map<String, dynamic>? removedScene;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'remove_scene',
    'scene_id': sceneId,
    if (index != null) 'index': index,
    if (removedScene != null) 'removed_scene': removedScene,
  };
}

/// Operation reordering a scene / artboard page in `project.scenes`.
final class ReorderSceneOp extends DocumentOp {
  const ReorderSceneOp({
    required this.sceneId,
    required this.fromIndex,
    required this.toIndex,
  });

  final String sceneId;
  final int fromIndex;
  final int toIndex;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'reorder_scene',
    'scene_id': sceneId,
    'from_index': fromIndex,
    'to_index': toIndex,
  };
}

/// Operation grouping multiple operations into an atomic batch.
final class BatchOp extends DocumentOp {
  const BatchOp({required this.operations});

  final List<DocumentOp> operations;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': 'batch',
    'operations': operations.map((DocumentOp op) => op.toJson()).toList(),
  };
}

/// Raw custom operation payload.
final class CustomDocumentOp extends DocumentOp {
  const CustomDocumentOp({required this.rawJson});

  final Map<String, dynamic> rawJson;

  @override
  Map<String, dynamic> toJson() => rawJson;
}
