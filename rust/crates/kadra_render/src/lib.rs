//! # Kadra 2D Scene Renderer (`kadra_render`)
//!
//! Deterministic CPU and GPU 2D scene renderer and compositing engine for Kadra.
//!
//! Transforms declarative spatio-temporal scenes from `kadra_doc` into rasterized
//! RGBA frames for interactive preview, thumbnail generation, and final export.
//!
//! ## Invariants
//! - **Purity & Immutability**: All rendering operations take immutable references (`&Project`, `&Scene`).
//! - **Coordinate Determinism**: Transformations adhere to standard 2D affine matrix math.
//! - **Safety**: Strictly `#![deny(unsafe_code)]`.
//! - **Zero Global State**: Fully modular, re-entrant, and thread-safe.

#![deny(unsafe_code)]

pub mod backend;
pub mod command;
pub mod error;
pub mod eval;
pub mod geometry;
pub mod hit_test;
pub mod image_cache;
pub mod renderer;
pub mod scene_graph;
pub mod text;
pub mod types;

// Re-exports
pub use backend::{CpuBackend, NullGpuBackend, RenderBackend};
pub use command::DrawCommand;
pub use error::RenderError;
pub use eval::{evaluate_animatable, evaluate_easing, Lerp};
pub use geometry::{Affine2D, Rect};
pub use hit_test::{
    compute_scene_node_bounds, compute_scene_node_bounds_with_fonts, hit_test, hit_test_with_fonts,
    HitTestResult, NodeBoundsInfo,
};
pub use image_cache::{
    CachedImageState, DecodedImage, ImageCache, SyncImagesReport, MAX_IMAGE_DIMENSION,
    MAX_IMAGE_FILE_BYTES, MAX_IMAGE_PIXELS,
};
pub use renderer::SceneRenderer;
pub use scene_graph::{is_node_effectively_locked, prepare_scene, ResolvedHierarchy};
pub use text::{
    FontManager, LoadedFontInfo, ResolvedFont, ShapedGlyph, ShapedLine, ShapedText, TextError,
    TextShaper, TextShapingParams,
};
pub use types::{RenderContext, RenderOptions, RenderResult};
