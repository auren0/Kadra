//! High-level transactional Project Store backed by SQLite in WAL mode.

use crate::asset_store::{AssetIntegrity, AssetStore, ImportedAsset, StoredAsset};
use crate::error::StorageError;
use crate::schema::initialize_database;
use kadra_doc::asset::{AssetEntry, AssetKind, AssetMetadata};
use kadra_doc::id::ProjectId;
use kadra_doc::op::DocumentOp;
use kadra_doc::project::{Project, CURRENT_SCHEMA_VERSION};
use kadra_doc::spec::CanvasSpec;
use kadra_doc::validation::Validate;
use rusqlite::{params, Connection, OptionalExtension};
use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::{SystemTime, UNIX_EPOCH};

/// Summarized metadata for a project stored in the database.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ProjectMetadata {
    /// Unique project identifier.
    pub id: ProjectId,
    /// Project title.
    pub title: String,
    /// Schema version declared by the project.
    pub schema_version: u32,
    /// Creation timestamp in milliseconds since Unix epoch.
    pub created_at_ms: i64,
    /// Last update timestamp in milliseconds since Unix epoch.
    pub updated_at_ms: i64,
    /// Canvas and timeline settings.
    pub settings: CanvasSpec,
    /// Number of saved historical snapshots for this project.
    pub snapshot_count: u64,
}

/// Metadata record for an individual project snapshot in the history log.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SnapshotRecord {
    /// Database auto-increment identifier.
    pub id: i64,
    /// Project identifier.
    pub project_id: ProjectId,
    /// Monotonically increasing snapshot index (0, 1, 2...).
    pub snapshot_index: u64,
    /// Timestamp when snapshot was created.
    pub created_at_ms: i64,
    /// Document schema version at time of snapshot.
    pub schema_version: u32,
}

/// Record of a single deterministic operation recorded in the audit log.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct OpLogRecord {
    /// Database auto-increment identifier.
    pub id: i64,
    /// Project identifier.
    pub project_id: ProjectId,
    /// Sequential operation number within this project.
    pub sequence_num: u64,
    /// Operation payload.
    pub op: DocumentOp,
    /// Timestamp when operation was appended.
    pub created_at_ms: i64,
}

/// Thread-safe, transactional local project repository backed by SQLite WAL.
#[derive(Clone)]
pub struct ProjectStore {
    conn: Arc<Mutex<Connection>>,
    asset_store: AssetStore,
    db_path: Option<PathBuf>,
}

impl ProjectStore {
    /// Opens or creates a Kadra project repository inside `storage_dir`.
    ///
    /// - Initializes SQLite database at `<storage_dir>/kadra.db`.
    /// - Enables WAL mode and foreign key integrity.
    /// - Initializes content-addressed asset store at `<storage_dir>/assets`.
    /// - Automatically cleans orphaned temp files from previous interrupted runs.
    pub fn open(storage_dir: impl AsRef<Path>) -> Result<Self, StorageError> {
        let storage_dir = storage_dir.as_ref();
        std::fs::create_dir_all(storage_dir)?;

        let db_path = storage_dir.join("kadra.db");
        let conn = Connection::open(&db_path)?;
        initialize_database(&conn, true)?;

        let asset_store = AssetStore::new(storage_dir.join("assets"))?;

        Ok(Self {
            conn: Arc::new(Mutex::new(conn)),
            asset_store,
            db_path: Some(db_path),
        })
    }

    /// Opens an in-memory project store for testing or ephemeral sessions.
    pub fn open_in_memory() -> Result<Self, StorageError> {
        let conn = Connection::open_in_memory()?;
        initialize_database(&conn, false)?;

        let temp_dir = std::env::temp_dir().join(format!(
            "kadra_mem_assets_{}_{}",
            std::process::id(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap_or_default()
                .as_nanos()
        ));
        let asset_store = AssetStore::new(temp_dir)?;

        Ok(Self {
            conn: Arc::new(Mutex::new(conn)),
            asset_store,
            db_path: None,
        })
    }

    /// Returns the path to the database file, if file-backed.
    pub fn db_path(&self) -> Option<&Path> {
        self.db_path.as_deref()
    }

    /// Returns a reference to the content-addressed asset store.
    pub fn assets(&self) -> &AssetStore {
        &self.asset_store
    }

    /// Provides access to the underlying SQLite connection for custom atomic operations.
    pub fn connection(&self) -> Arc<Mutex<Connection>> {
        Arc::clone(&self.conn)
    }

    /// Executes a closure with exclusive access to the SQLite connection.
    pub fn with_connection<F, T>(&self, f: F) -> Result<T, StorageError>
    where
        F: FnOnce(&mut Connection) -> Result<T, StorageError>,
    {
        let mut conn = self
            .conn
            .lock()
            .map_err(|e| StorageError::Internal(format!("Mutex poisoned: {e}")))?;
        f(&mut conn)
    }

    /// Creates a new project in the store, saving its metadata and initial snapshot.
    ///
    /// Validates the document against domain rules and verifies schema version.
    pub fn create_project(&self, project: &Project) -> Result<(), StorageError> {
        // 1. Validation & Schema check
        self.verify_project_for_save(project)?;

        let settings_json = serde_json::to_string(&project.settings)?;
        let data_json = project.to_json()?;

        self.with_connection(|conn| {
            let tx = conn.transaction()?;

            // Insert project metadata
            tx.execute(
                r#"
                INSERT INTO project_meta (
                    id, title, schema_version, created_at_ms, updated_at_ms, settings_json
                ) VALUES (?1, ?2, ?3, ?4, ?5, ?6)
                "#,
                params![
                    project.id.as_str(),
                    &project.title,
                    project.schema_version,
                    project.created_at_ms,
                    project.updated_at_ms,
                    &settings_json,
                ],
            )?;

            // Insert initial snapshot (index 0)
            tx.execute(
                r#"
                INSERT INTO snapshots (
                    project_id, snapshot_index, created_at_ms, data_json, schema_version
                ) VALUES (?1, 0, ?2, ?3, ?4)
                "#,
                params![
                    project.id.as_str(),
                    project.created_at_ms,
                    &data_json,
                    project.schema_version,
                ],
            )?;

            // Register and link referenced assets
            Self::sync_project_assets_in_tx(&tx, project)?;

            tx.commit()?;
            Ok(())
        })
    }

    /// Saves a new historical snapshot of the project.
    ///
    /// Increments snapshot index, updates `project_meta.updated_at_ms` and settings,
    /// and synchronizes referenced asset links. Returns the new snapshot index.
    pub fn save_snapshot(&self, project: &Project) -> Result<u64, StorageError> {
        self.verify_project_for_save(project)?;

        let settings_json = serde_json::to_string(&project.settings)?;
        let data_json = project.to_json()?;

        self.with_connection(|conn| {
            let tx = conn.transaction()?;

            // Verify project exists in database
            let exists: bool = tx
                .query_row(
                    "SELECT 1 FROM project_meta WHERE id = ?1",
                    params![project.id.as_str()],
                    |_| Ok(true),
                )
                .optional()?
                .unwrap_or(false);

            if !exists {
                return Err(StorageError::project_not_found(&project.id));
            }

            // Find current highest snapshot index for this project
            let current_max: u64 = tx.query_row(
                "SELECT COALESCE(MAX(snapshot_index), 0) FROM snapshots WHERE project_id = ?1",
                params![project.id.as_str()],
                |r| r.get(0),
            )?;

            let next_index = current_max + 1;

            // Insert new snapshot
            tx.execute(
                r#"
                INSERT INTO snapshots (
                    project_id, snapshot_index, created_at_ms, data_json, schema_version
                ) VALUES (?1, ?2, ?3, ?4, ?5)
                "#,
                params![
                    project.id.as_str(),
                    next_index,
                    project.updated_at_ms,
                    &data_json,
                    project.schema_version,
                ],
            )?;

            // Update project metadata
            tx.execute(
                r#"
                UPDATE project_meta SET
                    title = ?1,
                    updated_at_ms = ?2,
                    settings_json = ?3
                WHERE id = ?4
                "#,
                params![
                    &project.title,
                    project.updated_at_ms,
                    &settings_json,
                    project.id.as_str(),
                ],
            )?;

            // Sync referenced assets
            Self::sync_project_assets_in_tx(&tx, project)?;

            tx.commit()?;
            Ok(next_index)
        })
    }

    /// Loads the most recent snapshot of a project.
    ///
    /// Validates schema version and runs full domain validation (`Validate`).
    pub fn load_latest_snapshot(&self, project_id: &ProjectId) -> Result<Project, StorageError> {
        let row = self.with_connection(|conn| {
            let mut stmt = conn.prepare(
                r#"
                SELECT data_json, schema_version
                FROM snapshots
                WHERE project_id = ?1
                ORDER BY snapshot_index DESC
                LIMIT 1
                "#,
            )?;

            let res = stmt
                .query_row(params![project_id.as_str()], |r| {
                    let data: String = r.get(0)?;
                    let ver: u32 = r.get(1)?;
                    Ok((data, ver))
                })
                .optional()?;

            Ok(res)
        })?;

        match row {
            Some((data_json, schema_version)) => {
                Self::deserialize_and_validate_project(&data_json, schema_version)
            }
            None => {
                // Check if project exists at all
                let meta_exists = self.get_project_meta(project_id).is_ok();
                if meta_exists {
                    Err(StorageError::Internal(format!(
                        "Project '{}' exists but has no snapshots",
                        project_id
                    )))
                } else {
                    Err(StorageError::project_not_found(project_id))
                }
            }
        }
    }

    /// Loads a specific snapshot of a project by its index.
    pub fn load_snapshot(
        &self,
        project_id: &ProjectId,
        snapshot_index: u64,
    ) -> Result<Project, StorageError> {
        let row = self.with_connection(|conn| {
            let mut stmt = conn.prepare(
                r#"
                SELECT data_json, schema_version
                FROM snapshots
                WHERE project_id = ?1 AND snapshot_index = ?2
                "#,
            )?;

            let res = stmt
                .query_row(params![project_id.as_str(), snapshot_index], |r| {
                    let data: String = r.get(0)?;
                    let ver: u32 = r.get(1)?;
                    Ok((data, ver))
                })
                .optional()?;

            Ok(res)
        })?;

        match row {
            Some((data_json, schema_version)) => {
                Self::deserialize_and_validate_project(&data_json, schema_version)
            }
            None => Err(StorageError::SnapshotNotFound {
                project_id: project_id.to_string(),
                snapshot_index,
            }),
        }
    }

    /// Lists metadata for all historical snapshots of a project.
    pub fn list_snapshots(
        &self,
        project_id: &ProjectId,
    ) -> Result<Vec<SnapshotRecord>, StorageError> {
        self.with_connection(|conn| {
            let mut stmt = conn.prepare(
                r#"
                SELECT id, project_id, snapshot_index, created_at_ms, schema_version
                FROM snapshots
                WHERE project_id = ?1
                ORDER BY snapshot_index ASC
                "#,
            )?;

            let rows = stmt.query_map(params![project_id.as_str()], |r| {
                let id: i64 = r.get(0)?;
                let pid: String = r.get(1)?;
                let idx: u64 = r.get(2)?;
                let created: i64 = r.get(3)?;
                let ver: u32 = r.get(4)?;
                Ok(SnapshotRecord {
                    id,
                    project_id: ProjectId::new(pid),
                    snapshot_index: idx,
                    created_at_ms: created,
                    schema_version: ver,
                })
            })?;

            let mut list = Vec::new();
            for item in rows {
                list.push(item?);
            }
            Ok(list)
        })
    }

    /// Retrieves project metadata and snapshot count without loading the document tree.
    pub fn get_project_meta(
        &self,
        project_id: &ProjectId,
    ) -> Result<ProjectMetadata, StorageError> {
        self.with_connection(|conn| {
            let row = conn
                .query_row(
                    r#"
                    SELECT
                        p.id, p.title, p.schema_version, p.created_at_ms, p.updated_at_ms, p.settings_json,
                        COUNT(s.id) as snapshot_count
                    FROM project_meta p
                    LEFT JOIN snapshots s ON s.project_id = p.id
                    WHERE p.id = ?1
                    GROUP BY p.id
                    "#,
                    params![project_id.as_str()],
                    |r| {
                        let id: String = r.get(0)?;
                        let title: String = r.get(1)?;
                        let schema_version: u32 = r.get(2)?;
                        let created_at_ms: i64 = r.get(3)?;
                        let updated_at_ms: i64 = r.get(4)?;
                        let settings_json: String = r.get(5)?;
                        let snapshot_count: u64 = r.get(6)?;
                        Ok((
                            id,
                            title,
                            schema_version,
                            created_at_ms,
                            updated_at_ms,
                            settings_json,
                            snapshot_count,
                        ))
                    },
                )
                .optional()?;

            match row {
                Some((
                    id,
                    title,
                    schema_version,
                    created_at_ms,
                    updated_at_ms,
                    settings_json,
                    snapshot_count,
                )) => {
                    let settings: CanvasSpec = serde_json::from_str(&settings_json)?;
                    Ok(ProjectMetadata {
                        id: ProjectId::new(id),
                        title,
                        schema_version,
                        created_at_ms,
                        updated_at_ms,
                        settings,
                        snapshot_count,
                    })
                }
                None => Err(StorageError::project_not_found(project_id)),
            }
        })
    }

    /// Lists all projects in storage ordered by most recently updated.
    pub fn list_projects(&self) -> Result<Vec<ProjectMetadata>, StorageError> {
        self.with_connection(|conn| {
            let mut stmt = conn.prepare(
                r#"
                SELECT
                    p.id, p.title, p.schema_version, p.created_at_ms, p.updated_at_ms, p.settings_json,
                    COUNT(s.id) as snapshot_count
                FROM project_meta p
                LEFT JOIN snapshots s ON s.project_id = p.id
                GROUP BY p.id
                ORDER BY p.updated_at_ms DESC
                "#,
            )?;

            let rows = stmt.query_map([], |r| {
                let id: String = r.get(0)?;
                let title: String = r.get(1)?;
                let schema_version: u32 = r.get(2)?;
                let created_at_ms: i64 = r.get(3)?;
                let updated_at_ms: i64 = r.get(4)?;
                let settings_json: String = r.get(5)?;
                let snapshot_count: u64 = r.get(6)?;
                Ok((
                    id,
                    title,
                    schema_version,
                    created_at_ms,
                    updated_at_ms,
                    settings_json,
                    snapshot_count,
                ))
            })?;

            let mut list = Vec::new();
            for item in rows {
                let (
                    id,
                    title,
                    schema_version,
                    created_at_ms,
                    updated_at_ms,
                    settings_json,
                    snapshot_count,
                ) = item?;
                let settings: CanvasSpec = serde_json::from_str(&settings_json)?;
                list.push(ProjectMetadata {
                    id: ProjectId::new(id),
                    title,
                    schema_version,
                    created_at_ms,
                    updated_at_ms,
                    settings,
                    snapshot_count,
                });
            }
            Ok(list)
        })
    }

    /// Deletes a project and all its snapshots, op logs, and asset references from storage.
    ///
    /// Media assets themselves remain on disk and in the asset registry if they are
    /// referenced by other projects or can be garbage-collected subsequently.
    pub fn delete_project(&self, project_id: &ProjectId) -> Result<bool, StorageError> {
        self.with_connection(|conn| {
            let rows = conn.execute(
                "DELETE FROM project_meta WHERE id = ?1",
                params![project_id.as_str()],
            )?;
            Ok(rows > 0)
        })
    }

    /// Appends an individual document operation to the audit log.
    ///
    /// Useful for telemetry, crash diagnostics, and granular replay.
    pub fn append_op_log(
        &self,
        project_id: &ProjectId,
        op: &DocumentOp,
    ) -> Result<u64, StorageError> {
        let op_json = serde_json::to_string(op)?;
        let now_ms = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_millis() as i64;

        self.with_connection(|conn| {
            let tx = conn.transaction()?;

            let current_max: u64 = tx.query_row(
                "SELECT COALESCE(MAX(sequence_num), 0) FROM op_log WHERE project_id = ?1",
                params![project_id.as_str()],
                |r| r.get(0),
            )?;

            let next_seq = current_max + 1;

            tx.execute(
                r#"
                INSERT INTO op_log (
                    project_id, sequence_num, op_json, created_at_ms
                ) VALUES (?1, ?2, ?3, ?4)
                "#,
                params![project_id.as_str(), next_seq, &op_json, now_ms],
            )?;

            tx.commit()?;
            Ok(next_seq)
        })
    }

    /// Reads all recorded operations for a project ordered by sequence number.
    pub fn get_op_log(&self, project_id: &ProjectId) -> Result<Vec<OpLogRecord>, StorageError> {
        self.with_connection(|conn| {
            let mut stmt = conn.prepare(
                r#"
                SELECT id, project_id, sequence_num, op_json, created_at_ms
                FROM op_log
                WHERE project_id = ?1
                ORDER BY sequence_num ASC
                "#,
            )?;

            let rows = stmt.query_map(params![project_id.as_str()], |r| {
                let id: i64 = r.get(0)?;
                let pid: String = r.get(1)?;
                let seq: u64 = r.get(2)?;
                let op_json: String = r.get(3)?;
                let created: i64 = r.get(4)?;
                Ok((id, pid, seq, op_json, created))
            })?;

            let mut records = Vec::new();
            for item in rows {
                let (id, pid, seq, op_json, created) = item?;
                let op: DocumentOp = serde_json::from_str(&op_json)?;
                records.push(OpLogRecord {
                    id,
                    project_id: ProjectId::new(pid),
                    sequence_num: seq,
                    op,
                    created_at_ms: created,
                });
            }
            Ok(records)
        })
    }

    // --- Asset Convenience Methods ---

    /// Imports a media asset file and registers it in storage.
    pub fn import_asset_file(
        &self,
        source_path: impl AsRef<Path>,
        original_name: Option<&str>,
        kind: AssetKind,
        metadata: Option<AssetMetadata>,
    ) -> Result<ImportedAsset, StorageError> {
        self.with_connection(|conn| {
            self.asset_store
                .import_file(conn, source_path, original_name, kind, metadata)
        })
    }

    /// Imports a media asset file by validating magic bytes and registering it in storage.
    pub fn import_media_file(
        &self,
        source_path: impl AsRef<Path>,
        preferred_name: Option<&str>,
        metadata: Option<AssetMetadata>,
    ) -> Result<ImportedAsset, StorageError> {
        self.with_connection(|conn| {
            self.asset_store
                .import_media_file(conn, source_path, preferred_name, metadata)
        })
    }

    /// Lists all stored assets ordered by creation time descending.
    pub fn list_assets(&self) -> Result<Vec<StoredAsset>, StorageError> {
        self.with_connection(|conn| self.asset_store.list_assets(conn))
    }

    /// Retrieves detailed stored asset information by identifier.
    pub fn get_stored_asset(&self, asset_id: &str) -> Result<StoredAsset, StorageError> {
        self.with_connection(|conn| self.asset_store.get_stored_asset(conn, asset_id))
    }

    /// Imports raw media bytes into the content-addressed asset store.
    pub fn import_asset_bytes(
        &self,
        bytes: &[u8],
        original_name: &str,
        file_extension: &str,
        kind: AssetKind,
        metadata: Option<AssetMetadata>,
    ) -> Result<ImportedAsset, StorageError> {
        self.with_connection(|conn| {
            self.asset_store.import_bytes(
                conn,
                bytes,
                original_name,
                file_extension,
                kind,
                metadata,
            )
        })
    }

    /// Retrieves an asset entry by identifier.
    pub fn get_asset(&self, asset_id: &str) -> Result<AssetEntry, StorageError> {
        self.with_connection(|conn| self.asset_store.get_asset(conn, asset_id))
    }

    /// Verifies the cryptographic integrity of an asset.
    pub fn verify_asset_integrity(&self, asset_id: &str) -> Result<AssetIntegrity, StorageError> {
        self.with_connection(|conn| self.asset_store.verify_asset_integrity(conn, asset_id))
    }

    /// Deletes an asset from storage if no projects reference it.
    pub fn delete_asset(&self, asset_id: &str) -> Result<(), StorageError> {
        self.with_connection(|conn| self.asset_store.delete_asset(conn, asset_id))
    }

    /// Cleans up orphaned temporary files in `assets/tmp`.
    pub fn clean_orphaned_temp_files(&self) -> Result<usize, StorageError> {
        self.asset_store.clean_orphaned_temp_files()
    }

    // --- Internal Helpers ---

    /// Verifies project schema version and domain validity.
    fn verify_project_for_save(&self, project: &Project) -> Result<(), StorageError> {
        if project.schema_version == 0 || project.schema_version > CURRENT_SCHEMA_VERSION {
            return Err(StorageError::UnsupportedSchemaVersion {
                version: project.schema_version,
                max_supported: CURRENT_SCHEMA_VERSION,
            });
        }
        project.validate()?;
        Ok(())
    }

    /// Deserializes JSON and validates document model.
    fn deserialize_and_validate_project(
        data_json: &str,
        schema_version: u32,
    ) -> Result<Project, StorageError> {
        if schema_version == 0 || schema_version > CURRENT_SCHEMA_VERSION {
            return Err(StorageError::UnsupportedSchemaVersion {
                version: schema_version,
                max_supported: CURRENT_SCHEMA_VERSION,
            });
        }

        let project = Project::from_json(data_json)?;
        project.validate()?;
        Ok(project)
    }

    /// Synchronizes project asset references in `project_assets`.
    fn sync_project_assets_in_tx(
        tx: &rusqlite::Transaction,
        project: &Project,
    ) -> Result<(), StorageError> {
        for asset in &project.assets {
            let kind_str = match asset.kind {
                AssetKind::Image => "image",
                AssetKind::Video => "video",
                AssetKind::Audio => "audio",
                AssetKind::Svg => "svg",
                AssetKind::Font => "font",
                AssetKind::Other => "other",
            };
            let meta_json = serde_json::to_string(&asset.metadata)?;
            let sub_dir = if asset.hash.len() >= 2 {
                &asset.hash[0..2]
            } else {
                "00"
            };
            let file_name = if asset.file_extension.is_empty() {
                asset.hash.clone()
            } else {
                format!("{}.{}", asset.hash, asset.file_extension)
            };
            let rel_path = format!("{sub_dir}/{file_name}");

            // Ensure asset exists in assets table
            tx.execute(
                r#"
                INSERT INTO assets (
                    id, hash, name, kind, file_extension, byte_size, metadata_json, rel_path, created_at_ms
                ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)
                ON CONFLICT(id) DO NOTHING
                ON CONFLICT(hash) DO NOTHING
                "#,
                params![
                    asset.id.as_str(),
                    &asset.hash,
                    &asset.name,
                    kind_str,
                    &asset.file_extension,
                    asset.byte_size as i64,
                    &meta_json,
                    &rel_path,
                    project.created_at_ms,
                ],
            )?;

            // Link asset to project
            tx.execute(
                r#"
                INSERT OR IGNORE INTO project_assets (project_id, asset_id)
                VALUES (?1, ?2)
                "#,
                params![project.id.as_str(), asset.id.as_str()],
            )?;
        }

        Ok(())
    }
}
