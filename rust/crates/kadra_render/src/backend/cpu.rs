//! Pure-Rust deterministic CPU rasterizer backend using `tiny-skia`.

use super::RenderBackend;
use crate::command::DrawCommand;
use crate::error::RenderError;
use crate::geometry::Rect;
use crate::text::FontManager;
use crate::types::{RenderOptions, RenderResult};
use kadra_doc::{BlendMode, ColorRgba, ColorSpace, ShapeFill, ShapeStroke};
use std::f64::consts::PI;
use std::sync::{Arc, Mutex};

/// High-performance, deterministic software CPU rasterizer.
///
/// Built on top of `tiny-skia` for pixel-perfect anti-aliased 2D rendering,
/// alpha blending, and vector path rasterization without requiring a hardware GPU.
pub struct CpuBackend {
    font_manager: Arc<Mutex<FontManager>>,
    swash_cache: cosmic_text::SwashCache,
}

impl std::fmt::Debug for CpuBackend {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("CpuBackend")
            .field("backend", &"cpu-tiny-skia")
            .finish()
    }
}

impl Default for CpuBackend {
    fn default() -> Self {
        Self::new()
    }
}

impl Clone for CpuBackend {
    fn clone(&self) -> Self {
        Self {
            font_manager: Arc::clone(&self.font_manager),
            swash_cache: cosmic_text::SwashCache::new(),
        }
    }
}

impl CpuBackend {
    /// Creates a new CPU rasterizer backend instance with default embedded typography.
    pub fn new() -> Self {
        Self {
            font_manager: Arc::new(Mutex::new(FontManager::new())),
            swash_cache: cosmic_text::SwashCache::new(),
        }
    }

    /// Creates a CPU rasterizer sharing an existing font manager.
    pub fn with_font_manager(font_manager: Arc<Mutex<FontManager>>) -> Self {
        Self {
            font_manager,
            swash_cache: cosmic_text::SwashCache::new(),
        }
    }

    /// Returns a shared reference to the font manager used by this backend.
    pub fn font_manager(&self) -> Arc<Mutex<FontManager>> {
        Arc::clone(&self.font_manager)
    }
}

impl RenderBackend for CpuBackend {
    fn name(&self) -> &'static str {
        "cpu-tiny-skia"
    }

    fn is_gpu(&self) -> bool {
        false
    }

    fn render(
        &mut self,
        commands: &[DrawCommand],
        target_size: (u32, u32),
        _options: &RenderOptions,
    ) -> Result<RenderResult, RenderError> {
        let (width, height) = target_size;
        if width == 0 || height == 0 {
            return Err(RenderError::InvalidDimensions { width, height });
        }

        let mut pixmap = tiny_skia::Pixmap::new(width, height)
            .ok_or(RenderError::InvalidDimensions { width, height })?;

        let mut rendered_count = 0;

        for cmd in commands {
            match cmd {
                DrawCommand::Clear { color } => {
                    let skia_color =
                        tiny_skia::Color::from_rgba8(color.r, color.g, color.b, color.a);
                    pixmap.fill(skia_color);
                }

                DrawCommand::DrawRect {
                    rect,
                    fill,
                    stroke,
                    transform,
                    opacity,
                    blend_mode,
                } => {
                    if !rect.is_positive() {
                        continue;
                    }
                    if let Some(path) = build_rect_path(rect) {
                        let skia_transform = transform.to_tiny_skia_transform()?;
                        render_path(
                            &mut pixmap,
                            &path,
                            fill,
                            stroke.as_ref(),
                            skia_transform,
                            *opacity,
                            *blend_mode,
                        );
                        rendered_count += 1;
                    }
                }

                DrawCommand::DrawRoundedRect {
                    rect,
                    corner_radius,
                    fill,
                    stroke,
                    transform,
                    opacity,
                    blend_mode,
                } => {
                    if !rect.is_positive() {
                        continue;
                    }
                    if let Some(path) = build_rounded_rect_path(rect, *corner_radius) {
                        let skia_transform = transform.to_tiny_skia_transform()?;
                        render_path(
                            &mut pixmap,
                            &path,
                            fill,
                            stroke.as_ref(),
                            skia_transform,
                            *opacity,
                            *blend_mode,
                        );
                        rendered_count += 1;
                    }
                }

                DrawCommand::DrawEllipse {
                    rect,
                    fill,
                    stroke,
                    transform,
                    opacity,
                    blend_mode,
                } => {
                    if !rect.is_positive() {
                        continue;
                    }
                    if let Some(path) = build_ellipse_path(rect) {
                        let skia_transform = transform.to_tiny_skia_transform()?;
                        render_path(
                            &mut pixmap,
                            &path,
                            fill,
                            stroke.as_ref(),
                            skia_transform,
                            *opacity,
                            *blend_mode,
                        );
                        rendered_count += 1;
                    }
                }

                DrawCommand::DrawPolygon {
                    rect,
                    sides,
                    fill,
                    stroke,
                    transform,
                    opacity,
                    blend_mode,
                } => {
                    if !rect.is_positive() || *sides < 3 {
                        continue;
                    }
                    if let Some(path) = build_polygon_path(rect, *sides) {
                        let skia_transform = transform.to_tiny_skia_transform()?;
                        render_path(
                            &mut pixmap,
                            &path,
                            fill,
                            stroke.as_ref(),
                            skia_transform,
                            *opacity,
                            *blend_mode,
                        );
                        rendered_count += 1;
                    }
                }

                DrawCommand::DrawStar {
                    rect,
                    points,
                    inner_radius_ratio,
                    fill,
                    stroke,
                    transform,
                    opacity,
                    blend_mode,
                } => {
                    if !rect.is_positive() || *points < 3 {
                        continue;
                    }
                    if let Some(path) = build_star_path(rect, *points, *inner_radius_ratio) {
                        let skia_transform = transform.to_tiny_skia_transform()?;
                        render_path(
                            &mut pixmap,
                            &path,
                            fill,
                            stroke.as_ref(),
                            skia_transform,
                            *opacity,
                            *blend_mode,
                        );
                        rendered_count += 1;
                    }
                }

                DrawCommand::DrawText {
                    rect,
                    text,
                    font_size,
                    font_family,
                    font_weight,
                    color,
                    alignment,
                    letter_spacing,
                    line_height,
                    font_asset_id: _,
                    transform,
                    opacity,
                    blend_mode,
                } => {
                    if text.is_empty() || *opacity <= 0.0 {
                        continue;
                    }

                    let mut manager_guard = self.font_manager.lock().map_err(|e| {
                        RenderError::RasterizationFailed(format!("FontManager lock poisoned: {e}"))
                    })?;

                    let params = crate::text::TextShapingParams {
                        text,
                        font_family,
                        font_size: *font_size,
                        font_weight: *font_weight,
                        alignment: *alignment,
                        letter_spacing: *letter_spacing,
                        line_height: *line_height,
                        box_width: if rect.width > 0.0 {
                            Some(rect.width)
                        } else {
                            None
                        },
                        box_height: if rect.height > 0.0 {
                            Some(rect.height)
                        } else {
                            None
                        },
                    };

                    let shaped =
                        crate::text::TextShaper::shape(manager_guard.font_system_mut(), &params)
                            .map_err(|e| {
                                RenderError::RasterizationFailed(format!("Text shaping error: {e}"))
                            })?;

                    if shaped.glyph_count == 0 {
                        continue;
                    }

                    let text_w =
                        ((rect.width.max(shaped.layout_width)).ceil() as u32).clamp(1, 8192);
                    let text_h =
                        ((rect.height.max(shaped.layout_height)).ceil() as u32).clamp(1, 8192);

                    let mut text_pixmap = tiny_skia::Pixmap::new(text_w, text_h).ok_or(
                        RenderError::InvalidDimensions {
                            width: text_w,
                            height: text_h,
                        },
                    )?;

                    let base_swash_color =
                        cosmic_text::Color::rgba(color.r, color.g, color.b, color.a);

                    for line in &shaped.lines {
                        for glyph in &line.glyphs {
                            self.swash_cache.with_pixels(
                                manager_guard.font_system_mut(),
                                glyph.cache_key,
                                base_swash_color,
                                |px, py, pixel_color| {
                                    let final_x = glyph.x as i32 + px;
                                    let final_y = glyph.y as i32 + py;

                                    if final_x >= 0
                                        && final_x < text_w as i32
                                        && final_y >= 0
                                        && final_y < text_h as i32
                                    {
                                        let alpha = (pixel_color.a() as u32 * color.a as u32) / 255;
                                        if alpha > 0 {
                                            blend_glyph_pixel(
                                                &mut text_pixmap,
                                                final_x as u32,
                                                final_y as u32,
                                                pixel_color.r(),
                                                pixel_color.g(),
                                                pixel_color.b(),
                                                alpha as u8,
                                            );
                                        }
                                    }
                                },
                            );
                        }
                    }
                    let skia_transform = transform.to_tiny_skia_transform()?;

                    let paint = tiny_skia::Paint {
                        shader: tiny_skia::Pattern::new(
                            text_pixmap.as_ref(),
                            tiny_skia::SpreadMode::Pad,
                            tiny_skia::FilterQuality::Bilinear,
                            *opacity,
                            tiny_skia::Transform::identity(),
                        ),
                        blend_mode: map_blend_mode(*blend_mode),
                        anti_alias: true,
                        force_hq_pipeline: false,
                        colorspace: tiny_skia::ColorSpace::default(),
                    };

                    if let Some(rect) =
                        tiny_skia::Rect::from_xywh(0.0, 0.0, text_w as f32, text_h as f32)
                    {
                        let path = tiny_skia::PathBuilder::from_rect(rect);
                        pixmap.fill_path(
                            &path,
                            &paint,
                            tiny_skia::FillRule::Winding,
                            skia_transform,
                            None,
                        );
                        rendered_count += 1;
                    }
                }

                DrawCommand::DrawImage {
                    rect,
                    transform,
                    opacity,
                    blend_mode,
                    ..
                } => {
                    // Bitmap asset image rendering placeholder for P4-01
                    if rect.is_positive() {
                        if let Some(path) = build_rect_path(rect) {
                            let skia_transform = transform.to_tiny_skia_transform()?;
                            let fill = ShapeFill::Solid {
                                color: ColorRgba::rgba(120, 120, 140, 180),
                            };
                            let stroke = ShapeStroke {
                                color: ColorRgba::rgba(80, 80, 100, 255),
                                width: 2.0,
                            };
                            render_path(
                                &mut pixmap,
                                &path,
                                &fill,
                                Some(&stroke),
                                skia_transform,
                                *opacity,
                                *blend_mode,
                            );
                            rendered_count += 1;
                        }
                    }
                }
            }
        }

        // Return standard demultiplied RGBA8 bytes
        let data = pixmap.take_demultiplied();
        RenderResult::new(width, height, data, ColorSpace::Srgb, rendered_count)
    }
}

fn build_rect_path(rect: &Rect) -> Option<tiny_skia::Path> {
    let skia_rect = tiny_skia::Rect::from_xywh(
        rect.x as f32,
        rect.y as f32,
        rect.width as f32,
        rect.height as f32,
    )?;
    Some(tiny_skia::PathBuilder::from_rect(skia_rect))
}

fn build_rounded_rect_path(rect: &Rect, corner_radius: f64) -> Option<tiny_skia::Path> {
    let max_radius = (rect.width / 2.0).min(rect.height / 2.0);
    let r = corner_radius.clamp(0.0, max_radius) as f32;

    if r <= 0.0 {
        return build_rect_path(rect);
    }

    let x = rect.x as f32;
    let y = rect.y as f32;
    let w = rect.width as f32;
    let h = rect.height as f32;

    // Cubic-bezier constant for 90-degree circular arcs: kappa = 4/3 * (sqrt(2) - 1)
    let d = r * 0.552_284_8;

    let mut pb = tiny_skia::PathBuilder::new();
    pb.move_to(x + r, y);
    pb.line_to(x + w - r, y);
    pb.cubic_to(x + w - r + d, y, x + w, y + r - d, x + w, y + r);
    pb.line_to(x + w, y + h - r);
    pb.cubic_to(x + w, y + h - r + d, x + w - r + d, y + h, x + w - r, y + h);
    pb.line_to(x + r, y + h);
    pb.cubic_to(x + r - d, y + h, x, y + h - r + d, x, y + h - r);
    pb.line_to(x, y + r);
    pb.cubic_to(x, y + r - d, x + r - d, y, x + r, y);
    pb.close();

    pb.finish()
}

fn build_ellipse_path(rect: &Rect) -> Option<tiny_skia::Path> {
    let skia_rect = tiny_skia::Rect::from_xywh(
        rect.x as f32,
        rect.y as f32,
        rect.width as f32,
        rect.height as f32,
    )?;
    tiny_skia::PathBuilder::from_oval(skia_rect)
}

fn build_polygon_path(rect: &Rect, sides: u32) -> Option<tiny_skia::Path> {
    let cx = (rect.x + rect.width / 2.0) as f32;
    let cy = (rect.y + rect.height / 2.0) as f32;
    let rx = (rect.width / 2.0) as f32;
    let ry = (rect.height / 2.0) as f32;

    let mut pb = tiny_skia::PathBuilder::new();
    let angle_step = 2.0 * PI / (sides as f64);

    for i in 0..sides {
        let angle = -PI / 2.0 + (i as f64) * angle_step;
        let px = cx + rx * (angle.cos() as f32);
        let py = cy + ry * (angle.sin() as f32);

        if i == 0 {
            pb.move_to(px, py);
        } else {
            pb.line_to(px, py);
        }
    }
    pb.close();
    pb.finish()
}

fn build_star_path(rect: &Rect, points: u32, inner_radius_ratio: f64) -> Option<tiny_skia::Path> {
    let cx = (rect.x + rect.width / 2.0) as f32;
    let cy = (rect.y + rect.height / 2.0) as f32;
    let rx_outer = (rect.width / 2.0) as f32;
    let ry_outer = (rect.height / 2.0) as f32;

    let ratio = inner_radius_ratio.clamp(0.05, 0.95) as f32;
    let rx_inner = rx_outer * ratio;
    let ry_inner = ry_outer * ratio;

    let mut pb = tiny_skia::PathBuilder::new();
    let total_vertices = points * 2;
    let angle_step = 2.0 * PI / (total_vertices as f64);

    for i in 0..total_vertices {
        let angle = -PI / 2.0 + (i as f64) * angle_step;
        let is_outer = i % 2 == 0;
        let (rx, ry) = if is_outer {
            (rx_outer, ry_outer)
        } else {
            (rx_inner, ry_inner)
        };

        let px = cx + rx * (angle.cos() as f32);
        let py = cy + ry * (angle.sin() as f32);

        if i == 0 {
            pb.move_to(px, py);
        } else {
            pb.line_to(px, py);
        }
    }
    pb.close();
    pb.finish()
}

fn render_path(
    pixmap: &mut tiny_skia::Pixmap,
    path: &tiny_skia::Path,
    fill: &ShapeFill,
    stroke: Option<&ShapeStroke>,
    transform: tiny_skia::Transform,
    opacity: f32,
    blend_mode: BlendMode,
) {
    let skia_blend = map_blend_mode(blend_mode);

    // 1. Fill pass
    match fill {
        ShapeFill::Solid { color } => {
            let eff_alpha = ((color.a as f32 / 255.0) * opacity).clamp(0.0, 1.0);
            if eff_alpha > 0.0 {
                let mut paint = tiny_skia::Paint::default();
                paint.set_color_rgba8(color.r, color.g, color.b, (eff_alpha * 255.0).round() as u8);
                paint.blend_mode = skia_blend;
                paint.anti_alias = true;

                pixmap.fill_path(path, &paint, tiny_skia::FillRule::Winding, transform, None);
            }
        }
        ShapeFill::None => {}
    }

    // 2. Stroke pass
    if let Some(s) = stroke {
        let eff_alpha = ((s.color.a as f32 / 255.0) * opacity).clamp(0.0, 1.0);
        if eff_alpha > 0.0 && s.width > 0.0 {
            let mut paint = tiny_skia::Paint::default();
            paint.set_color_rgba8(
                s.color.r,
                s.color.g,
                s.color.b,
                (eff_alpha * 255.0).round() as u8,
            );
            paint.blend_mode = skia_blend;
            paint.anti_alias = true;

            let skia_stroke = tiny_skia::Stroke {
                width: s.width as f32,
                line_cap: tiny_skia::LineCap::Round,
                line_join: tiny_skia::LineJoin::Round,
                ..Default::default()
            };

            pixmap.stroke_path(path, &paint, &skia_stroke, transform, None);
        }
    }
}

fn map_blend_mode(mode: BlendMode) -> tiny_skia::BlendMode {
    match mode {
        BlendMode::Normal => tiny_skia::BlendMode::SourceOver,
        BlendMode::Multiply => tiny_skia::BlendMode::Multiply,
        BlendMode::Screen => tiny_skia::BlendMode::Screen,
        BlendMode::Overlay => tiny_skia::BlendMode::Overlay,
        BlendMode::Darken => tiny_skia::BlendMode::Darken,
        BlendMode::Lighten => tiny_skia::BlendMode::Lighten,
        BlendMode::ColorDodge => tiny_skia::BlendMode::ColorDodge,
        BlendMode::ColorBurn => tiny_skia::BlendMode::ColorBurn,
        BlendMode::HardLight => tiny_skia::BlendMode::HardLight,
        BlendMode::SoftLight => tiny_skia::BlendMode::SoftLight,
        BlendMode::Difference => tiny_skia::BlendMode::Difference,
        BlendMode::Exclusion => tiny_skia::BlendMode::Exclusion,
    }
}

fn blend_glyph_pixel(pixmap: &mut tiny_skia::Pixmap, x: u32, y: u32, r: u8, g: u8, b: u8, a: u8) {
    if a == 0 {
        return;
    }
    let width = pixmap.width();
    let pixels = pixmap.pixels_mut();
    let idx = (y * width + x) as usize;
    if idx < pixels.len() {
        let dst = pixels[idx];
        let dst_r = dst.red() as u32;
        let dst_g = dst.green() as u32;
        let dst_b = dst.blue() as u32;
        let dst_a = dst.alpha() as u32;

        let src_a = a as u32;
        let src_r = (r as u32 * src_a + 127) / 255;
        let src_g = (g as u32 * src_a + 127) / 255;
        let src_b = (b as u32 * src_a + 127) / 255;

        let inv_src_a = 255 - src_a;

        let out_r = src_r + (dst_r * inv_src_a + 127) / 255;
        let out_g = src_g + (dst_g * inv_src_a + 127) / 255;
        let out_b = src_b + (dst_b * inv_src_a + 127) / 255;
        let out_a = src_a + (dst_a * inv_src_a + 127) / 255;

        if let Some(out_pixel) = tiny_skia::PremultipliedColorU8::from_rgba(
            out_r.min(out_a).min(255) as u8,
            out_g.min(out_a).min(255) as u8,
            out_b.min(out_a).min(255) as u8,
            out_a.min(255) as u8,
        ) {
            pixels[idx] = out_pixel;
        }
    }
}
