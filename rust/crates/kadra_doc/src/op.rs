//! Deterministic, atomic, and reversible document operations.

use crate::anim::Animatable;
use crate::asset::AssetEntry;
use crate::id::{AssetId, NodeId, SceneId, TrackId};
use crate::node::{BlendMode, MediaFit, NodeKind, SceneNode, ShapeNode, TextNode};
use crate::project::Project;
use crate::scene::Scene;
use crate::track::Track;
use crate::transform::Transform2D;
use crate::validation::{Validate, ValidationError};
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, HashSet};
use std::fmt;

/// Errors emitted when an operation cannot be applied to a document.
#[derive(Debug, Clone, PartialEq)]
pub enum OpError {
    /// Target scene was not found in the project.
    SceneNotFound(SceneId),
    /// Target node was not found in the scene.
    NodeNotFound(NodeId),
    /// Target track was not found in the scene.
    TrackNotFound(TrackId),
    /// A node with this ID already exists in the scene.
    NodeAlreadyExists(NodeId),
    /// A scene with this ID already exists in the project.
    SceneAlreadyExists(SceneId),
    /// A track with this ID already exists in the scene.
    TrackAlreadyExists(TrackId),
    /// Specified index is out of bounds for the collection.
    IndexOutOfBounds {
        /// Attempted index.
        index: usize,
        /// Maximum allowed index (length of collection).
        max: usize,
    },
    /// Node is not of the expected payload type (e.g. attempting to set text on a ShapeNode).
    InvalidNodeType {
        /// Expected node kind.
        expected: &'static str,
        /// Actual node kind found.
        found: &'static str,
    },
    /// An operation would result in a dangling reference.
    DanglingReference {
        /// ID that was referenced but missing.
        reference_id: String,
        /// Type of missing entity.
        entity_type: &'static str,
    },
    /// Setting a parent creates an invalid cyclic ancestor graph.
    CyclicHierarchy(String),
    /// Operation payload failed internal validation (e.g. NaN in transform).
    ValidationFailed(ValidationError),
    /// A transaction failed mid-way and all previously applied operations were rolled back.
    TransactionFailed {
        /// Zero-based index of the failed operation within the batch.
        failed_index: usize,
        /// Root cause of the failure.
        cause: Box<OpError>,
    },
    /// Structural constraint violation (e.g. deleting a parent node while children depend on it).
    ConstraintViolation(String),
    /// Operation attempted while an interactive gesture is already in progress.
    GestureInProgress,
    /// Gesture operation attempted when no gesture is currently active.
    NoActiveGesture,
    /// Undo stack is empty.
    NothingToUndo,
    /// Redo stack is empty.
    NothingToRedo,
}

impl fmt::Display for OpError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::SceneNotFound(id) => write!(f, "Scene '{}' not found", id),
            Self::NodeNotFound(id) => write!(f, "Node '{}' not found", id),
            Self::TrackNotFound(id) => write!(f, "Track '{}' not found", id),
            Self::NodeAlreadyExists(id) => write!(f, "Node '{}' already exists", id),
            Self::SceneAlreadyExists(id) => write!(f, "Scene '{}' already exists", id),
            Self::TrackAlreadyExists(id) => write!(f, "Track '{}' already exists", id),
            Self::IndexOutOfBounds { index, max } => {
                write!(f, "Index {} out of bounds (max allowed: {})", index, max)
            }
            Self::InvalidNodeType { expected, found } => {
                write!(
                    f,
                    "Invalid node type: expected {}, found {}",
                    expected, found
                )
            }
            Self::DanglingReference {
                reference_id,
                entity_type,
            } => {
                write!(
                    f,
                    "Dangling reference to {} '{}'",
                    entity_type, reference_id
                )
            }
            Self::CyclicHierarchy(id) => {
                write!(f, "Cyclic parent-child hierarchy detected at node '{}'", id)
            }
            Self::ValidationFailed(err) => write!(f, "Operation validation failed: {}", err),
            Self::TransactionFailed {
                failed_index,
                cause,
            } => {
                write!(
                    f,
                    "Transaction rolled back at operation [{}]: {}",
                    failed_index, cause
                )
            }
            Self::ConstraintViolation(desc) => write!(f, "Constraint violation: {}", desc),
            Self::GestureInProgress => write!(
                f,
                "Cannot perform operation: a gesture is currently in progress"
            ),
            Self::NoActiveGesture => write!(f, "No active gesture in progress"),
            Self::NothingToUndo => write!(f, "Nothing to undo"),
            Self::NothingToRedo => write!(f, "Nothing to redo"),
        }
    }
}

impl std::error::Error for OpError {}

/// A serializable, deterministic, atomic mutation of the document model.
///
/// Every `DocumentOp` contains sufficient information to execute on a [`Project`]
/// and return an exact inverse operation. Applying the inverse restores the exact
/// prior state, enabling $O(1)$ memory undo/redo without document cloning.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum DocumentOp {
    /// Inserts a new node into a scene.
    AddNode {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Node to insert.
        node: SceneNode,
        /// Optional insertion index (appends to end if None or exceeding length).
        index: Option<usize>,
    },
    /// Removes a node from a scene.
    RemoveNode {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Identifier of node to remove.
        node_id: NodeId,
        /// Captured insertion index for precise undo re-insertion.
        index: Option<usize>,
        /// Captured node payload for precise undo restoration.
        removed_node: Option<Box<SceneNode>>,
    },
    /// In-place update of a node's 2D transform.
    UpdateTransform {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New spatial transform.
        new_transform: Transform2D,
        /// Prior spatial transform for undo.
        old_transform: Option<Transform2D>,
    },
    /// In-place update of a node's opacity.
    UpdateOpacity {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New opacity value or keyframes.
        new_opacity: Animatable<f64>,
        /// Prior opacity for undo.
        old_opacity: Option<Animatable<f64>>,
    },
    /// In-place update of the text content of a TextNode.
    UpdateText {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New text string.
        new_text: String,
        /// Prior text string for undo.
        old_text: Option<String>,
    },
    /// Reorders a node deterministically within its hierarchical sibling scope
    /// (same `parent_id` and `track_id`), keeping `scene.nodes`, `node.z_index`,
    /// and `GroupNode.children_ids` fully synchronized and reversible.
    ReorderNode {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// Source index in `scene.nodes` (used for legacy calls and exact Undo/Redo restoration).
        from_index: usize,
        /// Destination index in `scene.nodes` (used for legacy calls and exact Undo/Redo restoration).
        to_index: usize,
        /// Optional target index within the node's own sibling scope (0 = bottom-most sibling).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        to_sibling_index: Option<usize>,
        /// When true, validates that `node.parent_id == target_parent_id` (rejects cross-group drops).
        #[serde(default, skip_serializing_if = "std::ops::Not::not")]
        validate_parent: bool,
        /// Expected parent ID when `validate_parent` is true (`None` = root).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        target_parent_id: Option<NodeId>,
        /// When true, validates that `node.track_id == target_track_id` (rejects cross-track drops).
        #[serde(default, skip_serializing_if = "std::ops::Not::not")]
        validate_track: bool,
        /// Expected track ID when `validate_track` is true (`None` = no track).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        target_track_id: Option<TrackId>,
        /// Explicit `z_index` to assign on apply (populated on inverse ops for exact Undo/Redo).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        new_z_index: Option<i32>,
        /// Captured prior `z_index` before apply.
        #[serde(default, skip_serializing_if = "Option::is_none")]
        old_z_index: Option<i32>,
        /// Explicit parent `GroupNode.children_ids` to restore on Undo/Redo.
        #[serde(default, skip_serializing_if = "Option::is_none")]
        new_children_ids: Option<Vec<NodeId>>,
    },
    /// Inserts a new timeline track into a scene.
    AddTrack {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Track to insert.
        track: Track,
        /// Optional insertion index.
        index: Option<usize>,
    },
    /// Removes a timeline track from a scene.
    RemoveTrack {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target track identifier.
        track_id: TrackId,
        /// Captured index for undo re-insertion.
        index: Option<usize>,
        /// Captured track for undo restoration.
        removed_track: Option<Box<Track>>,
    },
    /// Renames a scene.
    RenameScene {
        /// Target scene identifier.
        scene_id: SceneId,
        /// New name for the scene.
        new_name: String,
        /// Prior name for undo.
        old_name: Option<String>,
    },
    /// Changes or clears the parent group of a node.
    SetParentNode {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New parent node identifier (None for unparenting).
        new_parent_id: Option<NodeId>,
        /// Prior parent node identifier for undo.
        old_parent_id: Option<Option<NodeId>>,
    },
    /// In-place update of a node's visibility flag.
    UpdateVisibility {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New visibility state.
        is_visible: bool,
        /// Prior visibility state for undo.
        old_is_visible: Option<bool>,
    },
    /// In-place update of a node's lock flag.
    UpdateLock {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New lock state.
        is_locked: bool,
        /// Prior lock state for undo.
        old_is_locked: Option<bool>,
    },
    /// In-place update of a node's blend mode.
    UpdateBlendMode {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New blend mode.
        blend_mode: BlendMode,
        /// Prior blend mode for undo.
        old_blend_mode: Option<BlendMode>,
    },
    /// In-place update of a node's display name.
    UpdateNodeName {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New display name.
        new_name: String,
        /// Prior display name for undo.
        old_name: Option<String>,
    },
    /// In-place update of a ShapeNode's geometry, fill, and stroke styling.
    UpdateShapeStyle {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New shape styling payload.
        new_shape: ShapeNode,
        /// Prior shape styling for undo.
        old_shape: Option<ShapeNode>,
    },
    /// In-place update of a TextNode's typography, styling, and alignment.
    UpdateTextStyle {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New text styling payload.
        new_style: TextNode,
        /// Prior text styling for undo.
        old_style: Option<TextNode>,
    },
    /// In-place update of an ImageNode or VideoNode's MediaFit mode.
    UpdateMediaFit {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// New media fitting mode.
        new_fit: MediaFit,
        /// Prior media fitting mode for undo.
        old_fit: Option<MediaFit>,
    },
    /// Registers an imported asset entry in `project.assets` (idempotent if already present).
    RegisterAsset {
        /// Asset entry to register.
        asset: AssetEntry,
    },
    /// Unregisters an unreferenced asset entry from `project.assets`.
    UnregisterAsset {
        /// Identifier of the asset to remove.
        asset_id: AssetId,
        /// Captured removed asset entry for undo restoration.
        removed_asset: Option<AssetEntry>,
    },
    /// Inserts a new scene / artboard page into the project.
    AddScene {
        /// Scene payload to insert.
        scene: Scene,
        /// Optional insertion index (appends to end if None).
        index: Option<usize>,
    },
    /// Duplicates an existing scene with fresh unique NodeIds and TrackIds.
    DuplicateScene {
        /// Source scene identifier.
        source_scene_id: SceneId,
        /// Identifier for the newly created scene.
        new_scene_id: SceneId,
        /// Optional display name for the duplicated scene.
        new_name: Option<String>,
        /// Optional insertion index (defaults to immediately after source scene).
        index: Option<usize>,
    },
    /// Removes a scene / artboard page from the project (cannot remove the last remaining scene).
    RemoveScene {
        /// Identifier of the scene to remove.
        scene_id: SceneId,
        /// Captured insertion index for precise undo restoration.
        index: Option<usize>,
        /// Captured scene payload for precise undo restoration.
        removed_scene: Option<Box<Scene>>,
    },
    /// Reorders a scene / artboard page within `project.scenes`.
    ReorderScene {
        /// Identifier of the scene to move.
        scene_id: SceneId,
        /// Prior index in `project.scenes`.
        from_index: usize,
        /// Target index in `project.scenes`.
        to_index: usize,
    },
    /// Atomic transaction executing multiple operations sequentially.
    ///
    /// If any operation within the batch fails, all prior operations are
    /// rolled back in reverse order, leaving the document completely unmodified.
    Batch {
        /// Ordered sequence of operations to apply.
        operations: Vec<DocumentOp>,
    },
}

impl DocumentOp {
    /// Convenience constructor for legacy index-based node reordering.
    pub fn reorder_node(
        scene_id: SceneId,
        node_id: NodeId,
        from_index: usize,
        to_index: usize,
    ) -> Self {
        Self::ReorderNode {
            scene_id,
            node_id,
            from_index,
            to_index,
            to_sibling_index: None,
            validate_parent: false,
            target_parent_id: None,
            validate_track: false,
            target_track_id: None,
            new_z_index: None,
            old_z_index: None,
            new_children_ids: None,
        }
    }

    /// Convenience constructor for sibling-scoped hierarchical layer reordering
    /// with optional parent and track boundary validation.
    pub fn reorder_node_in_scope(
        scene_id: SceneId,
        node_id: NodeId,
        to_sibling_index: usize,
        target_parent_id: Option<Option<NodeId>>,
        target_track_id: Option<Option<TrackId>>,
    ) -> Self {
        let (validate_parent, exp_parent) = match target_parent_id {
            Some(p) => (true, p),
            None => (false, None),
        };
        let (validate_track, exp_track) = match target_track_id {
            Some(t) => (true, t),
            None => (false, None),
        };
        Self::ReorderNode {
            scene_id,
            node_id,
            from_index: 0,
            to_index: 0,
            to_sibling_index: Some(to_sibling_index),
            validate_parent,
            target_parent_id: exp_parent,
            validate_track,
            target_track_id: exp_track,
            new_z_index: None,
            old_z_index: None,
            new_children_ids: None,
        }
    }

    /// Applies this operation to the project, returning its exact inverse operation.
    ///
    /// Guarantees atomicity: if an error occurs, the project is left in its exact prior state.
    pub fn apply_to_project(&self, project: &mut Project) -> Result<DocumentOp, OpError> {
        match self {
            Self::AddNode {
                scene_id,
                node,
                index,
            } => {
                // Validate node integrity (finite numbers, valid ranges)
                if let Err(e) = node.validate() {
                    return Err(OpError::ValidationFailed(e));
                }

                // Check asset references if present before borrowing scene mutably
                match &node.kind {
                    NodeKind::Image(img)
                        if !project.assets.iter().any(|a| a.id == img.asset_id) =>
                    {
                        return Err(OpError::DanglingReference {
                            reference_id: img.asset_id.0.clone(),
                            entity_type: "AssetEntry",
                        });
                    }
                    NodeKind::Video(vid)
                        if !project.assets.iter().any(|a| a.id == vid.asset_id) =>
                    {
                        return Err(OpError::DanglingReference {
                            reference_id: vid.asset_id.0.clone(),
                            entity_type: "AssetEntry",
                        });
                    }
                    NodeKind::Audio(aud)
                        if !project.assets.iter().any(|a| a.id == aud.asset_id) =>
                    {
                        return Err(OpError::DanglingReference {
                            reference_id: aud.asset_id.0.clone(),
                            entity_type: "AssetEntry",
                        });
                    }
                    _ => {}
                }

                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                // Check for duplicate node ID
                if scene.find_node(&node.id).is_some() {
                    return Err(OpError::NodeAlreadyExists(node.id.clone()));
                }

                // Check track reference if present
                if let Some(track_id) = &node.track_id {
                    if scene.find_track(track_id).is_none() {
                        return Err(OpError::DanglingReference {
                            reference_id: track_id.0.clone(),
                            entity_type: "Track",
                        });
                    }
                }

                // Check parent reference if present
                if let Some(parent_id) = &node.parent_id {
                    if parent_id == &node.id {
                        return Err(OpError::CyclicHierarchy(node.id.0.clone()));
                    }
                    if scene.find_node(parent_id).is_none() {
                        return Err(OpError::DanglingReference {
                            reference_id: parent_id.0.clone(),
                            entity_type: "SceneNode (parent)",
                        });
                    }
                }

                let insert_idx = index.unwrap_or(scene.nodes.len()).min(scene.nodes.len());
                let node_id = node.id.clone();
                let node_clone = node.clone();
                scene.nodes.insert(insert_idx, node_clone);

                // Inverse is RemoveNode with captured index and payload
                Ok(DocumentOp::RemoveNode {
                    scene_id: scene_id.clone(),
                    node_id,
                    index: Some(insert_idx),
                    removed_node: Some(Box::new(node.clone())),
                })
            }

            Self::RemoveNode {
                scene_id,
                node_id,
                index: _,
                removed_node: _,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node_idx = scene
                    .find_node_index(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                // Check if any other node has this node as parent
                if scene
                    .nodes
                    .iter()
                    .any(|n| n.parent_id.as_ref() == Some(node_id))
                {
                    return Err(OpError::ConstraintViolation(format!(
                        "Cannot remove node '{}': other nodes reference it as parent",
                        node_id
                    )));
                }

                let removed = scene.nodes.remove(node_idx);

                // Inverse is AddNode restoring node to its exact previous index
                Ok(DocumentOp::AddNode {
                    scene_id: scene_id.clone(),
                    node: removed,
                    index: Some(node_idx),
                })
            }

            Self::UpdateTransform {
                scene_id,
                node_id,
                new_transform,
                old_transform: _,
            } => {
                if let Err(e) = new_transform.validate() {
                    return Err(OpError::ValidationFailed(e));
                }

                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node = scene
                    .find_node_mut(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                let prev_transform = std::mem::replace(&mut node.transform, new_transform.clone());

                Ok(DocumentOp::UpdateTransform {
                    scene_id: scene_id.clone(),
                    node_id: node_id.clone(),
                    new_transform: prev_transform,
                    old_transform: Some(new_transform.clone()),
                })
            }

            Self::UpdateOpacity {
                scene_id,
                node_id,
                new_opacity,
                old_opacity: _,
            } => {
                // Validate opacity finite
                match new_opacity {
                    Animatable::Static { value } => {
                        if !value.is_finite() {
                            return Err(OpError::ValidationFailed(
                                ValidationError::NonFiniteNumber {
                                    field: "opacity".to_string(),
                                },
                            ));
                        }
                    }
                    Animatable::Keyframed { keyframes } => {
                        for (idx, kf) in keyframes.iter().enumerate() {
                            if !kf.value.is_finite() {
                                return Err(OpError::ValidationFailed(
                                    ValidationError::NonFiniteNumber {
                                        field: format!("opacity[{}].value", idx),
                                    },
                                ));
                            }
                        }
                    }
                }

                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node = scene
                    .find_node_mut(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                let prev_opacity = std::mem::replace(&mut node.opacity, new_opacity.clone());

                Ok(DocumentOp::UpdateOpacity {
                    scene_id: scene_id.clone(),
                    node_id: node_id.clone(),
                    new_opacity: prev_opacity,
                    old_opacity: Some(new_opacity.clone()),
                })
            }

            Self::UpdateText {
                scene_id,
                node_id,
                new_text,
                old_text: _,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node = scene
                    .find_node_mut(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                if let NodeKind::Text(ref mut text_node) = node.kind {
                    let prev_text = std::mem::replace(&mut text_node.text, new_text.clone());
                    Ok(DocumentOp::UpdateText {
                        scene_id: scene_id.clone(),
                        node_id: node_id.clone(),
                        new_text: prev_text,
                        old_text: Some(new_text.clone()),
                    })
                } else {
                    Err(OpError::InvalidNodeType {
                        expected: "Text",
                        found: node.kind.type_name(),
                    })
                }
            }

            Self::ReorderNode {
                scene_id,
                node_id,
                from_index,
                to_index,
                to_sibling_index,
                validate_parent,
                target_parent_id,
                validate_track,
                target_track_id,
                new_z_index,
                old_z_index: _,
                new_children_ids,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                if scene.nodes.is_empty() {
                    return Err(OpError::NodeNotFound(node_id.clone()));
                }

                // Exact Undo/Redo restoration branch when explicit `new_z_index` is carried
                if let Some(target_z) = new_z_index {
                    let max_idx = scene.nodes.len().saturating_sub(1);
                    if *to_index > max_idx {
                        return Err(OpError::IndexOutOfBounds {
                            index: *to_index,
                            max: max_idx,
                        });
                    }

                    let actual_from = scene
                        .find_node_index(node_id)
                        .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                    let prev_z = scene.nodes[actual_from].z_index;
                    let parent_id = scene.nodes[actual_from].parent_id.clone();

                    let prev_children_ids = parent_id.as_ref().and_then(|pid| {
                        scene.find_node(pid).and_then(|p| {
                            if let NodeKind::Group(ref grp) = p.kind {
                                Some(grp.children_ids.clone())
                            } else {
                                None
                            }
                        })
                    });

                    let mut moved = scene.nodes.remove(actual_from);
                    moved.z_index = *target_z;
                    scene.nodes.insert(*to_index, moved);

                    if let (Some(pid), Some(restored_children)) = (&parent_id, new_children_ids) {
                        if let Some(parent_node) = scene.find_node_mut(pid) {
                            if let NodeKind::Group(ref mut grp) = parent_node.kind {
                                grp.children_ids = restored_children.clone();
                            }
                        }
                    }

                    return Ok(DocumentOp::ReorderNode {
                        scene_id: scene_id.clone(),
                        node_id: node_id.clone(),
                        from_index: *to_index,
                        to_index: actual_from,
                        to_sibling_index: None,
                        validate_parent: false,
                        target_parent_id: None,
                        validate_track: false,
                        target_track_id: None,
                        new_z_index: Some(prev_z),
                        old_z_index: Some(*target_z),
                        new_children_ids: prev_children_ids,
                    });
                }

                // Forward reorder branch
                let actual_from = scene
                    .find_node_index(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                let node_parent_id = scene.nodes[actual_from].parent_id.clone();
                let node_track_id = scene.nodes[actual_from].track_id.clone();
                let prev_z = scene.nodes[actual_from].z_index;

                // Explicit parent scope guard (forbids cross-group drops)
                if *validate_parent && &node_parent_id != target_parent_id {
                    return Err(OpError::ConstraintViolation(
                        "Cannot reorder node across different parent groups".to_string(),
                    ));
                }

                // Explicit track scope guard (forbids cross-track drops)
                if *validate_track && &node_track_id != target_track_id {
                    return Err(OpError::ConstraintViolation(
                        "Cannot reorder node across different tracks".to_string(),
                    ));
                }

                // Compute canonical bottom-to-top sibling indices within this node's container scope
                let siblings = if let Some(ref pid) = node_parent_id {
                    scene.ordered_children_indices(pid)
                } else {
                    scene.ordered_root_indices_for_track(node_track_id.as_ref())
                };

                let from_sib_pos = siblings
                    .iter()
                    .position(|&idx| idx == actual_from)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                let to_sib_pos = if let Some(target_sib) = to_sibling_index {
                    if *target_sib >= siblings.len() {
                        return Err(OpError::IndexOutOfBounds {
                            index: *target_sib,
                            max: siblings.len().saturating_sub(1),
                        });
                    }
                    *target_sib
                } else {
                    let max_idx = scene.nodes.len().saturating_sub(1);
                    if *from_index > max_idx {
                        return Err(OpError::IndexOutOfBounds {
                            index: *from_index,
                            max: max_idx,
                        });
                    }
                    if *to_index > max_idx {
                        return Err(OpError::IndexOutOfBounds {
                            index: *to_index,
                            max: max_idx,
                        });
                    }

                    // Reject cross-parent or cross-track drops in legacy index mode
                    let target_node = &scene.nodes[*to_index];
                    if target_node.parent_id != node_parent_id {
                        return Err(OpError::ConstraintViolation(
                            "Cannot reorder node across different parent groups".to_string(),
                        ));
                    }
                    if node_parent_id.is_none() && target_node.track_id != node_track_id {
                        return Err(OpError::ConstraintViolation(
                            "Cannot reorder node across different tracks".to_string(),
                        ));
                    }

                    let target_id = target_node.id.clone();
                    siblings
                        .iter()
                        .position(|&idx| scene.nodes[idx].id == target_id)
                        .ok_or_else(|| {
                            OpError::ConstraintViolation(
                                "Target index is not within the node's sibling scope".to_string(),
                            )
                        })?
                };

                // Pure no-op: do not mutate anything
                if from_sib_pos == to_sib_pos {
                    return Ok(DocumentOp::ReorderNode {
                        scene_id: scene_id.clone(),
                        node_id: node_id.clone(),
                        from_index: actual_from,
                        to_index: actual_from,
                        to_sibling_index: None,
                        validate_parent: false,
                        target_parent_id: None,
                        validate_track: false,
                        target_track_id: None,
                        new_z_index: Some(prev_z),
                        old_z_index: Some(prev_z),
                        new_children_ids: None,
                    });
                }

                // Construct target sibling ID sequence (deduplicated, preserving all siblings)
                let mut sibling_ids: Vec<NodeId> = siblings
                    .iter()
                    .map(|&idx| scene.nodes[idx].id.clone())
                    .collect();
                let moved_id = sibling_ids.remove(from_sib_pos);
                sibling_ids.insert(to_sib_pos, moved_id);

                let prev_sib_id = if to_sib_pos > 0 {
                    Some(sibling_ids[to_sib_pos - 1].clone())
                } else {
                    None
                };
                let next_sib_id = if to_sib_pos + 1 < sibling_ids.len() {
                    Some(sibling_ids[to_sib_pos + 1].clone())
                } else {
                    None
                };

                let prev_sib_z = prev_sib_id
                    .as_ref()
                    .and_then(|id| scene.find_node(id))
                    .map(|n| n.z_index);
                let next_sib_z = next_sib_id
                    .as_ref()
                    .and_then(|id| scene.find_node(id))
                    .map(|n| n.z_index);

                // Compute deterministic z_index satisfying prev_sib < moved < next_sib
                let computed_z = match (prev_sib_z, next_sib_z) {
                    (Some(pz), Some(nz)) => {
                        if pz == nz {
                            pz
                        } else if prev_z > pz && prev_z < nz {
                            prev_z
                        } else if nz.saturating_sub(pz) >= 2 {
                            pz + (nz - pz) / 2
                        } else {
                            pz
                        }
                    }
                    (None, Some(nz)) => prev_z.min(nz),
                    (Some(pz), None) => prev_z.max(pz),
                    (None, None) => prev_z,
                };

                // Capture prior GroupNode.children_ids for exact Undo
                let prev_children_ids = node_parent_id.as_ref().and_then(|pid| {
                    scene.find_node(pid).and_then(|p| {
                        if let NodeKind::Group(ref grp) = p.kind {
                            Some(grp.children_ids.clone())
                        } else {
                            None
                        }
                    })
                });

                // Move node in scene.nodes to maintain tie-breaker order immediately after prev (or before next)
                let mut moved = scene.nodes.remove(actual_from);
                moved.z_index = computed_z;

                let final_to_index = if let Some(ref pid) = prev_sib_id {
                    scene.find_node_index(pid).map(|i| i + 1).unwrap_or(0)
                } else if let Some(ref nid) = next_sib_id {
                    scene.find_node_index(nid).unwrap_or(0)
                } else {
                    actual_from.min(scene.nodes.len())
                };

                scene.nodes.insert(final_to_index, moved);

                // Synchronize GroupNode.children_ids to match exact canonical sibling order
                if let Some(ref pid) = node_parent_id {
                    if let Some(parent_node) = scene.find_node_mut(pid) {
                        if let NodeKind::Group(ref mut grp) = parent_node.kind {
                            grp.children_ids = sibling_ids;
                        }
                    }
                }

                Ok(DocumentOp::ReorderNode {
                    scene_id: scene_id.clone(),
                    node_id: node_id.clone(),
                    from_index: final_to_index,
                    to_index: actual_from,
                    to_sibling_index: None,
                    validate_parent: false,
                    target_parent_id: None,
                    validate_track: false,
                    target_track_id: None,
                    new_z_index: Some(prev_z),
                    old_z_index: Some(computed_z),
                    new_children_ids: prev_children_ids,
                })
            }

            Self::AddTrack {
                scene_id,
                track,
                index,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                if scene.find_track(&track.id).is_some() {
                    return Err(OpError::TrackAlreadyExists(track.id.clone()));
                }

                let insert_idx = index.unwrap_or(scene.tracks.len()).min(scene.tracks.len());
                let track_id = track.id.clone();
                let track_clone = track.clone();
                scene.tracks.insert(insert_idx, track_clone);

                Ok(DocumentOp::RemoveTrack {
                    scene_id: scene_id.clone(),
                    track_id,
                    index: Some(insert_idx),
                    removed_track: Some(Box::new(track.clone())),
                })
            }

            Self::RemoveTrack {
                scene_id,
                track_id,
                index: _,
                removed_track: _,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let track_idx = scene
                    .find_track_index(track_id)
                    .ok_or_else(|| OpError::TrackNotFound(track_id.clone()))?;

                // Check if any node in the scene references this track
                if scene
                    .nodes
                    .iter()
                    .any(|n| n.track_id.as_ref() == Some(track_id))
                {
                    return Err(OpError::ConstraintViolation(format!(
                        "Cannot remove track '{}': scene nodes reference it",
                        track_id
                    )));
                }

                let removed = scene.tracks.remove(track_idx);

                Ok(DocumentOp::AddTrack {
                    scene_id: scene_id.clone(),
                    track: removed,
                    index: Some(track_idx),
                })
            }

            Self::RenameScene {
                scene_id,
                new_name,
                old_name: _,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let prev_name = std::mem::replace(&mut scene.name, new_name.clone());

                Ok(DocumentOp::RenameScene {
                    scene_id: scene_id.clone(),
                    new_name: prev_name,
                    old_name: Some(new_name.clone()),
                })
            }

            Self::SetParentNode {
                scene_id,
                node_id,
                new_parent_id,
                old_parent_id: _,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                if scene.find_node(node_id).is_none() {
                    return Err(OpError::NodeNotFound(node_id.clone()));
                }

                if let Some(pid) = new_parent_id {
                    if pid == node_id {
                        return Err(OpError::CyclicHierarchy(node_id.0.clone()));
                    }
                    if scene.find_node(pid).is_none() {
                        return Err(OpError::DanglingReference {
                            reference_id: pid.0.clone(),
                            entity_type: "SceneNode (parent)",
                        });
                    }

                    // Traverse upwards from pid to ensure node_id is not an ancestor
                    let mut visited = HashSet::new();
                    visited.insert(node_id.as_str());
                    let mut curr = Some(pid);
                    while let Some(current_pid) = curr {
                        if visited.contains(current_pid.as_str()) {
                            return Err(OpError::CyclicHierarchy(current_pid.0.clone()));
                        }
                        visited.insert(current_pid.as_str());
                        curr = scene
                            .find_node(current_pid)
                            .and_then(|n| n.parent_id.as_ref());
                    }
                }

                let node = scene.find_node_mut(node_id).unwrap();
                let prev_parent = std::mem::replace(&mut node.parent_id, new_parent_id.clone());

                Ok(DocumentOp::SetParentNode {
                    scene_id: scene_id.clone(),
                    node_id: node_id.clone(),
                    new_parent_id: prev_parent,
                    old_parent_id: Some(new_parent_id.clone()),
                })
            }

            Self::UpdateVisibility {
                scene_id,
                node_id,
                is_visible,
                old_is_visible: _,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node = scene
                    .find_node_mut(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                let prev = std::mem::replace(&mut node.is_visible, *is_visible);
                Ok(DocumentOp::UpdateVisibility {
                    scene_id: scene_id.clone(),
                    node_id: node_id.clone(),
                    is_visible: prev,
                    old_is_visible: Some(*is_visible),
                })
            }

            Self::UpdateLock {
                scene_id,
                node_id,
                is_locked,
                old_is_locked: _,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node = scene
                    .find_node_mut(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                let prev = std::mem::replace(&mut node.is_locked, *is_locked);
                Ok(DocumentOp::UpdateLock {
                    scene_id: scene_id.clone(),
                    node_id: node_id.clone(),
                    is_locked: prev,
                    old_is_locked: Some(*is_locked),
                })
            }

            Self::UpdateBlendMode {
                scene_id,
                node_id,
                blend_mode,
                old_blend_mode: _,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node = scene
                    .find_node_mut(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                let prev = std::mem::replace(&mut node.blend_mode, *blend_mode);
                Ok(DocumentOp::UpdateBlendMode {
                    scene_id: scene_id.clone(),
                    node_id: node_id.clone(),
                    blend_mode: prev,
                    old_blend_mode: Some(*blend_mode),
                })
            }

            Self::UpdateNodeName {
                scene_id,
                node_id,
                new_name,
                old_name: _,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node = scene
                    .find_node_mut(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                let prev = std::mem::replace(&mut node.name, new_name.clone());
                Ok(DocumentOp::UpdateNodeName {
                    scene_id: scene_id.clone(),
                    node_id: node_id.clone(),
                    new_name: prev,
                    old_name: Some(new_name.clone()),
                })
            }

            Self::UpdateShapeStyle {
                scene_id,
                node_id,
                new_shape,
                old_shape: _,
            } => {
                if let Some(stroke) = &new_shape.stroke {
                    if !stroke.width.is_finite() || stroke.width < 0.0 {
                        return Err(OpError::ValidationFailed(
                            ValidationError::NonFiniteNumber {
                                field: "stroke.width".to_string(),
                            },
                        ));
                    }
                }
                match &new_shape.shape_type {
                    crate::node::ShapeType::RoundedRectangle { corner_radius } => {
                        if !corner_radius.is_finite() || *corner_radius < 0.0 {
                            return Err(OpError::ValidationFailed(
                                ValidationError::NonFiniteNumber {
                                    field: "corner_radius".to_string(),
                                },
                            ));
                        }
                    }
                    crate::node::ShapeType::Polygon { sides } => {
                        if *sides < 3 {
                            return Err(OpError::ValidationFailed(
                                ValidationError::ConstraintViolation {
                                    description: format!(
                                        "Polygon sides must be >= 3, found {}",
                                        sides
                                    ),
                                },
                            ));
                        }
                    }
                    crate::node::ShapeType::Star {
                        points,
                        inner_radius_ratio,
                    } => {
                        if *points < 3 {
                            return Err(OpError::ValidationFailed(
                                ValidationError::ConstraintViolation {
                                    description: format!(
                                        "Star points must be >= 3, found {}",
                                        points
                                    ),
                                },
                            ));
                        }
                        if !inner_radius_ratio.is_finite()
                            || *inner_radius_ratio < 0.0
                            || *inner_radius_ratio > 1.0
                        {
                            return Err(OpError::ValidationFailed(
                                ValidationError::NonFiniteNumber {
                                    field: "star.inner_radius_ratio".to_string(),
                                },
                            ));
                        }
                    }
                    _ => {}
                }

                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node = scene
                    .find_node_mut(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                if let NodeKind::Shape(ref mut shape) = node.kind {
                    let prev = std::mem::replace(shape, new_shape.clone());
                    Ok(DocumentOp::UpdateShapeStyle {
                        scene_id: scene_id.clone(),
                        node_id: node_id.clone(),
                        new_shape: prev,
                        old_shape: Some(new_shape.clone()),
                    })
                } else {
                    Err(OpError::InvalidNodeType {
                        expected: "Shape",
                        found: node.kind.type_name(),
                    })
                }
            }

            Self::UpdateTextStyle {
                scene_id,
                node_id,
                new_style,
                old_style: _,
            } => {
                if !new_style.font_size.is_finite() || new_style.font_size <= 0.0 {
                    return Err(OpError::ValidationFailed(
                        ValidationError::NonFiniteNumber {
                            field: "font_size".to_string(),
                        },
                    ));
                }
                if !new_style.letter_spacing.is_finite() {
                    return Err(OpError::ValidationFailed(
                        ValidationError::NonFiniteNumber {
                            field: "letter_spacing".to_string(),
                        },
                    ));
                }
                if !new_style.line_height.is_finite() || new_style.line_height <= 0.0 {
                    return Err(OpError::ValidationFailed(
                        ValidationError::NonFiniteNumber {
                            field: "line_height".to_string(),
                        },
                    ));
                }

                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node = scene
                    .find_node_mut(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                if let NodeKind::Text(ref mut text) = node.kind {
                    let prev = std::mem::replace(text, new_style.clone());
                    Ok(DocumentOp::UpdateTextStyle {
                        scene_id: scene_id.clone(),
                        node_id: node_id.clone(),
                        new_style: prev,
                        old_style: Some(new_style.clone()),
                    })
                } else {
                    Err(OpError::InvalidNodeType {
                        expected: "Text",
                        found: node.kind.type_name(),
                    })
                }
            }

            Self::UpdateMediaFit {
                scene_id,
                node_id,
                new_fit,
                old_fit: _,
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                let node = scene
                    .find_node_mut(node_id)
                    .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

                match node.kind {
                    NodeKind::Image(ref mut img) => {
                        let prev = std::mem::replace(&mut img.fit, *new_fit);
                        Ok(DocumentOp::UpdateMediaFit {
                            scene_id: scene_id.clone(),
                            node_id: node_id.clone(),
                            new_fit: prev,
                            old_fit: Some(*new_fit),
                        })
                    }
                    NodeKind::Video(ref mut vid) => {
                        let prev = std::mem::replace(&mut vid.fit, *new_fit);
                        Ok(DocumentOp::UpdateMediaFit {
                            scene_id: scene_id.clone(),
                            node_id: node_id.clone(),
                            new_fit: prev,
                            old_fit: Some(*new_fit),
                        })
                    }
                    _ => Err(OpError::InvalidNodeType {
                        expected: "Image or Video",
                        found: node.kind.type_name(),
                    }),
                }
            }

            Self::RegisterAsset { asset } => {
                if project.assets.iter().any(|a| a.id == asset.id) {
                    return Ok(DocumentOp::Batch {
                        operations: Vec::new(),
                    });
                }
                let asset_id = asset.id.clone();
                project.assets.push(asset.clone());
                Ok(DocumentOp::UnregisterAsset {
                    asset_id,
                    removed_asset: Some(asset.clone()),
                })
            }

            Self::UnregisterAsset {
                asset_id,
                removed_asset: _,
            } => {
                // Ensure no scene node still references this asset
                for scene in &project.scenes {
                    for node in &scene.nodes {
                        let references = match &node.kind {
                            NodeKind::Image(img) => &img.asset_id == asset_id,
                            NodeKind::Video(vid) => &vid.asset_id == asset_id,
                            NodeKind::Audio(aud) => &aud.asset_id == asset_id,
                            NodeKind::Text(txt) => txt.font_asset_id.as_ref() == Some(asset_id),
                            _ => false,
                        };
                        if references {
                            return Err(OpError::ConstraintViolation(format!(
                                "Cannot unregister asset '{}': referenced by node '{}'",
                                asset_id, node.id
                            )));
                        }
                    }
                }

                let idx = project
                    .assets
                    .iter()
                    .position(|a| &a.id == asset_id)
                    .ok_or_else(|| OpError::DanglingReference {
                        reference_id: asset_id.0.clone(),
                        entity_type: "AssetEntry",
                    })?;
                let removed = project.assets.remove(idx);
                Ok(DocumentOp::RegisterAsset { asset: removed })
            }

            Self::AddScene { scene, index } => {
                scene.validate().map_err(OpError::ValidationFailed)?;

                if project.scenes.iter().any(|s| s.id == scene.id) {
                    return Err(OpError::SceneAlreadyExists(scene.id.clone()));
                }

                for node in &scene.nodes {
                    match &node.kind {
                        NodeKind::Image(img)
                            if !project.assets.iter().any(|a| a.id == img.asset_id) =>
                        {
                            return Err(OpError::DanglingReference {
                                reference_id: img.asset_id.0.clone(),
                                entity_type: "AssetEntry",
                            });
                        }
                        NodeKind::Video(vid)
                            if !project.assets.iter().any(|a| a.id == vid.asset_id) =>
                        {
                            return Err(OpError::DanglingReference {
                                reference_id: vid.asset_id.0.clone(),
                                entity_type: "AssetEntry",
                            });
                        }
                        NodeKind::Audio(aud)
                            if !project.assets.iter().any(|a| a.id == aud.asset_id) =>
                        {
                            return Err(OpError::DanglingReference {
                                reference_id: aud.asset_id.0.clone(),
                                entity_type: "AssetEntry",
                            });
                        }
                        _ => {}
                    }
                }

                let insert_idx = index
                    .unwrap_or(project.scenes.len())
                    .min(project.scenes.len());
                let scene_id = scene.id.clone();
                let scene_clone = scene.clone();
                project.scenes.insert(insert_idx, scene_clone);

                Ok(DocumentOp::RemoveScene {
                    scene_id,
                    index: Some(insert_idx),
                    removed_scene: Some(Box::new(scene.clone())),
                })
            }

            Self::DuplicateScene {
                source_scene_id,
                new_scene_id,
                new_name,
                index,
            } => {
                let source_idx = project
                    .scenes
                    .iter()
                    .position(|s| &s.id == source_scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(source_scene_id.clone()))?;

                if project.scenes.iter().any(|s| &s.id == new_scene_id) {
                    return Err(OpError::SceneAlreadyExists(new_scene_id.clone()));
                }

                let source = &project.scenes[source_idx];

                // Build deterministic, collision-free TrackId and NodeId remappings.
                let mut used_track_ids: HashSet<String> =
                    source.tracks.iter().map(|t| t.id.0.clone()).collect();
                let mut track_id_map: HashMap<TrackId, TrackId> =
                    HashMap::with_capacity(source.tracks.len());
                for (i, track) in source.tracks.iter().enumerate() {
                    let mut candidate =
                        format!("{}-{}-copy-{}", new_scene_id.as_str(), track.id.as_str(), i);
                    let mut suffix = 1usize;
                    while !used_track_ids.insert(candidate.clone()) {
                        candidate = format!(
                            "{}-{}-copy-{}-{}",
                            new_scene_id.as_str(),
                            track.id.as_str(),
                            i,
                            suffix
                        );
                        suffix += 1;
                    }
                    track_id_map.insert(track.id.clone(), TrackId::new(candidate));
                }

                let mut used_node_ids: HashSet<String> =
                    source.nodes.iter().map(|n| n.id.0.clone()).collect();
                let mut node_id_map: HashMap<NodeId, NodeId> =
                    HashMap::with_capacity(source.nodes.len());
                for (i, node) in source.nodes.iter().enumerate() {
                    let mut candidate =
                        format!("{}-{}-copy-{}", new_scene_id.as_str(), node.id.as_str(), i);
                    let mut suffix = 1usize;
                    while !used_node_ids.insert(candidate.clone()) {
                        candidate = format!(
                            "{}-{}-copy-{}-{}",
                            new_scene_id.as_str(),
                            node.id.as_str(),
                            i,
                            suffix
                        );
                        suffix += 1;
                    }
                    node_id_map.insert(node.id.clone(), NodeId::new(candidate));
                }

                let duplicated_tracks = source
                    .tracks
                    .iter()
                    .map(|t| {
                        let mut cloned = t.clone();
                        if let Some(new_tid) = track_id_map.get(&t.id) {
                            cloned.id = new_tid.clone();
                        }
                        cloned
                    })
                    .collect();

                let duplicated_nodes = source
                    .nodes
                    .iter()
                    .map(|n| {
                        let mut cloned = n.clone();
                        if let Some(new_nid) = node_id_map.get(&n.id) {
                            cloned.id = new_nid.clone();
                        }
                        cloned.parent_id = n.parent_id.as_ref().map(|pid| {
                            node_id_map.get(pid).cloned().unwrap_or_else(|| pid.clone())
                        });
                        cloned.track_id = n.track_id.as_ref().map(|tid| {
                            track_id_map
                                .get(tid)
                                .cloned()
                                .unwrap_or_else(|| tid.clone())
                        });
                        if let NodeKind::Group(ref mut grp) = cloned.kind {
                            grp.children_ids = grp
                                .children_ids
                                .iter()
                                .map(|cid| {
                                    node_id_map.get(cid).cloned().unwrap_or_else(|| cid.clone())
                                })
                                .collect();
                        }
                        cloned
                    })
                    .collect();

                let dup_name = new_name
                    .clone()
                    .filter(|s| !s.trim().is_empty())
                    .unwrap_or_else(|| format!("{} Copy", source.name));

                let duplicated_scene = Scene {
                    id: new_scene_id.clone(),
                    name: dup_name,
                    duration: source.duration,
                    tracks: duplicated_tracks,
                    nodes: duplicated_nodes,
                };

                duplicated_scene
                    .validate()
                    .map_err(OpError::ValidationFailed)?;

                let insert_idx = index.unwrap_or(source_idx + 1).min(project.scenes.len());
                project.scenes.insert(insert_idx, duplicated_scene.clone());

                Ok(DocumentOp::RemoveScene {
                    scene_id: new_scene_id.clone(),
                    index: Some(insert_idx),
                    removed_scene: Some(Box::new(duplicated_scene)),
                })
            }

            Self::RemoveScene {
                scene_id,
                index: _,
                removed_scene: _,
            } => {
                let scene_idx = project
                    .scenes
                    .iter()
                    .position(|s| &s.id == scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                if project.scenes.len() <= 1 {
                    return Err(OpError::ConstraintViolation(
                        "Cannot remove the last remaining scene".to_string(),
                    ));
                }

                let removed = project.scenes.remove(scene_idx);
                Ok(DocumentOp::AddScene {
                    scene: removed,
                    index: Some(scene_idx),
                })
            }

            Self::ReorderScene {
                scene_id,
                from_index: _,
                to_index,
            } => {
                let current_idx = project
                    .scenes
                    .iter()
                    .position(|s| &s.id == scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

                if *to_index >= project.scenes.len() {
                    return Err(OpError::IndexOutOfBounds {
                        index: *to_index,
                        max: project.scenes.len().saturating_sub(1),
                    });
                }

                if current_idx == *to_index {
                    return Ok(DocumentOp::ReorderScene {
                        scene_id: scene_id.clone(),
                        from_index: current_idx,
                        to_index: current_idx,
                    });
                }

                let scene = project.scenes.remove(current_idx);
                project.scenes.insert(*to_index, scene);

                Ok(DocumentOp::ReorderScene {
                    scene_id: scene_id.clone(),
                    from_index: *to_index,
                    to_index: current_idx,
                })
            }

            Self::Batch { operations } => {
                let mut applied_inverses: Vec<DocumentOp> = Vec::with_capacity(operations.len());

                for (idx, op) in operations.iter().enumerate() {
                    match op.apply_to_project(project) {
                        Ok(inv) => {
                            applied_inverses.push(inv);
                        }
                        Err(err) => {
                            // Roll back previously applied operations in reverse order
                            for inv in applied_inverses.into_iter().rev() {
                                let _ = inv.apply_to_project(project);
                            }
                            return Err(OpError::TransactionFailed {
                                failed_index: idx,
                                cause: Box::new(err),
                            });
                        }
                    }
                }

                // Invert the batch order: undoing requires reversing the sequence of operations
                applied_inverses.reverse();
                Ok(DocumentOp::Batch {
                    operations: applied_inverses,
                })
            }
        }
    }
}
