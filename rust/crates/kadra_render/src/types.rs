//! Options, context, and output structures for rendering operations.

use kadra_doc::{CanvasSpec, ColorRgba, ColorSpace, Size2D, TimeMicros};
use serde::{Deserialize, Serialize};

/// Configuration options controlling how a scene or project is rendered.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RenderOptions {
    /// Timestamp at which to evaluate animated properties and active time ranges.
    /// Defaults to `TimeMicros::ZERO`.
    pub time: TimeMicros,

    /// Optional override for output dimensions (e.g. for generating thumbnails or zoom levels).
    /// If `None`, dimensions are taken from the `CanvasSpec`.
    pub viewport_size: Option<Size2D>,

    /// Optional override for the background color of the canvas.
    /// If `None`, `CanvasSpec.background_color` is used.
    pub background_color_override: Option<ColorRgba>,

    /// Global scale factor applied to the render target (e.g. 2.0 for Retina / HiDPI).
    /// Defaults to 1.0.
    pub scale_factor: f64,

    /// Whether nodes marked with `is_visible == false` should be rendered.
    /// Defaults to `false`.
    pub draw_invisible_nodes: bool,
}

impl Default for RenderOptions {
    fn default() -> Self {
        Self {
            time: TimeMicros::ZERO,
            viewport_size: None,
            background_color_override: None,
            scale_factor: 1.0,
            draw_invisible_nodes: false,
        }
    }
}

impl RenderOptions {
    /// Creates options for evaluating a scene at a specific timestamp.
    pub fn at_time(time: TimeMicros) -> Self {
        Self {
            time,
            ..Default::default()
        }
    }

    /// Creates options for generating a scaled thumbnail.
    pub fn thumbnail(width: f64, height: f64) -> Self {
        Self {
            viewport_size: Some(Size2D::new(width, height)),
            ..Default::default()
        }
    }
}

/// The result of a successful scene rendering operation containing raw RGBA pixel data.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RenderResult {
    /// Width of the rendered image in pixels.
    pub width: u32,

    /// Height of the rendered image in pixels.
    pub height: u32,

    /// Raw 8-bit RGBA pixel buffer (4 bytes per pixel: [R, G, B, A]).
    /// Length is guaranteed to equal `width * height * 4`.
    pub data: Vec<u8>,

    /// Color space of the pixel data (e.g. `ColorSpace::Srgb`).
    pub color_space: ColorSpace,

    /// Total count of visual nodes actually processed and drawn.
    pub rendered_nodes_count: usize,
}

impl RenderResult {
    /// Creates a new render result, validating that data length matches dimensions.
    pub fn new(
        width: u32,
        height: u32,
        data: Vec<u8>,
        color_space: ColorSpace,
        rendered_nodes_count: usize,
    ) -> Result<Self, crate::error::RenderError> {
        let expected_len = (width as usize)
            .checked_mul(height as usize)
            .and_then(|pixels| pixels.checked_mul(4))
            .ok_or(crate::error::RenderError::InvalidDimensions { width, height })?;

        if data.len() != expected_len {
            return Err(crate::error::RenderError::RasterizationFailed(format!(
                "Pixel buffer length mismatch: expected {expected_len} bytes for {width}x{height}, got {} bytes",
                data.len()
            )));
        }

        Ok(Self {
            width,
            height,
            data,
            color_space,
            rendered_nodes_count,
        })
    }

    /// Retrieves the RGBA color of the pixel at coordinate `(x, y)`.
    /// Returns `None` if coordinates are out of bounds.
    pub fn get_pixel(&self, x: u32, y: u32) -> Option<ColorRgba> {
        if x >= self.width || y >= self.height {
            return None;
        }
        let offset = (y as usize * self.width as usize + x as usize) * 4;
        Some(ColorRgba::rgba(
            self.data[offset],
            self.data[offset + 1],
            self.data[offset + 2],
            self.data[offset + 3],
        ))
    }

    /// Returns a slice of the raw pixel bytes.
    pub fn pixel_slice(&self) -> &[u8] {
        &self.data
    }
}

/// Execution context tracking canvas metadata and options during rendering.
#[derive(Debug, Clone)]
pub struct RenderContext<'a> {
    /// Canvas specification of the scene or project.
    pub spec: &'a CanvasSpec,

    /// Active rendering options.
    pub options: &'a RenderOptions,

    /// Effective canvas width in pixels.
    pub width: u32,

    /// Effective canvas height in pixels.
    pub height: u32,

    /// Effective background color.
    pub background_color: ColorRgba,
}

impl<'a> RenderContext<'a> {
    /// Creates a render context from specification and options.
    pub fn new(
        spec: &'a CanvasSpec,
        options: &'a RenderOptions,
    ) -> Result<Self, crate::error::RenderError> {
        let (width, height) = if let Some(viewport) = options.viewport_size {
            if !viewport.is_positive() || !viewport.is_finite() {
                return Err(crate::error::RenderError::InvalidDimensions {
                    width: viewport.width as u32,
                    height: viewport.height as u32,
                });
            }
            (
                viewport.width.round() as u32,
                viewport.height.round() as u32,
            )
        } else {
            (spec.width, spec.height)
        };

        if width == 0 || height == 0 {
            return Err(crate::error::RenderError::InvalidDimensions { width, height });
        }

        let background_color = options
            .background_color_override
            .unwrap_or(spec.background_color);

        Ok(Self {
            spec,
            options,
            width,
            height,
            background_color,
        })
    }
}
