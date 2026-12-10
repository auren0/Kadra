//! Error types for Kadra storage operations.

use kadra_doc::id::ProjectId;
use thiserror::Error;

/// Storage errors emitted by project persistence, SQLite WAL, and asset management.
#[derive(Error, Debug)]
pub enum StorageError {
    /// SQLite database engine error.
    #[error("Database error: {0}")]
    Sqlite(#[from] rusqlite::Error),

    /// JSON serialization or deserialization error.
    #[error("Serialization error: {0}")]
    Json(#[from] serde_json::Error),

    /// File system or I/O error.
    #[error("I/O error: {0}")]
    Io(#[from] std::io::Error),

    /// The requested project was not found in the database.
    #[error("Project '{0}' not found")]
    ProjectNotFound(String),

    /// The requested snapshot for the project was not found.
    #[error("Snapshot {snapshot_index} for project '{project_id}' not found")]
    SnapshotNotFound {
        /// Project identifier.
        project_id: String,
        /// Snapshot sequence index.
        snapshot_index: u64,
    },

    /// The document schema version is not supported by this build.
    #[error("Unsupported schema version {version} (maximum supported: {max_supported})")]
    UnsupportedSchemaVersion {
        /// Declared schema version in document.
        version: u32,
        /// Maximum supported version.
        max_supported: u32,
    },

    /// Document failed domain validation rules.
    #[error("Validation failed: {0}")]
    ValidationError(#[from] kadra_doc::validation::ValidationError),

    /// Document operation error.
    #[error("Document operation error: {0}")]
    OpError(#[from] kadra_doc::op::OpError),

    /// Path traversal security violation.
    #[error("Path traversal forbidden: {0}")]
    PathTraversal(String),

    /// Invalid asset path or structure.
    #[error("Invalid asset path: {0}")]
    InvalidAssetPath(String),

    /// Invalid or unsupported asset media format.
    #[error("Invalid asset data or unsupported format: {0}")]
    InvalidAssetData(String),

    /// Asset referenced in database is missing from storage disk.
    #[error("Asset '{id}' file not found at path: {path}")]
    AssetNotFound {
        /// Unique asset identifier.
        id: String,
        /// Expected disk path.
        path: String,
    },

    /// Asset contents on disk failed cryptographic checksum verification.
    #[error("Asset '{id}' corrupted: expected hash {expected_hash}, calculated {actual_hash}")]
    AssetCorrupted {
        /// Unique asset identifier.
        id: String,
        /// Expected SHA-256 hash.
        expected_hash: String,
        /// Actual calculated SHA-256 hash.
        actual_hash: String,
    },

    /// Attempted to delete an asset that is still referenced by projects.
    #[error("Asset '{asset_id}' is currently in use by project(s): {referencing_projects:?}")]
    AssetInUse {
        /// Asset identifier.
        asset_id: String,
        /// List of project identifiers referencing this asset.
        referencing_projects: Vec<String>,
    },

    /// Unspecified internal storage error.
    #[error("Internal storage error: {0}")]
    Internal(String),
}

impl StorageError {
    /// Helper to construct a `ProjectNotFound` error from a `ProjectId`.
    pub fn project_not_found(id: &ProjectId) -> Self {
        Self::ProjectNotFound(id.to_string())
    }
}
