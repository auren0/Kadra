//! SQLite database schema definition, PRAGMA configuration, and migrations.

use crate::error::StorageError;
use rusqlite::Connection;

/// Current version of the storage relational schema.
pub const STORAGE_SCHEMA_VERSION: u32 = 1;

/// SQL statements to create initial database tables and indexes.
const SCHEMA_DDL: &str = r#"
CREATE TABLE IF NOT EXISTS project_meta (
    id TEXT PRIMARY KEY NOT NULL,
    title TEXT NOT NULL,
    schema_version INTEGER NOT NULL,
    created_at_ms INTEGER NOT NULL,
    updated_at_ms INTEGER NOT NULL,
    settings_json TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS snapshots (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    project_id TEXT NOT NULL REFERENCES project_meta(id) ON DELETE CASCADE,
    snapshot_index INTEGER NOT NULL,
    created_at_ms INTEGER NOT NULL,
    data_json TEXT NOT NULL,
    schema_version INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_snapshots_project_index
    ON snapshots(project_id, snapshot_index);

CREATE TABLE IF NOT EXISTS op_log (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    project_id TEXT NOT NULL REFERENCES project_meta(id) ON DELETE CASCADE,
    sequence_num INTEGER NOT NULL,
    op_json TEXT NOT NULL,
    created_at_ms INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_op_log_project_seq
    ON op_log(project_id, sequence_num);

CREATE TABLE IF NOT EXISTS assets (
    id TEXT PRIMARY KEY NOT NULL,
    hash TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    kind TEXT NOT NULL,
    file_extension TEXT NOT NULL,
    byte_size INTEGER NOT NULL,
    metadata_json TEXT NOT NULL,
    rel_path TEXT NOT NULL,
    created_at_ms INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_assets_hash
    ON assets(hash);

CREATE TABLE IF NOT EXISTS project_assets (
    project_id TEXT NOT NULL REFERENCES project_meta(id) ON DELETE CASCADE,
    asset_id TEXT NOT NULL REFERENCES assets(id) ON DELETE RESTRICT,
    PRIMARY KEY (project_id, asset_id)
);

CREATE INDEX IF NOT EXISTS idx_project_assets_asset
    ON project_assets(asset_id);
"#;

/// Configures SQLite pragmas and initializes all tables and indexes.
pub fn initialize_database(conn: &Connection, is_file_backed: bool) -> Result<(), StorageError> {
    // Foreign keys must be enabled on every connection in SQLite.
    conn.execute_batch("PRAGMA foreign_keys = ON;")?;

    if is_file_backed {
        // WAL mode provides high-concurrency read/write operations and crash consistency.
        // Synchronous NORMAL is the recommended mode for SQLite WAL for fast, durable commits.
        conn.execute_batch(
            r#"
            PRAGMA journal_mode = WAL;
            PRAGMA synchronous = NORMAL;
            PRAGMA busy_timeout = 5000;
            "#,
        )?;
    }

    // Execute schema DDL
    conn.execute_batch(SCHEMA_DDL)?;

    Ok(())
}
