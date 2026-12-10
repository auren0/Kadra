//! Error types for the Kadra 2D scene renderer.

use kadra_doc::{NodeId, SceneId};

/// Strongly typed errors produced during scene preparation, validation, and rasterization.
#[derive(Debug, thiserror::Error, Clone, PartialEq)]
pub enum RenderError {
    /// Canvas or viewport dimensions are invalid (zero, negative, or exceeding hardware limits).
    #[error("Invalid canvas dimensions: {width}x{height}. Dimensions must be strictly positive and finite.")]
    InvalidDimensions {
        /// Width in pixels.
        width: u32,
        /// Height in pixels.
        height: u32,
    },

    /// The requested scene was not found in the project.
    #[error("Scene with id '{0}' not found in project.")]
    SceneNotFound(SceneId),

    /// The project contains no scenes.
    #[error("Project contains no scenes to render.")]
    ProjectEmpty,

    /// A node's transformation contains non-finite numerical values (NaN or infinity).
    #[error("Non-finite transform in node '{node_id}': field '{field}' contains NaN or infinity.")]
    NonFiniteTransform {
        /// The node containing the invalid coordinate.
        node_id: NodeId,
        /// Name of the invalid field.
        field: &'static str,
    },

    /// An error occurred during rasterization.
    #[error("Rasterization failed: {0}")]
    RasterizationFailed(String),

    /// A backend-specific execution error.
    #[error("Backend '{backend}' error: {message}")]
    BackendError {
        /// Name of the backend (e.g. "cpu", "wgpu").
        backend: &'static str,
        /// Error description.
        message: String,
    },

    /// Rendering was cancelled via cancellation token.
    #[error("Rendering was cancelled.")]
    Cancelled,
}
