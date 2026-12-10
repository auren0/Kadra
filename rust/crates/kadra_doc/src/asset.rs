//! Content-addressed asset metadata and registry.

use crate::id::AssetId;
use crate::time::TimeMicros;
use serde::{Deserialize, Serialize};

/// Type of media asset stored in or referenced by the project.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AssetKind {
    /// Bitmap image (PNG, JPEG, WebP, AVIF, TIFF).
    Image,
    /// Video clip (MP4, WebM, MOV).
    Video,
    /// Audio file (WAV, MP3, AAC, Opus, FLAC).
    Audio,
    /// Vector graphic (SVG).
    Svg,
    /// Custom typography font file (TTF, OTF, WOFF2).
    Font,
    /// Generic or unclassified file asset.
    Other,
}

/// Additional dimensional, duration, and MIME metadata for an asset.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, Default)]
pub struct AssetMetadata {
    /// Width in pixels (for image/video/svg).
    pub width: Option<u32>,
    /// Height in pixels (for image/video/svg).
    pub height: Option<u32>,
    /// Total duration in microseconds (for video/audio).
    pub duration: Option<TimeMicros>,
    /// MIME type string (e.g. "image/png", "video/mp4").
    pub mime_type: Option<String>,
}

/// An imported asset entry registered in the project.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AssetEntry {
    /// Unique identifier for this asset.
    pub id: AssetId,
    /// Human-readable display name (e.g. original filename).
    pub name: String,
    /// Content hash (BLAKE3 or SHA-256) for content addressing and deduplication.
    pub hash: String,
    /// Kind of asset.
    pub kind: AssetKind,
    /// Standard file extension without leading dot (e.g. "png", "mp4").
    pub file_extension: String,
    /// Size of raw file in bytes.
    pub byte_size: u64,
    /// Media-specific metadata.
    pub metadata: AssetMetadata,
}

impl AssetEntry {
    /// Creates a new asset entry.
    pub fn new(
        id: impl Into<AssetId>,
        name: impl Into<String>,
        hash: impl Into<String>,
        kind: AssetKind,
        file_extension: impl Into<String>,
        byte_size: u64,
    ) -> Self {
        Self {
            id: id.into(),
            name: name.into(),
            hash: hash.into(),
            kind,
            file_extension: file_extension.into(),
            byte_size,
            metadata: AssetMetadata::default(),
        }
    }
}
