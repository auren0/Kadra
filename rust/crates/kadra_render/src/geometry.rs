//! 2D affine transformations, matrix math, coordinate conversions, and bounding rectangles.

use crate::error::RenderError;
use kadra_doc::{NodeId, Point2D, Size2D};

/// 2D Affine Transformation Matrix representing translation, scale, rotation, and skew.
///
/// Matrix layout:
/// ```text
/// | a   c  tx |
/// | b   d  ty |
/// | 0   0   1 |
/// ```
/// A coordinate (x, y) is mapped to:
/// - x' = a * x + c * y + tx
/// - y' = b * x + d * y + ty
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Affine2D {
    /// Horizontal scale / cosine component.
    pub a: f64,
    /// Vertical shear / sine component.
    pub b: f64,
    /// Horizontal shear / -sine component.
    pub c: f64,
    /// Vertical scale / cosine component.
    pub d: f64,
    /// Horizontal translation in pixels.
    pub tx: f64,
    /// Vertical translation in pixels.
    pub ty: f64,
}

impl Default for Affine2D {
    fn default() -> Self {
        Self::IDENTITY
    }
}

impl Affine2D {
    /// The identity transformation matrix (preserves coordinates).
    pub const IDENTITY: Self = Self {
        a: 1.0,
        b: 0.0,
        c: 0.0,
        d: 1.0,
        tx: 0.0,
        ty: 0.0,
    };

    /// Creates an affine transform with arbitrary matrix components.
    pub const fn new(a: f64, b: f64, c: f64, d: f64, tx: f64, ty: f64) -> Self {
        Self { a, b, c, d, tx, ty }
    }

    /// Creates a pure translation transform.
    pub const fn from_translation(tx: f64, ty: f64) -> Self {
        Self {
            a: 1.0,
            b: 0.0,
            c: 0.0,
            d: 1.0,
            tx,
            ty,
        }
    }

    /// Creates a pure scale transform.
    pub const fn from_scale(sx: f64, sy: f64) -> Self {
        Self {
            a: sx,
            b: 0.0,
            c: 0.0,
            d: sy,
            tx: 0.0,
            ty: 0.0,
        }
    }

    /// Creates a rotation transform around the origin given an angle in radians.
    pub fn from_rotation_rad(radians: f64) -> Self {
        let cos = radians.cos();
        let sin = radians.sin();
        Self {
            a: cos,
            b: sin,
            c: -sin,
            d: cos,
            tx: 0.0,
            ty: 0.0,
        }
    }

    /// Creates a rotation transform around the origin given an angle in degrees.
    pub fn from_rotation_deg(degrees: f64) -> Self {
        Self::from_rotation_rad(degrees.to_radians())
    }

    /// Multiplies `self` by `other` (computes `self * other`).
    /// In graphics, `self * other` applies transformation `other` first, then `self`.
    pub fn multiply(&self, other: &Self) -> Self {
        Self {
            a: self.a * other.a + self.c * other.b,
            b: self.b * other.a + self.d * other.b,
            c: self.a * other.c + self.c * other.d,
            d: self.b * other.c + self.d * other.d,
            tx: self.a * other.tx + self.c * other.ty + self.tx,
            ty: self.b * other.tx + self.d * other.ty + self.ty,
        }
    }

    /// Transforms a 2D point from source space into target space.
    pub fn transform_point(&self, point: Point2D) -> Point2D {
        Point2D::new(
            self.a * point.x + self.c * point.y + self.tx,
            self.b * point.x + self.d * point.y + self.ty,
        )
    }

    /// Computes the inverse of this affine transform matrix, if non-singular.
    pub fn inverse(&self) -> Option<Self> {
        let det = self.a * self.d - self.b * self.c;
        if !det.is_finite() || det.abs() < 1e-12 {
            return None;
        }
        let inv_det = 1.0 / det;
        let inv = Self {
            a: self.d * inv_det,
            b: -self.b * inv_det,
            c: -self.c * inv_det,
            d: self.a * inv_det,
            tx: (self.c * self.ty - self.d * self.tx) * inv_det,
            ty: (self.b * self.tx - self.a * self.ty) * inv_det,
        };
        if inv.is_finite() {
            Some(inv)
        } else {
            None
        }
    }

    /// Returns `true` if all six matrix coefficients are finite (not NaN, not Infinity).
    pub fn is_finite(&self) -> bool {
        self.a.is_finite()
            && self.b.is_finite()
            && self.c.is_finite()
            && self.d.is_finite()
            && self.tx.is_finite()
            && self.ty.is_finite()
    }

    /// Converts this transform into a `tiny_skia::Transform` matrix.
    pub fn to_tiny_skia_transform(&self) -> Result<tiny_skia::Transform, RenderError> {
        if !self.is_finite() {
            return Err(RenderError::RasterizationFailed(
                "Cannot convert non-finite Affine2D to tiny-skia transform".to_string(),
            ));
        }

        Ok(tiny_skia::Transform::from_row(
            self.a as f32,
            self.b as f32,
            self.c as f32,
            self.d as f32,
            self.tx as f32,
            self.ty as f32,
        ))
    }

    /// Computes the local transform matrix for a `Transform2D` evaluated at a specific point in time.
    ///
    /// Transformation pipeline:
    /// 1. Shift origin to local anchor: `T(-anchor_px.x, -anchor_px.y)`
    /// 2. Scale relative to anchor: `S(scale.x, scale.y)`
    /// 3. Rotate around anchor: `R(rotation_deg)`
    /// 4. Translate to world canvas position: `T(pos.x, pos.y)`
    pub fn from_node_transform(
        position: Point2D,
        size: Size2D,
        scale: kadra_doc::Scale2D,
        rotation_deg: f64,
        anchor: Point2D,
        node_id: Option<&NodeId>,
    ) -> Result<Self, RenderError> {
        let dummy_id = NodeId::new("unknown");
        let id = node_id.unwrap_or(&dummy_id);

        if !position.is_finite() {
            return Err(RenderError::NonFiniteTransform {
                node_id: id.clone(),
                field: "position",
            });
        }
        if !size.is_finite() {
            return Err(RenderError::NonFiniteTransform {
                node_id: id.clone(),
                field: "size",
            });
        }
        if !scale.is_finite() {
            return Err(RenderError::NonFiniteTransform {
                node_id: id.clone(),
                field: "scale",
            });
        }
        if !rotation_deg.is_finite() {
            return Err(RenderError::NonFiniteTransform {
                node_id: id.clone(),
                field: "rotation_deg",
            });
        }
        if !anchor.is_finite() {
            return Err(RenderError::NonFiniteTransform {
                node_id: id.clone(),
                field: "anchor",
            });
        }

        let anchor_px_x = anchor.x * size.width;
        let anchor_px_y = anchor.y * size.height;

        // M = T(pos) * R(rot) * S(scale) * T(-anchor_px)
        let t_pos = Self::from_translation(position.x, position.y);
        let r_rot = Self::from_rotation_deg(rotation_deg);
        let s_scale = Self::from_scale(scale.x, scale.y);
        let t_anchor = Self::from_translation(-anchor_px_x, -anchor_px_y);

        let m = t_pos
            .multiply(&r_rot)
            .multiply(&s_scale)
            .multiply(&t_anchor);

        if !m.is_finite() {
            return Err(RenderError::NonFiniteTransform {
                node_id: id.clone(),
                field: "combined_matrix",
            });
        }

        Ok(m)
    }
}

/// 2D axis-aligned bounding rectangle.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Rect {
    /// Left coordinate.
    pub x: f64,
    /// Top coordinate.
    pub y: f64,
    /// Width in pixels.
    pub width: f64,
    /// Height in pixels.
    pub height: f64,
}

impl Rect {
    /// Zero-sized rectangle at the origin.
    pub const ZERO: Self = Self::new(0.0, 0.0, 0.0, 0.0);

    /// Creates a rectangle.
    pub const fn new(x: f64, y: f64, width: f64, height: f64) -> Self {
        Self {
            x,
            y,
            width,
            height,
        }
    }

    /// Creates a rectangle from size at origin (0, 0).
    pub const fn from_size(size: Size2D) -> Self {
        Self {
            x: 0.0,
            y: 0.0,
            width: size.width,
            height: size.height,
        }
    }

    /// Returns the right boundary coordinate (x + width).
    pub fn right(&self) -> f64 {
        self.x + self.width
    }

    /// Returns the bottom boundary coordinate (y + height).
    pub fn bottom(&self) -> f64 {
        self.y + self.height
    }

    /// Returns `true` if width and height are strictly positive.
    pub fn is_positive(&self) -> bool {
        self.width > 0.0 && self.height > 0.0
    }

    /// Computes the minimal axis-aligned bounding box enclosing all supplied points.
    pub fn from_points(pts: &[Point2D]) -> Self {
        if pts.is_empty() {
            return Self::new(0.0, 0.0, 0.0, 0.0);
        }
        let mut min_x = pts[0].x;
        let mut max_x = pts[0].x;
        let mut min_y = pts[0].y;
        let mut max_y = pts[0].y;
        for p in &pts[1..] {
            if p.x < min_x {
                min_x = p.x;
            }
            if p.x > max_x {
                max_x = p.x;
            }
            if p.y < min_y {
                min_y = p.y;
            }
            if p.y > max_y {
                max_y = p.y;
            }
        }
        Self::new(min_x, min_y, max_x - min_x, max_y - min_y)
    }

    /// Checks if a point lies within or on the boundaries of this rectangle.
    pub fn contains_point(&self, point: Point2D) -> bool {
        point.x >= self.x
            && point.x <= self.right()
            && point.y >= self.y
            && point.y <= self.bottom()
    }

    /// Computes the center point of this rectangle.
    pub fn center(&self) -> Point2D {
        Point2D::new(self.x + self.width / 2.0, self.y + self.height / 2.0)
    }

    /// Computes the bounding box enclosing both `self` and `other`.
    pub fn union(&self, other: &Self) -> Self {
        let min_x = self.x.min(other.x);
        let min_y = self.y.min(other.y);
        let max_x = self.right().max(other.right());
        let max_y = self.bottom().max(other.bottom());
        Self::new(min_x, min_y, max_x - min_x, max_y - min_y)
    }

    /// Checks if this rectangle intersects with `other`.
    pub fn intersects(&self, other: &Self) -> bool {
        self.x <= other.right()
            && self.right() >= other.x
            && self.y <= other.bottom()
            && self.bottom() >= other.y
    }

    /// Checks if this rectangle completely encloses `other`.
    pub fn contains_rect(&self, other: &Self) -> bool {
        other.x >= self.x
            && other.right() <= self.right()
            && other.y >= self.y
            && other.bottom() <= self.bottom()
    }
}
