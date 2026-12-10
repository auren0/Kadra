//! Errors originating from text shaping, font loading, and glyph rasterization.

use thiserror::Error;

/// Enumeration of possible failures during font management or text shaping.
#[derive(Debug, Error)]
pub enum TextError {
    /// Provided font byte data is empty or structurally corrupt.
    #[error("Corrupt or unsupported font data: {0}")]
    CorruptFont(String),

    /// Requested font was not found in the font manager or database.
    #[error("Font '{0}' not found in registry")]
    FontNotFound(String),

    /// Font asset referenced by ID is missing on disk.
    #[error("Font asset '{0}' is missing from asset store")]
    AssetMissing(String),

    /// File I/O error while reading font data from disk.
    #[error("I/O error while accessing font file: {0}")]
    Io(#[from] std::io::Error),

    /// Storage subsystem error while retrieving asset records.
    #[error("Storage error: {0}")]
    Storage(#[from] kadra_storage::StorageError),

    /// Failure during text shaping or layout execution.
    #[error("Text layout failure: {0}")]
    Layout(String),
}
