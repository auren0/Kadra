//! Content-addressed asset storage, streaming ingestion, deduplication,
//! path traversal protection, and integrity validation.

use crate::error::StorageError;
use kadra_doc::asset::{AssetEntry, AssetKind, AssetMetadata};
use kadra_doc::id::AssetId;
use rusqlite::{params, Connection, OptionalExtension};
use sha2::{Digest, Sha256};
use std::fs::{self, File};
use std::io::{Read, Write};
use std::path::{Component, Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

/// Buffer size for streaming file I/O and on-the-fly hashing (64 KB).
const CHUNK_SIZE: usize = 64 * 1024;

/// Monotonic counter to ensure unique temp file names within a single process.
static TEMP_COUNTER: AtomicU64 = AtomicU64::new(1);

/// Result of an asset file integrity verification check.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum AssetIntegrity {
    /// Asset is present and SHA-256 matches expected hash.
    Valid,
    /// Asset file is missing from disk.
    Missing {
        /// Expected file path.
        path: PathBuf,
    },
    /// Asset contents on disk have been tampered with or corrupted.
    Corrupted {
        /// Expected SHA-256 hash.
        expected_hash: String,
        /// Actual calculated SHA-256 hash.
        actual_hash: String,
        /// File path on disk.
        path: PathBuf,
    },
}

/// Metadata and status returned upon importing an asset into storage.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ImportedAsset {
    /// Asset registry entry.
    pub entry: AssetEntry,
    /// Relative path inside the asset storage directory (e.g. "a1/a1b2c3...png").
    pub rel_path: String,
    /// True if an identical file was already present and deduplicated without re-copying.
    pub is_deduplicated: bool,
}

/// Information about a stored asset in the database.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub struct StoredAsset {
    /// Registered asset entry.
    pub entry: AssetEntry,
    /// Relative path inside storage directory (e.g. "a1/a1b2c3...png").
    pub rel_path: String,
    /// Creation timestamp in milliseconds since Unix epoch.
    pub created_at_ms: i64,
}

/// Manages content-addressed asset storage on local disk.
#[derive(Debug, Clone)]
pub struct AssetStore {
    root_dir: PathBuf,
    tmp_dir: PathBuf,
}

impl AssetStore {
    /// Initializes or opens an asset store rooted at `root_dir`.
    pub fn new(root_dir: impl Into<PathBuf>) -> Result<Self, StorageError> {
        let root_dir = root_dir.into();
        let tmp_dir = root_dir.join("tmp");

        fs::create_dir_all(&root_dir)?;
        fs::create_dir_all(&tmp_dir)?;

        let store = Self { root_dir, tmp_dir };

        // Automatically clean leftover temporary files from prior interrupted processes.
        let _ = store.clean_orphaned_temp_files();

        Ok(store)
    }

    /// Returns the root directory of this asset store.
    pub fn root_dir(&self) -> &Path {
        &self.root_dir
    }

    /// Returns the temp directory of this asset store.
    pub fn tmp_dir(&self) -> &Path {
        &self.tmp_dir
    }

    /// Sanitizes a relative path string, disallowing directory traversal and absolute prefixes.
    pub fn sanitize_rel_path(rel_path: &str) -> Result<PathBuf, StorageError> {
        let path = Path::new(rel_path);

        if path.is_absolute() {
            return Err(StorageError::PathTraversal(format!(
                "Absolute paths are forbidden: '{rel_path}'"
            )));
        }

        let mut sanitized = PathBuf::new();
        for comp in path.components() {
            match comp {
                Component::ParentDir => {
                    return Err(StorageError::PathTraversal(format!(
                        "Parent directory traversal ('..') is forbidden: '{rel_path}'"
                    )));
                }
                Component::RootDir | Component::Prefix(_) => {
                    return Err(StorageError::PathTraversal(format!(
                        "Root or prefix paths are forbidden: '{rel_path}'"
                    )));
                }
                Component::CurDir => {}
                Component::Normal(c) => sanitized.push(c),
            }
        }

        if sanitized.as_os_str().is_empty() {
            return Err(StorageError::InvalidAssetPath(
                "Path resolves to empty".to_string(),
            ));
        }

        Ok(sanitized)
    }

    /// Resolves an asset relative path safely against the store root directory.
    pub fn resolve_asset_path(&self, rel_path: &str) -> Result<PathBuf, StorageError> {
        let sanitized = Self::sanitize_rel_path(rel_path)?;
        let full = self.root_dir.join(sanitized);

        // Normalize path components to double-check boundary containment
        let normalized = normalize_path(&full);
        if !normalized.starts_with(&self.root_dir) {
            return Err(StorageError::PathTraversal(format!(
                "Resolved path escapes asset root: {:?}",
                normalized
            )));
        }

        Ok(normalized)
    }

    /// Imports media asset bytes by streaming from an arbitrary `std::io::Read` source.
    ///
    /// - Streams in fixed 64 KB chunks (constant RAM usage, safe for multi-GB video files).
    /// - Computes SHA-256 hash on the fly.
    /// - Writes to an atomic `.tmp` file.
    /// - If content already exists (matching hash), deduplicates without copying and removes `.tmp`.
    /// - Otherwise atomically renames `.tmp` to `assets/<hash[0..2]>/<hash>.<ext>`.
    /// - Registers asset in the SQLite database.
    pub fn import_reader<R: Read>(
        &self,
        conn: &Connection,
        reader: &mut R,
        original_name: &str,
        file_extension: &str,
        kind: AssetKind,
        metadata: Option<AssetMetadata>,
    ) -> Result<ImportedAsset, StorageError> {
        let now_ms = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_millis() as i64;
        let counter = TEMP_COUNTER.fetch_add(1, Ordering::Relaxed);
        let tmp_file_name = format!("kadra_{now_ms}_{counter}.tmp");
        let tmp_path = self.tmp_dir.join(&tmp_file_name);

        let clean_ext = file_extension.trim_start_matches('.').to_lowercase();

        // 1. Stream input to temp file while calculating SHA-256 hash
        let (hash, total_bytes) = {
            let mut tmp_file = match File::create(&tmp_path) {
                Ok(f) => f,
                Err(err) => return Err(StorageError::Io(err)),
            };

            let mut hasher = Sha256::new();
            let mut buf = [0u8; CHUNK_SIZE];
            let mut total_bytes: u64 = 0;

            let stream_result = (|| -> Result<(), std::io::Error> {
                loop {
                    let bytes_read = reader.read(&mut buf)?;
                    if bytes_read == 0 {
                        break;
                    }
                    hasher.update(&buf[..bytes_read]);
                    tmp_file.write_all(&buf[..bytes_read])?;
                    total_bytes += bytes_read as u64;
                }
                tmp_file.flush()?;
                tmp_file.sync_all()?;
                Ok(())
            })();

            if let Err(err) = stream_result {
                let _ = fs::remove_file(&tmp_path);
                return Err(StorageError::Io(err));
            }

            let hash_bytes = hasher.finalize();
            (hex::encode(hash_bytes), total_bytes)
        };

        // 2. Relative path convention: assets/<hash[0..2]>/<hash>.<ext>
        let sub_dir = if hash.len() >= 2 { &hash[0..2] } else { "00" };
        let file_name = if clean_ext.is_empty() {
            hash.clone()
        } else {
            format!("{hash}.{clean_ext}")
        };
        let rel_path = format!("{sub_dir}/{file_name}");
        let dest_dir = self.root_dir.join(sub_dir);
        let dest_path = dest_dir.join(&file_name);

        // 3. Check for existing asset in DB (Deduplication)
        let existing = conn
            .query_row(
                "SELECT id, name, kind, file_extension, byte_size, metadata_json, rel_path FROM assets WHERE hash = ?1",
                params![&hash],
                |row| {
                    let id: String = row.get(0)?;
                    let name: String = row.get(1)?;
                    let kind_str: String = row.get(2)?;
                    let ext: String = row.get(3)?;
                    let size: i64 = row.get(4)?;
                    let meta_json: String = row.get(5)?;
                    let rel: String = row.get(6)?;
                    Ok((id, name, kind_str, ext, size, meta_json, rel))
                },
            )
            .optional()?;

        if let Some((id, name, _kind_str, ext, size, meta_json, rel)) = existing {
            // Asset already registered in DB. Check that target file exists on disk.
            let disk_path = self.root_dir.join(&rel);
            if disk_path.exists() && size == total_bytes as i64 {
                // Deduplicated! Clean up temp file and return existing record.
                let _ = fs::remove_file(&tmp_path);
                let meta: AssetMetadata = serde_json::from_str(&meta_json).unwrap_or_default();
                let entry = AssetEntry {
                    id: AssetId::new(id),
                    name,
                    hash,
                    kind,
                    file_extension: ext,
                    byte_size: size as u64,
                    metadata: meta,
                };
                return Ok(ImportedAsset {
                    entry,
                    rel_path: rel,
                    is_deduplicated: true,
                });
            }
        }

        // 4. Atomic move: Ensure subfolder exists, then rename .tmp to destination
        fs::create_dir_all(&dest_dir)?;

        if let Err(err) = fs::rename(&tmp_path, &dest_path) {
            // Fallback for cross-device renames if tmp was mounted on separate volume
            if let Err(copy_err) = fs::copy(&tmp_path, &dest_path) {
                let _ = fs::remove_file(&tmp_path);
                return Err(StorageError::Io(copy_err));
            }
            let _ = fs::remove_file(&tmp_path);
            let _ = err;
        }

        // 5. Generate stable ID and insert into SQLite assets table
        let asset_id = format!("asset-{}", &hash[0..16]);
        let meta = metadata.unwrap_or_default();
        let meta_json = serde_json::to_string(&meta)?;
        let kind_str = match kind {
            AssetKind::Image => "image",
            AssetKind::Video => "video",
            AssetKind::Audio => "audio",
            AssetKind::Svg => "svg",
            AssetKind::Font => "font",
            AssetKind::Other => "other",
        };

        conn.execute(
            r#"
            INSERT INTO assets (
                id, hash, name, kind, file_extension, byte_size, metadata_json, rel_path, created_at_ms
            ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)
            ON CONFLICT(id) DO UPDATE SET
                byte_size = excluded.byte_size,
                rel_path = excluded.rel_path,
                metadata_json = excluded.metadata_json
            "#,
            params![
                &asset_id,
                &hash,
                original_name,
                kind_str,
                &clean_ext,
                total_bytes as i64,
                &meta_json,
                &rel_path,
                now_ms,
            ],
        )?;

        let entry = AssetEntry {
            id: AssetId::new(asset_id),
            name: original_name.to_string(),
            hash,
            kind,
            file_extension: clean_ext,
            byte_size: total_bytes,
            metadata: meta,
        };

        Ok(ImportedAsset {
            entry,
            rel_path,
            is_deduplicated: false,
        })
    }

    /// Imports an asset directly from an existing file path.
    pub fn import_file(
        &self,
        conn: &Connection,
        source_path: impl AsRef<Path>,
        original_name: Option<&str>,
        kind: AssetKind,
        metadata: Option<AssetMetadata>,
    ) -> Result<ImportedAsset, StorageError> {
        let path = source_path.as_ref();
        let name = match original_name {
            Some(n) => n.to_string(),
            None => path
                .file_name()
                .map(|f| f.to_string_lossy().to_string())
                .unwrap_or_else(|| "unnamed_asset".to_string()),
        };
        let ext = path
            .extension()
            .map(|e| e.to_string_lossy().to_string())
            .unwrap_or_default();

        let mut file = File::open(path)?;
        self.import_reader(conn, &mut file, &name, &ext, kind, metadata)
    }

    /// Imports a media file by inspecting preliminary extension and verified content signature (magic bytes).
    ///
    /// Validates supported format (image, video, audio, svg, font), rejects unknown formats,
    /// checks SHA-256 deduplication, and streams to content-addressed storage.
    pub fn import_media_file(
        &self,
        conn: &Connection,
        source_path: impl AsRef<Path>,
        preferred_name: Option<&str>,
        metadata: Option<AssetMetadata>,
    ) -> Result<ImportedAsset, StorageError> {
        let path = source_path.as_ref();
        let (kind, verified_ext) = detect_and_verify_media(path)?;

        let name = match preferred_name {
            Some(n) => {
                let clean = Path::new(n)
                    .file_name()
                    .map(|f| f.to_string_lossy().to_string())
                    .unwrap_or_else(|| "unnamed_asset".to_string());
                if clean.is_empty() {
                    path.file_name()
                        .map(|f| f.to_string_lossy().to_string())
                        .unwrap_or_else(|| "unnamed_asset".to_string())
                } else {
                    clean
                }
            }
            None => path
                .file_name()
                .map(|f| f.to_string_lossy().to_string())
                .unwrap_or_else(|| "unnamed_asset".to_string()),
        };

        let mut file = File::open(path)?;
        self.import_reader(conn, &mut file, &name, &verified_ext, kind, metadata)
    }

    /// Imports an asset from an in-memory byte slice.
    pub fn import_bytes(
        &self,
        conn: &Connection,
        bytes: &[u8],
        original_name: &str,
        file_extension: &str,
        kind: AssetKind,
        metadata: Option<AssetMetadata>,
    ) -> Result<ImportedAsset, StorageError> {
        let mut reader = bytes;
        self.import_reader(
            conn,
            &mut reader,
            original_name,
            file_extension,
            kind,
            metadata,
        )
    }

    /// Retrieves an asset entry by its identifier.
    pub fn get_asset(&self, conn: &Connection, asset_id: &str) -> Result<AssetEntry, StorageError> {
        let row = conn
            .query_row(
                "SELECT id, name, hash, kind, file_extension, byte_size, metadata_json FROM assets WHERE id = ?1",
                params![asset_id],
                |r| {
                    let id: String = r.get(0)?;
                    let name: String = r.get(1)?;
                    let hash: String = r.get(2)?;
                    let kind_str: String = r.get(3)?;
                    let file_extension: String = r.get(4)?;
                    let byte_size: i64 = r.get(5)?;
                    let metadata_json: String = r.get(6)?;
                    Ok((id, name, hash, kind_str, file_extension, byte_size, metadata_json))
                },
            )
            .optional()?;

        match row {
            Some((id, name, hash, kind_str, file_extension, byte_size, metadata_json)) => {
                let kind = parse_asset_kind(&kind_str);
                let metadata: AssetMetadata =
                    serde_json::from_str(&metadata_json).unwrap_or_default();
                Ok(AssetEntry {
                    id: AssetId::new(id),
                    name,
                    hash,
                    kind,
                    file_extension,
                    byte_size: byte_size as u64,
                    metadata,
                })
            }
            None => Err(StorageError::AssetNotFound {
                id: asset_id.to_string(),
                path: "<not in db>".to_string(),
            }),
        }
    }

    /// Returns all registered assets ordered by creation time descending.
    pub fn list_assets(&self, conn: &Connection) -> Result<Vec<StoredAsset>, StorageError> {
        let mut stmt = conn.prepare(
            r#"
            SELECT id, name, hash, kind, file_extension, byte_size, metadata_json, rel_path, created_at_ms
            FROM assets
            ORDER BY created_at_ms DESC
            "#,
        )?;
        let rows = stmt.query_map([], |r| {
            let id: String = r.get(0)?;
            let name: String = r.get(1)?;
            let hash: String = r.get(2)?;
            let kind_str: String = r.get(3)?;
            let file_extension: String = r.get(4)?;
            let byte_size: i64 = r.get(5)?;
            let metadata_json: String = r.get(6)?;
            let rel_path: String = r.get(7)?;
            let created_at_ms: i64 = r.get(8)?;
            Ok((
                id,
                name,
                hash,
                kind_str,
                file_extension,
                byte_size,
                metadata_json,
                rel_path,
                created_at_ms,
            ))
        })?;

        let mut list = Vec::new();
        for item in rows {
            let (
                id,
                name,
                hash,
                kind_str,
                file_extension,
                byte_size,
                metadata_json,
                rel_path,
                created_at_ms,
            ) = item?;
            let kind = parse_asset_kind(&kind_str);
            let metadata: AssetMetadata = serde_json::from_str(&metadata_json).unwrap_or_default();
            let entry = AssetEntry {
                id: AssetId::new(id),
                name,
                hash,
                kind,
                file_extension,
                byte_size: byte_size as u64,
                metadata,
            };
            list.push(StoredAsset {
                entry,
                rel_path,
                created_at_ms,
            });
        }
        Ok(list)
    }

    /// Retrieves detailed stored asset information by identifier.
    pub fn get_stored_asset(
        &self,
        conn: &Connection,
        asset_id: &str,
    ) -> Result<StoredAsset, StorageError> {
        let row = conn
            .query_row(
                r#"
                SELECT id, name, hash, kind, file_extension, byte_size, metadata_json, rel_path, created_at_ms
                FROM assets
                WHERE id = ?1
                "#,
                params![asset_id],
                |r| {
                    let id: String = r.get(0)?;
                    let name: String = r.get(1)?;
                    let hash: String = r.get(2)?;
                    let kind_str: String = r.get(3)?;
                    let file_extension: String = r.get(4)?;
                    let byte_size: i64 = r.get(5)?;
                    let metadata_json: String = r.get(6)?;
                    let rel_path: String = r.get(7)?;
                    let created_at_ms: i64 = r.get(8)?;
                    Ok((
                        id,
                        name,
                        hash,
                        kind_str,
                        file_extension,
                        byte_size,
                        metadata_json,
                        rel_path,
                        created_at_ms,
                    ))
                },
            )
            .optional()?;

        match row {
            Some((
                id,
                name,
                hash,
                kind_str,
                file_extension,
                byte_size,
                metadata_json,
                rel_path,
                created_at_ms,
            )) => {
                let kind = parse_asset_kind(&kind_str);
                let metadata: AssetMetadata =
                    serde_json::from_str(&metadata_json).unwrap_or_default();
                let entry = AssetEntry {
                    id: AssetId::new(id),
                    name,
                    hash,
                    kind,
                    file_extension,
                    byte_size: byte_size as u64,
                    metadata,
                };
                Ok(StoredAsset {
                    entry,
                    rel_path,
                    created_at_ms,
                })
            }
            None => Err(StorageError::AssetNotFound {
                id: asset_id.to_string(),
                path: "<not in db>".to_string(),
            }),
        }
    }

    /// Verifies the cryptographic integrity of an asset stored on disk.
    pub fn verify_asset_integrity(
        &self,
        conn: &Connection,
        asset_id: &str,
    ) -> Result<AssetIntegrity, StorageError> {
        let row = conn
            .query_row(
                "SELECT hash, rel_path FROM assets WHERE id = ?1",
                params![asset_id],
                |r| {
                    let hash: String = r.get(0)?;
                    let rel_path: String = r.get(1)?;
                    Ok((hash, rel_path))
                },
            )
            .optional()?;

        let (expected_hash, rel_path) = match row {
            Some(vals) => vals,
            None => {
                return Err(StorageError::AssetNotFound {
                    id: asset_id.to_string(),
                    path: "<not in db>".to_string(),
                });
            }
        };

        let file_path = self.resolve_asset_path(&rel_path)?;
        if !file_path.exists() {
            return Ok(AssetIntegrity::Missing { path: file_path });
        }

        // Stream file and compute SHA-256
        let mut file = File::open(&file_path)?;
        let mut hasher = Sha256::new();
        let mut buf = [0u8; CHUNK_SIZE];

        loop {
            let bytes_read = file.read(&mut buf)?;
            if bytes_read == 0 {
                break;
            }
            hasher.update(&buf[..bytes_read]);
        }

        let actual_hash = hex::encode(hasher.finalize());

        if actual_hash == expected_hash {
            Ok(AssetIntegrity::Valid)
        } else {
            Ok(AssetIntegrity::Corrupted {
                expected_hash,
                actual_hash,
                path: file_path,
            })
        }
    }

    /// Returns a list of all project IDs referencing a given asset.
    pub fn get_referencing_projects(
        &self,
        conn: &Connection,
        asset_id: &str,
    ) -> Result<Vec<String>, StorageError> {
        let mut stmt = conn.prepare("SELECT project_id FROM project_assets WHERE asset_id = ?1")?;
        let rows = stmt.query_map(params![asset_id], |r| r.get(0))?;
        let mut projects = Vec::new();
        for proj in rows {
            projects.push(proj?);
        }
        Ok(projects)
    }

    /// Deletes an asset from the database and disk if no projects reference it.
    ///
    /// Returns `Err(StorageError::AssetInUse)` if one or more projects reference it.
    pub fn delete_asset(&self, conn: &Connection, asset_id: &str) -> Result<(), StorageError> {
        let referencing = self.get_referencing_projects(conn, asset_id)?;
        if !referencing.is_empty() {
            return Err(StorageError::AssetInUse {
                asset_id: asset_id.to_string(),
                referencing_projects: referencing,
            });
        }

        let rel_path: Option<String> = conn
            .query_row(
                "SELECT rel_path FROM assets WHERE id = ?1",
                params![asset_id],
                |r| r.get(0),
            )
            .optional()?;

        if let Some(rel) = rel_path {
            conn.execute("DELETE FROM assets WHERE id = ?1", params![asset_id])?;
            if let Ok(path) = self.resolve_asset_path(&rel) {
                let _ = fs::remove_file(path);
            }
        }

        Ok(())
    }

    /// Cleans up orphaned `.tmp` files in `assets/tmp` left over from interrupted imports.
    pub fn clean_orphaned_temp_files(&self) -> Result<usize, StorageError> {
        if !self.tmp_dir.exists() {
            return Ok(0);
        }

        let mut cleaned = 0;
        let entries = fs::read_dir(&self.tmp_dir)?;
        for entry in entries.flatten() {
            let path = entry.path();
            if path.is_file() {
                if let Some(ext) = path.extension() {
                    if ext == "tmp" && fs::remove_file(&path).is_ok() {
                        cleaned += 1;
                    }
                }
            }
        }
        Ok(cleaned)
    }
}

/// Parses a string into an `AssetKind`.
fn parse_asset_kind(kind: &str) -> AssetKind {
    match kind {
        "image" => AssetKind::Image,
        "video" => AssetKind::Video,
        "audio" => AssetKind::Audio,
        "svg" => AssetKind::Svg,
        "font" => AssetKind::Font,
        _ => AssetKind::Other,
    }
}

/// Normalizes a path by resolving `.` and `..` components lexically without disk access.
fn normalize_path(path: &Path) -> PathBuf {
    let mut components = Vec::new();
    for comp in path.components() {
        match comp {
            Component::CurDir => {}
            Component::ParentDir => {
                components.pop();
            }
            comp => components.push(comp.as_os_str()),
        }
    }
    components.iter().collect()
}

/// Validates a media file path, inspecting preliminary extension and verified content signature (magic bytes).
///
/// Supports:
/// - Images: PNG, JPEG, GIF, WebP, BMP
/// - Audio: MP3, WAV, FLAC, OGG, AAC, M4A
/// - Video: MP4, MOV, MKV, WebM, AVI
/// - Vector/Font: SVG, TTF, OTF, WOFF, WOFF2
pub fn detect_and_verify_media(path: &Path) -> Result<(AssetKind, String), StorageError> {
    if !path.exists() {
        return Err(StorageError::Io(std::io::Error::new(
            std::io::ErrorKind::NotFound,
            format!("File not found: {}", path.display()),
        )));
    }
    if !path.is_file() {
        return Err(StorageError::InvalidAssetData(format!(
            "Path is not a regular file: {}",
            path.display()
        )));
    }

    let ext = path
        .extension()
        .map(|e| e.to_string_lossy().to_lowercase())
        .unwrap_or_default();

    // 1. Preliminary extension filter
    let is_known_ext = matches!(
        ext.as_str(),
        "png"
            | "jpg"
            | "jpeg"
            | "gif"
            | "webp"
            | "bmp"
            | "mp4"
            | "mov"
            | "mkv"
            | "webm"
            | "avi"
            | "mp3"
            | "wav"
            | "ogg"
            | "flac"
            | "aac"
            | "m4a"
            | "svg"
            | "ttf"
            | "otf"
            | "woff"
            | "woff2"
    );

    if !is_known_ext {
        return Err(StorageError::InvalidAssetData(format!(
            "Unsupported file extension '.{}': only image, video, audio, svg, and font files are supported",
            ext
        )));
    }

    // 2. Read first bytes to verify magic bytes / header
    let mut file = File::open(path)?;
    let mut header = [0u8; 1024];
    let bytes_read = file.read(&mut header)?;

    if bytes_read == 0 {
        return Err(StorageError::InvalidAssetData(
            "File is empty (0 bytes)".to_string(),
        ));
    }

    let slice = &header[..bytes_read];

    // 3. Content signature verification
    if slice.starts_with(&[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
        Ok((AssetKind::Image, "png".to_string()))
    } else if slice.len() >= 3 && slice[0] == 0xFF && slice[1] == 0xD8 && slice[2] == 0xFF {
        let e = if ext == "jpeg" { "jpeg" } else { "jpg" };
        Ok((AssetKind::Image, e.to_string()))
    } else if slice.starts_with(b"GIF87a") || slice.starts_with(b"GIF89a") {
        Ok((AssetKind::Image, "gif".to_string()))
    } else if slice.len() >= 12 && &slice[0..4] == b"RIFF" && &slice[8..12] == b"WEBP" {
        Ok((AssetKind::Image, "webp".to_string()))
    } else if slice.starts_with(b"BM") {
        Ok((AssetKind::Image, "bmp".to_string()))
    } else if slice.len() >= 8
        && (&slice[4..8] == b"ftyp"
            || &slice[4..8] == b"moov"
            || &slice[4..8] == b"mdat"
            || &slice[4..8] == b"wide")
    {
        if ext == "m4a" {
            Ok((AssetKind::Audio, "m4a".to_string()))
        } else {
            let e = if ext == "mov" { "mov" } else { "mp4" };
            Ok((AssetKind::Video, e.to_string()))
        }
    } else if slice.starts_with(&[0x1A, 0x45, 0xDF, 0xA3]) {
        let e = if ext == "webm" { "webm" } else { "mkv" };
        Ok((AssetKind::Video, e.to_string()))
    } else if slice.len() >= 12 && &slice[0..4] == b"RIFF" && &slice[8..12] == b"AVI " {
        Ok((AssetKind::Video, "avi".to_string()))
    } else if slice.starts_with(b"ID3")
        || (slice.len() >= 2 && slice[0] == 0xFF && (slice[1] & 0xE0) == 0xE0)
    {
        Ok((AssetKind::Audio, "mp3".to_string()))
    } else if slice.len() >= 12 && &slice[0..4] == b"RIFF" && &slice[8..12] == b"WAVE" {
        Ok((AssetKind::Audio, "wav".to_string()))
    } else if slice.starts_with(b"fLaC") {
        Ok((AssetKind::Audio, "flac".to_string()))
    } else if slice.starts_with(b"OggS") {
        Ok((AssetKind::Audio, "ogg".to_string()))
    } else if slice.len() >= 2
        && (slice.starts_with(&[0xFF, 0xF1]) || slice.starts_with(&[0xFF, 0xF9]))
    {
        Ok((AssetKind::Audio, "aac".to_string()))
    } else if ext == "svg"
        && (slice.windows(4).any(|w| w == b"<svg") || slice.windows(4).any(|w| w == b"<SVG"))
    {
        Ok((AssetKind::Svg, "svg".to_string()))
    } else if slice.starts_with(&[0x00, 0x01, 0x00, 0x00])
        || slice.starts_with(b"OTTO")
        || slice.starts_with(b"wOFF")
        || slice.starts_with(b"wOF2")
    {
        Ok((AssetKind::Font, ext))
    } else {
        Err(StorageError::InvalidAssetData(format!(
            "File content signature does not match any supported media format: {}",
            path.display()
        )))
    }
}
