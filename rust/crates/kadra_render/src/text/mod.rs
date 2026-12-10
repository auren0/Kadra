//! Deterministic text shaping, font management, and typography rendering subsystem.
//!
//! Powered by `cosmic-text` and pure-Rust font rasterization. Provides layout,
//! multi-language bidi handling, word wrapping, alignment, and glyph metrics
//! with zero external system-font drift.

pub mod error;
pub mod font_manager;
pub mod shaper;

pub use error::TextError;
pub use font_manager::{FontManager, LoadedFontInfo, ResolvedFont};
pub use shaper::{ShapedGlyph, ShapedLine, ShapedText, TextShaper, TextShapingParams};
