//! Deterministic, atomic, and reversible document operations.

use crate::anim::Animatable;
use crate::id::{NodeId, SceneId, TrackId};
use crate::node::{BlendMode, MediaFit, NodeKind, SceneNode, ShapeNode, TextNode};
use crate::project::Project;
use crate::track::Track;
use crate::transform::Transform2D;
use crate::validation::{Validate, ValidationError};
use serde::{Deserialize, Serialize};
use std::collections::HashSet;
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
    /// Reorders a node in the scene's layer list.
    ReorderNode {
        /// Target scene identifier.
        scene_id: SceneId,
        /// Target node identifier.
        node_id: NodeId,
        /// Source index in the nodes list.
        from_index: usize,
        /// Destination index in the nodes list.
        to_index: usize,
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
            } => {
                let scene = project
                    .find_scene_mut(scene_id)
                    .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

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

                // Verify that node at from_index matches node_id
                let actual_from = if scene.nodes[*from_index].id == *node_id {
                    *from_index
                } else {
                    scene
                        .find_node_index(node_id)
                        .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?
                };

                if actual_from == *to_index {
                    return Ok(DocumentOp::ReorderNode {
                        scene_id: scene_id.clone(),
                        node_id: node_id.clone(),
                        from_index: *to_index,
                        to_index: actual_from,
                    });
                }

                let node = scene.nodes.remove(actual_from);
                scene.nodes.insert(*to_index, node);

                Ok(DocumentOp::ReorderNode {
                    scene_id: scene_id.clone(),
                    node_id: node_id.clone(),
                    from_index: *to_index,
                    to_index: actual_from,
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
