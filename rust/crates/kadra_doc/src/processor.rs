//! Command processor managing reversible operations, undo/redo stacks, atomic transactions,
//! and coalescing continuous high-frequency user gestures.

use crate::anim::Animatable;
use crate::id::{NodeId, SceneId, TransactionId};
use crate::node::NodeKind;
use crate::op::{DocumentOp, OpError};
use crate::project::Project;
use crate::transform::Transform2D;
use crate::validation::{Validate, ValidationError};
use std::collections::{BTreeMap, VecDeque};

/// Default capacity limit for the undo history stack.
pub const DEFAULT_MAX_HISTORY_ENTRIES: usize = 100;

/// State of an active, high-frequency continuous user gesture (e.g. dragging, resizing, rotating).
///
/// Captures initial states of touched entities at the moment of their first modification,
/// enabling continuous in-place preview updates without polluting the Undo stack or
/// cloning the entire [`Project`].
#[derive(Debug, Clone, PartialEq)]
pub struct ActiveGesture {
    /// Unique identifier for this continuous gesture transaction.
    pub id: TransactionId,
    /// Human-readable label (e.g. "Drag Object", "Adjust Opacity").
    pub label: String,
    /// Maps `(scene_id, node_id)` to the initial transform before the gesture started.
    pub initial_transforms: BTreeMap<(SceneId, NodeId), Transform2D>,
    /// Maps `(scene_id, node_id)` to the initial opacity before the gesture started.
    pub initial_opacities: BTreeMap<(SceneId, NodeId), Animatable<f64>>,
    /// Maps `(scene_id, node_id)` to the initial text before the gesture started.
    pub initial_texts: BTreeMap<(SceneId, NodeId), String>,
    /// Number of incremental updates applied during this gesture.
    pub update_count: usize,
}

impl ActiveGesture {
    /// Creates a new active gesture session.
    pub fn new(id: TransactionId, label: impl Into<String>) -> Self {
        Self {
            id,
            label: label.into(),
            initial_transforms: BTreeMap::new(),
            initial_opacities: BTreeMap::new(),
            initial_texts: BTreeMap::new(),
            update_count: 0,
        }
    }
}

/// Stateful manager for executing operations, managing continuous gestures,
/// and handling deterministic Undo/Redo.
///
/// Encapsulates a [`Project`] along with bounded history stacks. Rather than
/// capturing full document snapshots, it tracks minimal inverse [`DocumentOp`] entries,
/// preventing uncontrolled memory growth and maintaining low overhead even with
/// thousands of scene objects.
#[derive(Debug, Clone, PartialEq)]
pub struct CommandProcessor {
    project: Project,
    undo_stack: VecDeque<DocumentOp>,
    redo_stack: Vec<DocumentOp>,
    max_history: usize,
    active_gesture: Option<ActiveGesture>,
}

impl CommandProcessor {
    /// Creates a new command processor wrapping a project with default history limit.
    pub fn new(project: Project) -> Self {
        Self::with_max_history(project, DEFAULT_MAX_HISTORY_ENTRIES)
    }

    /// Creates a new command processor with a custom history limit.
    pub fn with_max_history(project: Project, max_history: usize) -> Self {
        Self {
            project,
            undo_stack: VecDeque::new(),
            redo_stack: Vec::new(),
            max_history,
            active_gesture: None,
        }
    }

    /// Returns a shared reference to the current project state.
    pub fn project(&self) -> &Project {
        &self.project
    }

    /// Consumes the processor and returns the owned project.
    pub fn into_project(self) -> Project {
        self.project
    }

    /// Maximum number of undo steps retained in memory.
    pub fn max_history(&self) -> usize {
        self.max_history
    }

    /// Updates the history limit, trimming older undo entries if necessary.
    pub fn set_max_history(&mut self, max: usize) {
        self.max_history = max;
        while self.undo_stack.len() > self.max_history {
            self.undo_stack.pop_front();
        }
    }

    /// Number of available undo operations.
    pub fn undo_count(&self) -> usize {
        self.undo_stack.len()
    }

    /// Number of available redo operations.
    pub fn redo_count(&self) -> usize {
        self.redo_stack.len()
    }

    /// Returns true if at least one operation can be undone.
    pub fn can_undo(&self) -> bool {
        !self.undo_stack.is_empty()
    }

    /// Returns true if at least one undone operation can be redone.
    pub fn can_redo(&self) -> bool {
        !self.redo_stack.is_empty()
    }

    /// Returns a reference to the operation that will be executed on the next `undo()`.
    pub fn peek_undo(&self) -> Option<&DocumentOp> {
        self.undo_stack.back()
    }

    /// Returns a reference to the operation that will be executed on the next `redo()`.
    pub fn peek_redo(&self) -> Option<&DocumentOp> {
        self.redo_stack.last()
    }

    /// Clears both undo and redo history stacks.
    ///
    /// Returns `Err(OpError::GestureInProgress)` if an interactive gesture is active.
    pub fn clear_history(&mut self) -> Result<(), OpError> {
        if self.is_gesture_active() {
            return Err(OpError::GestureInProgress);
        }
        self.undo_stack.clear();
        self.redo_stack.clear();
        Ok(())
    }

    /// Returns true if an interactive gesture is currently in progress.
    pub fn is_gesture_active(&self) -> bool {
        self.active_gesture.is_some()
    }

    /// Returns a shared reference to the active gesture session, if any.
    pub fn active_gesture(&self) -> Option<&ActiveGesture> {
        self.active_gesture.as_ref()
    }

    /// Applies an operation atomically to the document.
    ///
    /// If successful:
    /// - Pushes the inverse operation onto the undo stack.
    /// - Trims the undo stack if it exceeds `max_history`.
    /// - Clears the redo branch.
    ///
    /// If unsuccessful:
    /// - Returns an [`OpError`].
    /// - Leaves the document, undo stack, and redo stack completely unmodified.
    ///
    /// Returns `Err(OpError::GestureInProgress)` if called during an active gesture.
    pub fn apply(&mut self, op: DocumentOp) -> Result<(), OpError> {
        if self.is_gesture_active() {
            return Err(OpError::GestureInProgress);
        }

        let inverse = op.apply_to_project(&mut self.project)?;

        // New operation invalidates existing redo history
        self.redo_stack.clear();

        if self.max_history > 0 {
            self.undo_stack.push_back(inverse);
            while self.undo_stack.len() > self.max_history {
                self.undo_stack.pop_front();
            }
        }

        Ok(())
    }

    /// Applies multiple operations as a single atomic transaction.
    ///
    /// Undoing this transaction will revert all included operations in one step.
    pub fn apply_batch(&mut self, operations: Vec<DocumentOp>) -> Result<(), OpError> {
        self.apply(DocumentOp::Batch { operations })
    }

    /// Undoes the most recent operation or transaction.
    ///
    /// Re-applies the inverse mutation to the document and moves the action
    /// to the redo stack.
    ///
    /// Returns `Err(OpError::GestureInProgress)` if called during an active gesture.
    pub fn undo(&mut self) -> Result<(), OpError> {
        if self.is_gesture_active() {
            return Err(OpError::GestureInProgress);
        }

        let inverse_op = self.undo_stack.pop_back().ok_or(OpError::NothingToUndo)?;

        // Applying the inverse produces the operation needed to Redo
        match inverse_op.apply_to_project(&mut self.project) {
            Ok(redo_op) => {
                self.redo_stack.push(redo_op);
                Ok(())
            }
            Err(err) => {
                // Restore the inverse back onto undo stack if inverse application fails
                self.undo_stack.push_back(inverse_op);
                Err(err)
            }
        }
    }

    /// Redoes the most recently undone operation.
    ///
    /// Re-applies the action to the document and restores its inverse onto
    /// the undo stack.
    ///
    /// Returns `Err(OpError::GestureInProgress)` if called during an active gesture.
    pub fn redo(&mut self) -> Result<(), OpError> {
        if self.is_gesture_active() {
            return Err(OpError::GestureInProgress);
        }

        let redo_op = self.redo_stack.pop().ok_or(OpError::NothingToRedo)?;

        match redo_op.apply_to_project(&mut self.project) {
            Ok(inverse_op) => {
                if self.max_history > 0 {
                    self.undo_stack.push_back(inverse_op);
                    while self.undo_stack.len() > self.max_history {
                        self.undo_stack.pop_front();
                    }
                }
                Ok(())
            }
            Err(err) => {
                // Restore redo_op if execution failed
                self.redo_stack.push(redo_op);
                Err(err)
            }
        }
    }

    // ------------------------------------------------------------------------
    // Continuous Gesture Coalescing API
    // ------------------------------------------------------------------------

    /// Initiates a continuous gesture with an auto-generated transaction ID and label.
    ///
    /// Returns `Err(OpError::GestureInProgress)` if another gesture is already active.
    pub fn begin_gesture(&mut self, label: impl Into<String>) -> Result<(), OpError> {
        let tid = TransactionId::new(format!("gesture-{}", self.undo_stack.len() + 1));
        self.begin_gesture_with_id(tid, label)
    }

    /// Initiates a continuous gesture with a specific transaction ID and label.
    ///
    /// Returns `Err(OpError::GestureInProgress)` if another gesture is already active.
    pub fn begin_gesture_with_id(
        &mut self,
        id: TransactionId,
        label: impl Into<String>,
    ) -> Result<(), OpError> {
        if self.is_gesture_active() {
            return Err(OpError::GestureInProgress);
        }
        self.active_gesture = Some(ActiveGesture::new(id, label));
        Ok(())
    }

    /// High-frequency update for a node's 2D transform during an active gesture.
    ///
    /// Performs fast local validation without full project re-validation.
    /// Captures the initial transform on the first update of this node.
    pub fn update_gesture_transform(
        &mut self,
        scene_id: SceneId,
        node_id: NodeId,
        new_transform: Transform2D,
    ) -> Result<(), OpError> {
        let gesture = self
            .active_gesture
            .as_mut()
            .ok_or(OpError::NoActiveGesture)?;

        // Fast local validation of incoming transform
        new_transform
            .validate()
            .map_err(OpError::ValidationFailed)?;

        let scene = self
            .project
            .find_scene_mut(&scene_id)
            .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

        let node = scene
            .find_node_mut(&node_id)
            .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

        // Capture initial transform on first touch
        let key = (scene_id, node_id);
        gesture
            .initial_transforms
            .entry(key)
            .or_insert_with(|| node.transform.clone());

        node.transform = new_transform;
        gesture.update_count += 1;
        Ok(())
    }

    /// High-frequency update for a node's opacity during an active gesture.
    pub fn update_gesture_opacity(
        &mut self,
        scene_id: SceneId,
        node_id: NodeId,
        new_opacity: Animatable<f64>,
    ) -> Result<(), OpError> {
        let gesture = self
            .active_gesture
            .as_mut()
            .ok_or(OpError::NoActiveGesture)?;

        // Validate finite opacity
        match &new_opacity {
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

        let scene = self
            .project
            .find_scene_mut(&scene_id)
            .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

        let node = scene
            .find_node_mut(&node_id)
            .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

        let key = (scene_id, node_id);
        gesture
            .initial_opacities
            .entry(key)
            .or_insert_with(|| node.opacity.clone());

        node.opacity = new_opacity;
        gesture.update_count += 1;
        Ok(())
    }

    /// High-frequency update for a text node's content during an active gesture.
    pub fn update_gesture_text(
        &mut self,
        scene_id: SceneId,
        node_id: NodeId,
        new_text: String,
    ) -> Result<(), OpError> {
        let gesture = self
            .active_gesture
            .as_mut()
            .ok_or(OpError::NoActiveGesture)?;

        let scene = self
            .project
            .find_scene_mut(&scene_id)
            .ok_or_else(|| OpError::SceneNotFound(scene_id.clone()))?;

        let node = scene
            .find_node_mut(&node_id)
            .ok_or_else(|| OpError::NodeNotFound(node_id.clone()))?;

        if let NodeKind::Text(ref mut text_node) = node.kind {
            let key = (scene_id, node_id);
            gesture
                .initial_texts
                .entry(key)
                .or_insert_with(|| text_node.text.clone());

            text_node.text = new_text;
            gesture.update_count += 1;
            Ok(())
        } else {
            Err(OpError::InvalidNodeType {
                expected: "Text",
                found: node.kind.type_name(),
            })
        }
    }

    /// Updates the gesture using a supported [`DocumentOp`].
    ///
    /// Supports `UpdateTransform`, `UpdateOpacity`, `UpdateText`, and `Batch`.
    pub fn update_gesture(&mut self, op: DocumentOp) -> Result<(), OpError> {
        match op {
            DocumentOp::UpdateTransform {
                scene_id,
                node_id,
                new_transform,
                ..
            } => self.update_gesture_transform(scene_id, node_id, new_transform),

            DocumentOp::UpdateOpacity {
                scene_id,
                node_id,
                new_opacity,
                ..
            } => self.update_gesture_opacity(scene_id, node_id, new_opacity),

            DocumentOp::UpdateText {
                scene_id,
                node_id,
                new_text,
                ..
            } => self.update_gesture_text(scene_id, node_id, new_text),

            DocumentOp::Batch { operations } => {
                for sub_op in operations {
                    self.update_gesture(sub_op)?;
                }
                Ok(())
            }

            _ => Err(OpError::ConstraintViolation(
                "Continuous gestures only support property updates (Transform, Opacity, Text)"
                    .to_string(),
            )),
        }
    }

    /// Commits the active gesture, coalescing all changes into a single Undo record.
    ///
    /// Returns:
    /// - `Ok(true)` if net changes were made and pushed onto the undo stack.
    /// - `Ok(false)` if no net changes occurred (no undo record created, redo stack preserved).
    /// - `Err(OpError::NoActiveGesture)` if no gesture was in progress.
    pub fn commit_gesture(&mut self) -> Result<bool, OpError> {
        let gesture = self.active_gesture.take().ok_or(OpError::NoActiveGesture)?;

        let mut changes: Vec<DocumentOp> = Vec::new();

        // Check for net transform changes
        for ((scene_id, node_id), initial_transform) in gesture.initial_transforms {
            if let Some(scene) = self.project.find_scene(&scene_id) {
                if let Some(node) = scene.find_node(&node_id) {
                    if node.transform != initial_transform {
                        changes.push(DocumentOp::UpdateTransform {
                            scene_id: scene_id.clone(),
                            node_id: node_id.clone(),
                            new_transform: node.transform.clone(),
                            old_transform: Some(initial_transform),
                        });
                    }
                }
            }
        }

        // Check for net opacity changes
        for ((scene_id, node_id), initial_opacity) in gesture.initial_opacities {
            if let Some(scene) = self.project.find_scene(&scene_id) {
                if let Some(node) = scene.find_node(&node_id) {
                    if node.opacity != initial_opacity {
                        changes.push(DocumentOp::UpdateOpacity {
                            scene_id: scene_id.clone(),
                            node_id: node_id.clone(),
                            new_opacity: node.opacity.clone(),
                            old_opacity: Some(initial_opacity),
                        });
                    }
                }
            }
        }

        // Check for net text changes
        for ((scene_id, node_id), initial_text) in gesture.initial_texts {
            if let Some(scene) = self.project.find_scene(&scene_id) {
                if let Some(node) = scene.find_node(&node_id) {
                    if let NodeKind::Text(t) = &node.kind {
                        if t.text != initial_text {
                            changes.push(DocumentOp::UpdateText {
                                scene_id: scene_id.clone(),
                                node_id: node_id.clone(),
                                new_text: t.text.clone(),
                                old_text: Some(initial_text),
                            });
                        }
                    }
                }
            }
        }

        if changes.is_empty() {
            // No net change: do not pollute undo history
            return Ok(false);
        }

        // Generate inverse operation(s) to place onto the undo stack
        let undo_op = if changes.len() == 1 {
            let change = changes.pop().unwrap();
            match change {
                DocumentOp::UpdateTransform {
                    scene_id,
                    node_id,
                    new_transform,
                    old_transform,
                } => DocumentOp::UpdateTransform {
                    scene_id,
                    node_id,
                    new_transform: old_transform.unwrap(),
                    old_transform: Some(new_transform),
                },
                DocumentOp::UpdateOpacity {
                    scene_id,
                    node_id,
                    new_opacity,
                    old_opacity,
                } => DocumentOp::UpdateOpacity {
                    scene_id,
                    node_id,
                    new_opacity: old_opacity.unwrap(),
                    old_opacity: Some(new_opacity),
                },
                DocumentOp::UpdateText {
                    scene_id,
                    node_id,
                    new_text,
                    old_text,
                } => DocumentOp::UpdateText {
                    scene_id,
                    node_id,
                    new_text: old_text.unwrap(),
                    old_text: Some(new_text),
                },
                other => other,
            }
        } else {
            let mut inverse_ops = Vec::with_capacity(changes.len());
            for change in changes {
                let inv = match change {
                    DocumentOp::UpdateTransform {
                        scene_id,
                        node_id,
                        new_transform,
                        old_transform,
                    } => DocumentOp::UpdateTransform {
                        scene_id,
                        node_id,
                        new_transform: old_transform.unwrap(),
                        old_transform: Some(new_transform),
                    },
                    DocumentOp::UpdateOpacity {
                        scene_id,
                        node_id,
                        new_opacity,
                        old_opacity,
                    } => DocumentOp::UpdateOpacity {
                        scene_id,
                        node_id,
                        new_opacity: old_opacity.unwrap(),
                        old_opacity: Some(new_opacity),
                    },
                    DocumentOp::UpdateText {
                        scene_id,
                        node_id,
                        new_text,
                        old_text,
                    } => DocumentOp::UpdateText {
                        scene_id,
                        node_id,
                        new_text: old_text.unwrap(),
                        old_text: Some(new_text),
                    },
                    other => other,
                };
                inverse_ops.push(inv);
            }
            inverse_ops.reverse();
            DocumentOp::Batch {
                operations: inverse_ops,
            }
        };

        // Commit to undo history and clear redo branch
        self.redo_stack.clear();

        if self.max_history > 0 {
            self.undo_stack.push_back(undo_op);
            while self.undo_stack.len() > self.max_history {
                self.undo_stack.pop_front();
            }
        }

        Ok(true)
    }

    /// Cancels the active gesture, reverting all modified entities to their initial state.
    ///
    /// Leaves the Undo and Redo stacks completely untouched.
    /// Returns `Err(OpError::NoActiveGesture)` if no gesture was in progress.
    pub fn cancel_gesture(&mut self) -> Result<(), OpError> {
        let gesture = self.active_gesture.take().ok_or(OpError::NoActiveGesture)?;

        // Revert transforms
        for ((scene_id, node_id), initial_transform) in gesture.initial_transforms {
            if let Some(scene) = self.project.find_scene_mut(&scene_id) {
                if let Some(node) = scene.find_node_mut(&node_id) {
                    node.transform = initial_transform;
                }
            }
        }

        // Revert opacities
        for ((scene_id, node_id), initial_opacity) in gesture.initial_opacities {
            if let Some(scene) = self.project.find_scene_mut(&scene_id) {
                if let Some(node) = scene.find_node_mut(&node_id) {
                    node.opacity = initial_opacity;
                }
            }
        }

        // Revert texts
        for ((scene_id, node_id), initial_text) in gesture.initial_texts {
            if let Some(scene) = self.project.find_scene_mut(&scene_id) {
                if let Some(node) = scene.find_node_mut(&node_id) {
                    if let NodeKind::Text(ref mut t) = node.kind {
                        t.text = initial_text;
                    }
                }
            }
        }

        Ok(())
    }
}
