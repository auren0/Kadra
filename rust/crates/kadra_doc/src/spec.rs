//! Canvas specifications, color models, and project mode settings.

use crate::time::FrameRate;
use serde::{Deserialize, Serialize};

/// 8-bit RGBA color representation.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct ColorRgba {
    /// Red component (0–255).
    pub r: u8,
    /// Green component (0–255).
    pub g: u8,
    /// Blue component (0–255).
    pub b: u8,
    /// Alpha component (0–255, 255 = fully opaque).
    pub a: u8,
}

impl ColorRgba {
    /// Pure white (fully opaque).
    pub const WHITE: ColorRgba = ColorRgba {
        r: 255,
        g: 255,
        b: 255,
        a: 255,
    };
    /// Pure black (fully opaque).
    pub const BLACK: ColorRgba = ColorRgba {
        r: 0,
        g: 0,
        b: 0,
        a: 255,
    };
    /// Fully transparent black.
    pub const TRANSPARENT: ColorRgba = ColorRgba {
        r: 0,
        g: 0,
        b: 0,
        a: 0,
    };

    /// Creates a new RGBA color.
    pub const fn rgba(r: u8, g: u8, b: u8, a: u8) -> Self {
        Self { r, g, b, a }
    }

    /// Creates an opaque RGB color with alpha = 255.
    pub const fn rgb(r: u8, g: u8, b: u8) -> Self {
        Self { r, g, b, a: 255 }
    }

    /// Converts to normalized `[f32; 4]` RGBA in 0.0 .. 1.0 range.
    pub fn to_normalized_f32(&self) -> [f32; 4] {
        [
            self.r as f32 / 255.0,
            self.g as f32 / 255.0,
            self.b as f32 / 255.0,
            self.a as f32 / 255.0,
        ]
    }

    /// Formats as standard `#RRGGBBAA` hex string.
    pub fn to_hex_string(&self) -> String {
        format!("#{:02X}{:02X}{:02X}{:02X}", self.r, self.g, self.b, self.a)
    }
}

impl Default for ColorRgba {
    fn default() -> Self {
        Self::BLACK
    }
}

/// Supported color spaces for canvas compositing.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum ColorSpace {
    /// Standard sRGB gamut (default for web and standard video).
    #[default]
    Srgb,
    /// Apple Display P3 wide color gamut.
    DisplayP3,
}

/// Project mode determining default behavior and UI presentation.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum ProjectMode {
    /// Static or animated graphic design (Canva-style multi-page canvas).
    #[default]
    Design,
    /// Timeline-centric video and audio editing (InShot-style multi-track).
    Video,
    /// Hybrid composition combining pages and timeline clips.
    Hybrid,
}

/// Canvas dimensions, timing, and audio/color settings for a project.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CanvasSpec {
    /// Canvas width in pixels (must be > 0).
    pub width: u32,
    /// Canvas height in pixels (must be > 0).
    pub height: u32,
    /// Timeline frame rate.
    pub frame_rate: FrameRate,
    /// Working color space.
    pub color_space: ColorSpace,
    /// Audio master sample rate (Hz, typically 44100 or 48000).
    pub sample_rate: u32,
    /// Primary workflow mode.
    pub mode: ProjectMode,
    /// Background fill color for the canvas.
    pub background_color: ColorRgba,
}

impl CanvasSpec {
    /// Standard 1080p full HD video preset (1920x1080 @ 30 FPS).
    pub fn video_1080p_30() -> Self {
        Self {
            width: 1920,
            height: 1080,
            frame_rate: FrameRate::fps_30(),
            color_space: ColorSpace::Srgb,
            sample_rate: 48000,
            mode: ProjectMode::Video,
            background_color: ColorRgba::BLACK,
        }
    }

    /// Standard 1080p full HD video preset @ 60 FPS.
    pub fn video_1080p_60() -> Self {
        Self {
            width: 1920,
            height: 1080,
            frame_rate: FrameRate::fps_60(),
            color_space: ColorSpace::Srgb,
            sample_rate: 48000,
            mode: ProjectMode::Video,
            background_color: ColorRgba::BLACK,
        }
    }

    /// Vertical short-form video preset (1080x1920 @ 30 FPS, Reels/Shorts/TikTok).
    pub fn video_vertical_1080x1920() -> Self {
        Self {
            width: 1080,
            height: 1920,
            frame_rate: FrameRate::fps_30(),
            color_space: ColorSpace::Srgb,
            sample_rate: 48000,
            mode: ProjectMode::Video,
            background_color: ColorRgba::BLACK,
        }
    }

    /// Square social post design preset (1080x1080).
    pub fn design_square_1080() -> Self {
        Self {
            width: 1080,
            height: 1080,
            frame_rate: FrameRate::fps_30(),
            color_space: ColorSpace::Srgb,
            sample_rate: 48000,
            mode: ProjectMode::Design,
            background_color: ColorRgba::WHITE,
        }
    }
}

impl Default for CanvasSpec {
    fn default() -> Self {
        Self::design_square_1080()
    }
}
