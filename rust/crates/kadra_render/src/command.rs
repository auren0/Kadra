//! Intermediate draw commands decoupling scene graph logic from concrete rasterization backends.

use crate::geometry::{Affine2D, Rect};
use kadra_doc::{AssetId, BlendMode, ColorRgba, MediaFit, ShapeFill, ShapeStroke, TextAlignment};

/// Intermediate representation of an atomic 2D drawing command.
#[derive(Debug, Clone, PartialEq)]
pub enum DrawCommand {
    /// Clears the entire canvas viewport with a solid background color.
    Clear {
        /// The fill color.
        color: ColorRgba,
    },

    /// Draws an axis-aligned sharp-corner rectangle.
    DrawRect {
        /// Bounding frame in node-local space.
        rect: Rect,
        /// Interior fill specification.
        fill: ShapeFill,
        /// Optional outline boundary.
        stroke: Option<ShapeStroke>,
        /// Combined 2D affine transformation matrix.
        transform: Affine2D,
        /// Effective opacity (0.0 to 1.0).
        opacity: f32,
        /// Blend mode for compositing onto destination.
        blend_mode: BlendMode,
    },

    /// Draws a rectangle with rounded corners.
    DrawRoundedRect {
        /// Bounding frame in node-local space.
        rect: Rect,
        /// Corner radius in pixels.
        corner_radius: f64,
        /// Interior fill specification.
        fill: ShapeFill,
        /// Optional outline boundary.
        stroke: Option<ShapeStroke>,
        /// Combined 2D affine transformation matrix.
        transform: Affine2D,
        /// Effective opacity (0.0 to 1.0).
        opacity: f32,
        /// Blend mode for compositing onto destination.
        blend_mode: BlendMode,
    },

    /// Draws an ellipse inscribed within the bounding frame.
    DrawEllipse {
        /// Bounding frame in node-local space.
        rect: Rect,
        /// Interior fill specification.
        fill: ShapeFill,
        /// Optional outline boundary.
        stroke: Option<ShapeStroke>,
        /// Combined 2D affine transformation matrix.
        transform: Affine2D,
        /// Effective opacity (0.0 to 1.0).
        opacity: f32,
        /// Blend mode for compositing onto destination.
        blend_mode: BlendMode,
    },

    /// Draws a regular convex polygon (triangle, pentagon, hexagon, etc.).
    DrawPolygon {
        /// Bounding frame in node-local space.
        rect: Rect,
        /// Number of sides (minimum 3).
        sides: u32,
        /// Interior fill specification.
        fill: ShapeFill,
        /// Optional outline boundary.
        stroke: Option<ShapeStroke>,
        /// Combined 2D affine transformation matrix.
        transform: Affine2D,
        /// Effective opacity (0.0 to 1.0).
        opacity: f32,
        /// Blend mode for compositing onto destination.
        blend_mode: BlendMode,
    },

    /// Draws a star shape with inner and outer points.
    DrawStar {
        /// Bounding frame in node-local space.
        rect: Rect,
        /// Number of points (minimum 3).
        points: u32,
        /// Ratio of inner radius to outer radius (0.0 .. 1.0).
        inner_radius_ratio: f64,
        /// Interior fill specification.
        fill: ShapeFill,
        /// Optional outline boundary.
        stroke: Option<ShapeStroke>,
        /// Combined 2D affine transformation matrix.
        transform: Affine2D,
        /// Effective opacity (0.0 to 1.0).
        opacity: f32,
        /// Blend mode for compositing onto destination.
        blend_mode: BlendMode,
    },

    /// Draws styled typography and multi-line text.
    DrawText {
        /// Bounding frame in node-local space.
        rect: Rect,
        /// Text string.
        text: String,
        /// Font size in pixels.
        font_size: f64,
        /// Font family name.
        font_family: String,
        /// Font weight (400 = normal, 700 = bold).
        font_weight: u16,
        /// Color.
        color: ColorRgba,
        /// Alignment.
        alignment: TextAlignment,
        /// Letter spacing / tracking in pixels.
        letter_spacing: f64,
        /// Line height multiplier (e.g. 1.2).
        line_height: f64,
        /// Optional registered font asset id.
        font_asset_id: Option<AssetId>,
        /// Combined 2D affine transformation matrix.
        transform: Affine2D,
        /// Effective opacity (0.0 to 1.0).
        opacity: f32,
        /// Blend mode.
        blend_mode: BlendMode,
    },

    /// Draws a placeholder or rasterized bitmap image.
    DrawImage {
        /// Bounding frame in node-local space.
        rect: Rect,
        /// Asset reference.
        asset_id: AssetId,
        /// Aspect ratio fit mode.
        fit: MediaFit,
        /// Combined 2D affine transformation matrix.
        transform: Affine2D,
        /// Effective opacity (0.0 to 1.0).
        opacity: f32,
        /// Blend mode.
        blend_mode: BlendMode,
    },
}
