//! Pure-Rust text shaping and layout measurement engine using `cosmic-text`.

use crate::geometry::Rect;
use crate::text::error::TextError;
use cosmic_text::{Align, Attrs, Buffer, Family, FontSystem, Metrics, Shaping, Weight, Wrap};
use kadra_doc::TextAlignment;

/// Parameters defining typography formatting, styling, and box constraints for text shaping.
#[derive(Debug, Clone, PartialEq)]
pub struct TextShapingParams<'a> {
    /// Unicode text string content.
    pub text: &'a str,
    /// Desired primary font family name.
    pub font_family: &'a str,
    /// Font size in pixels.
    pub font_size: f64,
    /// Font weight (e.g. 400 = normal, 700 = bold).
    pub font_weight: u16,
    /// Paragraph text alignment.
    pub alignment: TextAlignment,
    /// Additional letter spacing / tracking in pixels.
    pub letter_spacing: f64,
    /// Line height multiplier (e.g. 1.2 or 1.5).
    pub line_height: f64,
    /// Optional container box width constraint for word wrapping.
    pub box_width: Option<f64>,
    /// Optional container box height constraint for clipping/scrolling.
    pub box_height: Option<f64>,
}

impl<'a> Default for TextShapingParams<'a> {
    fn default() -> Self {
        Self {
            text: "",
            font_family: "Noto Sans",
            font_size: 16.0,
            font_weight: 400,
            alignment: TextAlignment::Left,
            letter_spacing: 0.0,
            line_height: 1.2,
            box_width: None,
            box_height: None,
        }
    }
}

/// A shaped and positioned individual glyph ready for rasterization.
#[derive(Debug, Clone, PartialEq)]
pub struct ShapedGlyph {
    /// Cosmic-text cache key identifying the glyph in font caches.
    pub cache_key: cosmic_text::CacheKey,
    /// Horizontal baseline position in local text coordinates.
    pub x: f32,
    /// Vertical baseline position in local text coordinates.
    pub y: f32,
    /// Advanced horizontal width of the glyph in pixels.
    pub width: f32,
}

/// A horizontal line of shaped text resulting from line breaking / layout.
#[derive(Debug, Clone, PartialEq)]
pub struct ShapedLine {
    /// Top boundary of the line in local text coordinates.
    pub line_top: f32,
    /// Baseline vertical offset in local text coordinates.
    pub line_y: f32,
    /// Height of this line in pixels.
    pub line_height: f32,
    /// Shaped glyphs belonging to this line.
    pub glyphs: Vec<ShapedGlyph>,
}

/// Result of deterministic text shaping and measurement.
#[derive(Debug, Clone, PartialEq)]
pub struct ShapedText {
    /// Tight visual bounding box enclosing all positioned glyphs.
    pub bounds: Rect,
    /// Total layout dimensions (considering wrap box width and line heights).
    pub layout_width: f64,
    pub layout_height: f64,
    /// Lines of shaped text with positioned glyphs.
    pub lines: Vec<ShapedLine>,
    /// Total number of visual glyphs shaped.
    pub glyph_count: usize,
    /// True if the text layout is right-to-left (e.g. Arabic, Hebrew).
    pub is_rtl: bool,
    /// True if any requested characters had no matching glyph in any font (fallback missing).
    pub has_missing_glyphs: bool,
}

/// High-level text shaper service.
pub struct TextShaper;

impl TextShaper {
    /// Shapes the provided text string using `cosmic-text` and returns layout metrics.
    pub fn shape(
        font_system: &mut FontSystem,
        params: &TextShapingParams,
    ) -> Result<ShapedText, TextError> {
        let text = params.text;
        if text.is_empty() {
            return Ok(ShapedText {
                bounds: Rect::ZERO,
                layout_width: 0.0,
                layout_height: 0.0,
                lines: Vec::new(),
                glyph_count: 0,
                is_rtl: false,
                has_missing_glyphs: false,
            });
        }

        let font_size = if params.font_size <= 0.0 {
            16.0f32
        } else {
            params.font_size as f32
        };

        let line_height_mult = if params.line_height <= 0.0 {
            1.2f32
        } else {
            params.line_height as f32
        };

        let line_height_px = font_size * line_height_mult;
        let metrics = Metrics::new(font_size, line_height_px);
        let mut buffer = Buffer::new(font_system, metrics);

        if let Some(w) = params.box_width {
            let bw = if w <= 0.0 { 1.0f32 } else { w as f32 };
            buffer.set_size(Some(bw), params.box_height.map(|h| h as f32));
            buffer.set_wrap(Wrap::Word);
        } else {
            buffer.set_size(None, None);
            buffer.set_wrap(Wrap::None);
        }

        let weight = Weight(params.font_weight);
        let align = match params.alignment {
            TextAlignment::Left => Align::Left,
            TextAlignment::Center => Align::Center,
            TextAlignment::Right => Align::Right,
            TextAlignment::Justify => Align::Justified,
        };

        let mut attrs = Attrs::new().weight(weight);
        if !params.font_family.is_empty() {
            attrs = attrs.family(Family::Name(params.font_family));
        }

        buffer.set_text(text, &attrs, Shaping::Advanced, Some(align));
        buffer.shape_until_scroll(font_system, false);

        let mut shaped_lines = Vec::new();
        let mut total_glyphs = 0;
        let mut min_x = f32::INFINITY;
        let mut max_x = f32::NEG_INFINITY;
        let mut min_y = f32::INFINITY;
        let mut max_y = f32::NEG_INFINITY;
        let mut is_rtl = false;
        let mut has_missing = false;

        let mut current_line_top = 0.0f32;

        for run in buffer.layout_runs() {
            let line_top = run.line_top;
            let line_y = run.line_y;
            let line_height = run.line_height;
            current_line_top = line_top + line_height;

            if run.rtl {
                is_rtl = true;
            }

            let mut line_glyphs = Vec::new();

            for glyph in run.glyphs {
                total_glyphs += 1;
                let physical = glyph.physical((0.0, line_y), 1.0);
                let x = glyph.x;
                let y = line_y;
                let w = glyph.w;

                // Check for missing glyph (.notdef glyph_id 0)
                if glyph.glyph_id == 0 {
                    has_missing = true;
                }

                if x < min_x {
                    min_x = x;
                }
                if x + w > max_x {
                    max_x = x + w;
                }
                if line_top < min_y {
                    min_y = line_top;
                }
                if line_top + line_height > max_y {
                    max_y = line_top + line_height;
                }

                line_glyphs.push(ShapedGlyph {
                    cache_key: physical.cache_key,
                    x,
                    y,
                    width: w,
                });
            }

            shaped_lines.push(ShapedLine {
                line_top,
                line_y,
                line_height,
                glyphs: line_glyphs,
            });
        }

        let bounds = if total_glyphs == 0 {
            Rect::ZERO
        } else {
            let bx = if min_x.is_finite() {
                min_x.max(0.0) as f64
            } else {
                0.0
            };
            let by = if min_y.is_finite() {
                min_y.max(0.0) as f64
            } else {
                0.0
            };
            let bw = if max_x > min_x {
                (max_x - min_x) as f64
            } else {
                0.0
            };
            let bh = if max_y > min_y {
                (max_y - min_y) as f64
            } else {
                0.0
            };
            Rect::new(bx, by, bw, bh)
        };

        let layout_width = if let Some(w) = params.box_width {
            w.max(bounds.width)
        } else {
            bounds.width
        };

        let layout_height = (current_line_top as f64).max(bounds.height);

        Ok(ShapedText {
            bounds,
            layout_width,
            layout_height,
            lines: shaped_lines,
            glyph_count: total_glyphs,
            is_rtl,
            has_missing_glyphs: has_missing,
        })
    }
}
