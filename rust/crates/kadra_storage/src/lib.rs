#![deny(unsafe_code)]

//! `kadra_storage` — Local SQLite WAL project store and content-addressed media asset folder.
//!
//! Provides transactional local persistence for Kadra projects, snapshots,
//! operation audit logs, and deduplicated media assets without cloud dependencies.

pub mod asset_store;
pub mod error;
pub mod project_store;
pub mod schema;

pub use asset_store::{
    detect_and_verify_media, AssetIntegrity, AssetStore, ImportedAsset, StoredAsset,
};
pub use error::StorageError;
pub use project_store::{OpLogRecord, ProjectMetadata, ProjectStore, SnapshotRecord};
