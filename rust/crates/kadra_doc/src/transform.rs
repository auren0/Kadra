//! 2D spatial transformations, coordinates, and bounds.

use crate::anim::Animatable;
use serde::{Deserialize, Serialize};

/// 2D point representation in canvas space.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, Default)]
pub struct Point2D {
    /// X coordinate.
    pub x: f64,
    /// Y coordinate.
    pub y: f64,
}

impl Point2D {
    /// Origin point (0, 0).
    pub const ZERO: Point2D = Point2D { x: 0.0, y: 0.0 };

    /// Creates a new point.
    pub const fn new(x: f64, y: f64) -> Self {
        Self { x, y }
    }

    /// Returns true if both x and y are finite (not NaN, not Infinity).
    pub fn is_finite(&self) -> bool {
        self.x.is_finite() && self.y.is_finite()
    }
}

/// 2D size / dimension representation.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, Default)]
pub struct Size2D {
    /// Width in pixels.
    pub width: f64,
    /// Height in pixels.
    pub height: f64,
}

impl Size2D {
    /// Zero size.
    pub const ZERO: Size2D = Size2D {
        width: 0.0,
        height: 0.0,
    };

    /// Creates a new size.
    pub const fn new(width: f64, height: f64) -> Self {
        Self { width, height }
    }

    /// Returns true if both width and height are finite.
    pub fn is_finite(&self) -> bool {
        self.width.is_finite() && self.height.is_finite()
    }

    /// Returns true if dimensions are strictly positive.
    pub fn is_positive(&self) -> bool {
        self.width > 0.0 && self.height > 0.0
    }
}

/// 2D scale factor along X and Y axes.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Scale2D {
    /// Horizontal scale factor (1.0 = 100%).
    pub x: f64,
    /// Vertical scale factor (1.0 = 100%).
    pub y: f64,
}

impl Scale2D {
    /// Identity scale (1.0, 1.0).
    pub const ONE: Scale2D = Scale2D { x: 1.0, y: 1.0 };

    /// Creates a new scale factor.
    pub const fn new(x: f64, y: f64) -> Self {
        Self { x, y }
    }

    /// Uniform scale along both axes.
    pub const fn uniform(scale: f64) -> Self {
        Self { x: scale, y: scale }
    }

    /// Returns true if both scale factors are finite.
    pub fn is_finite(&self) -> bool {
        self.x.is_finite() && self.y.is_finite()
    }
}

impl Default for Scale2D {
    fn default() -> Self {
        Self::ONE
    }
}

/// Complete 2D transformation defining position, size, scale, rotation, and anchor.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Transform2D {
    /// Position of the anchor point on the canvas (animatable).
    pub position: Animatable<Point2D>,
    /// Natural/unscaled dimensions of the element in pixels.
    pub size: Size2D,
    /// Scale factor applied relative to the anchor (animatable).
    pub scale: Animatable<Scale2D>,
    /// Rotation in degrees around the anchor (animatable).
    pub rotation_deg: Animatable<f64>,
    /// Normalized anchor point inside the element (0.0 .. 1.0).
    /// Defaults to `(0.5, 0.5)` for center-based rotation and scaling.
    pub anchor: Point2D,
}

impl Transform2D {
    /// Standard center anchor point (0.5, 0.5).
    pub const ANCHOR_CENTER: Point2D = Point2D { x: 0.5, y: 0.5 };
    /// Top-left anchor point (0.0, 0.0).
    pub const ANCHOR_TOP_LEFT: Point2D = Point2D { x: 0.0, y: 0.0 };

    /// Creates a transform with position and size, centered anchor, and identity scale/rotation.
    pub fn from_pos_size(position: Point2D, size: Size2D) -> Self {
        Self {
            position: Animatable::from_static(position),
            size,
            scale: Animatable::from_static(Scale2D::ONE),
            rotation_deg: Animatable::from_static(0.0),
            anchor: Self::ANCHOR_CENTER,
        }
    }

    /// Creates a top-left anchored transform.
    pub fn from_pos_size_top_left(position: Point2D, size: Size2D) -> Self {
        Self {
            position: Animatable::from_static(position),
            size,
            scale: Animatable::from_static(Scale2D::ONE),
            rotation_deg: Animatable::from_static(0.0),
            anchor: Self::ANCHOR_TOP_LEFT,
        }
    }
}

impl Default for Transform2D {
    fn default() -> Self {
        Self {
            position: Animatable::from_static(Point2D::ZERO),
            size: Size2D::new(100.0, 100.0),
            scale: Animatable::from_static(Scale2D::ONE),
            rotation_deg: Animatable::from_static(0.0),
            anchor: Self::ANCHOR_CENTER,
        }
    }
}
