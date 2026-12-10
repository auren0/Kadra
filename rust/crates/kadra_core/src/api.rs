//! Public FFI API for `kadra_core` exposed via `flutter_rust_bridge`.

use crate::frb_generated::StreamSink;
use crate::{CancellationToken, EngineCapability, EngineInfo};
use kadra_doc::op::DocumentOp;
use kadra_doc::processor::CommandProcessor;
use kadra_doc::project::Project;
use kadra_doc::spec::{CanvasSpec, ColorRgba, ColorSpace, ProjectMode};
use kadra_doc::time::FrameRate;
use kadra_doc::validation::Validate;
use std::sync::Mutex;
use std::thread;
use std::time::Duration;

/// An isolated, thread-safe session managing a document, its undo/redo history,
/// and continuous gestures in Rust.
pub struct DocumentSession {
    inner: Mutex<Option<CommandProcessor>>,
}

impl DocumentSession {
    /// Creates a new empty document session with given ID, title, and canvas dimensions.
    pub fn new_empty(id: String, title: String, width: u32, height: u32) -> Result<Self, String> {
        let width = if width == 0 { 1080 } else { width };
        let height = if height == 0 { 1080 } else { height };

        let spec = CanvasSpec {
            width,
            height,
            frame_rate: FrameRate::fps_30(),
            color_space: ColorSpace::Srgb,
            sample_rate: 48000,
            mode: ProjectMode::Design,
            background_color: ColorRgba::WHITE,
        };

        let project = Project::new_empty(id, title, spec);
        project
            .validate()
            .map_err(|e| format!("Validation error: {e}"))?;

        let processor = CommandProcessor::new(project);
        Ok(Self {
            inner: Mutex::new(Some(processor)),
        })
    }

    /// Creates a sample graphic design document session for demo and testing.
    pub fn create_sample(id: String, title: String) -> Result<Self, String> {
        let project = Project::create_sample_design(id, title);
        project
            .validate()
            .map_err(|e| format!("Validation error: {e}"))?;

        let processor = CommandProcessor::new(project);
        Ok(Self {
            inner: Mutex::new(Some(processor)),
        })
    }

    /// Opens an existing document from serialized JSON string into a new session.
    pub fn from_json(json: String) -> Result<Self, String> {
        let project = Project::from_json(&json).map_err(|e| format!("JSON parsing error: {e}"))?;
        project
            .validate()
            .map_err(|e| format!("Validation error: {e}"))?;

        let processor = CommandProcessor::new(project);
        Ok(Self {
            inner: Mutex::new(Some(processor)),
        })
    }

    /// Returns the current serialized JSON snapshot of the document.
    pub fn get_json(&self) -> Result<String, String> {
        self.with_processor(|p| {
            p.project()
                .to_json()
                .map_err(|e| format!("JSON serialization error: {e}"))
        })
    }

    /// Applies a reversible document mutation represented as serialized JSON.
    pub fn apply_op(&self, op_json: String) -> Result<(), String> {
        let op: DocumentOp =
            serde_json::from_str(&op_json).map_err(|e| format!("Invalid operation JSON: {e}"))?;

        self.with_processor_mut(|p| p.apply(op).map_err(|e| format!("Operation error: {e}")))
    }

    /// Undoes the most recent operation.
    pub fn undo(&self) -> Result<(), String> {
        self.with_processor_mut(|p| {
            p.undo().map_err(|e| format!("Undo error: {e}"))?;
            Ok(())
        })
    }

    /// Redoes the most recently undone operation.
    pub fn redo(&self) -> Result<(), String> {
        self.with_processor_mut(|p| {
            p.redo().map_err(|e| format!("Redo error: {e}"))?;
            Ok(())
        })
    }

    /// Returns true if an operation can be undone.
    pub fn can_undo(&self) -> Result<bool, String> {
        self.with_processor(|p| Ok(p.can_undo()))
    }

    /// Returns true if an operation can be redone.
    pub fn can_redo(&self) -> Result<bool, String> {
        self.with_processor(|p| Ok(p.can_redo()))
    }

    /// Number of available undo steps.
    pub fn undo_count(&self) -> Result<u32, String> {
        self.with_processor(|p| Ok(p.undo_count() as u32))
    }

    /// Number of available redo steps.
    pub fn redo_count(&self) -> Result<u32, String> {
        self.with_processor(|p| Ok(p.redo_count() as u32))
    }

    /// Clears undo and redo history.
    pub fn clear_history(&self) -> Result<(), String> {
        self.with_processor_mut(|p| {
            p.clear_history()
                .map_err(|e| format!("Clear history error: {e}"))
        })
    }

    /// Starts a continuous gesture session.
    pub fn begin_gesture(&self, label: String) -> Result<(), String> {
        self.with_processor_mut(|p| {
            p.begin_gesture(label)
                .map_err(|e| format!("Begin gesture error: {e}"))
        })
    }

    /// Updates in-place preview during an active gesture.
    pub fn update_gesture(&self, op_json: String) -> Result<(), String> {
        let op: DocumentOp =
            serde_json::from_str(&op_json).map_err(|e| format!("Invalid gesture op JSON: {e}"))?;

        self.with_processor_mut(|p| {
            p.update_gesture(op)
                .map_err(|e| format!("Update gesture error: {e}"))
        })
    }

    /// Commits active gesture into an undo step (or suppresses if zero-delta).
    pub fn commit_gesture(&self) -> Result<bool, String> {
        self.with_processor_mut(|p| {
            p.commit_gesture()
                .map_err(|e| format!("Commit gesture error: {e}"))
        })
    }

    /// Cancels active gesture and restores initial states.
    pub fn cancel_gesture(&self) -> Result<(), String> {
        self.with_processor_mut(|p| {
            p.cancel_gesture()
                .map_err(|e| format!("Cancel gesture error: {e}"))
        })
    }

    /// Checks if a gesture is currently active.
    pub fn is_gesture_active(&self) -> Result<bool, String> {
        self.with_processor(|p| Ok(p.is_gesture_active()))
    }

    /// Hit-tests a 2D point against the active document scene, returning the top-most struck node ID.
    pub fn hit_test(
        &self,
        scene_id: Option<String>,
        x: f64,
        y: f64,
        time_micros: i64,
    ) -> Result<Option<String>, String> {
        self.with_processor(|p| {
            let project = p.project();
            let scene = if let Some(ref sid) = scene_id {
                project
                    .find_scene(&kadra_doc::SceneId::new(sid))
                    .ok_or_else(|| format!("Scene '{sid}' not found"))?
            } else {
                project
                    .scenes
                    .first()
                    .ok_or_else(|| "Project contains no scenes".to_string())?
            };

            let pt = kadra_doc::Point2D::new(x, y);
            let time = kadra_doc::TimeMicros(time_micros);
            let hit = kadra_render::hit_test(scene, pt, time, false);
            Ok(hit.map(|h| h.node_id.to_string()))
        })
    }

    /// Computes spatial bounds for all visual nodes in the scene.
    pub fn get_scene_node_bounds(
        &self,
        scene_id: Option<String>,
        time_micros: i64,
    ) -> Result<Vec<SceneNodeBounds>, String> {
        self.with_processor(|p| {
            let project = p.project();
            let scene = if let Some(ref sid) = scene_id {
                project
                    .find_scene(&kadra_doc::SceneId::new(sid))
                    .ok_or_else(|| format!("Scene '{sid}' not found"))?
            } else {
                project
                    .scenes
                    .first()
                    .ok_or_else(|| "Project contains no scenes".to_string())?
            };

            let time = kadra_doc::TimeMicros(time_micros);
            let bounds_list = kadra_render::compute_scene_node_bounds(scene, time, false);
            Ok(bounds_list
                .into_iter()
                .map(|b| SceneNodeBounds {
                    node_id: b.node_id.to_string(),
                    parent_id: b.parent_id.map(|p| p.to_string()),
                    is_visible: b.is_visible,
                    is_locked: b.is_locked,
                    z_index: b.z_index,
                    aabb_x: b.aabb.x,
                    aabb_y: b.aabb.y,
                    aabb_width: b.aabb.width,
                    aabb_height: b.aabb.height,
                    corner_tl_x: b.corners[0].x,
                    corner_tl_y: b.corners[0].y,
                    corner_tr_x: b.corners[1].x,
                    corner_tr_y: b.corners[1].y,
                    corner_br_x: b.corners[2].x,
                    corner_br_y: b.corners[2].y,
                    corner_bl_x: b.corners[3].x,
                    corner_bl_y: b.corners[3].y,
                    center_x: b.center.x,
                    center_y: b.center.y,
                    rotation_deg: b.rotation_deg,
                })
                .collect())
        })
    }

    /// Closes the session and releases the document and history memory.
    pub fn close(&self) -> Result<(), String> {
        let mut guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        *guard = None;
        Ok(())
    }

    /// Checks if the session has been closed.
    pub fn is_closed(&self) -> bool {
        match self.inner.lock() {
            Ok(guard) => guard.is_none(),
            Err(_) => true,
        }
    }

    fn with_processor<F, R>(&self, f: F) -> Result<R, String>
    where
        F: FnOnce(&CommandProcessor) -> Result<R, String>,
    {
        let guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        match guard.as_ref() {
            Some(processor) => f(processor),
            None => Err("Document session is closed".to_string()),
        }
    }

    fn with_processor_mut<F, R>(&self, f: F) -> Result<R, String>
    where
        F: FnOnce(&mut CommandProcessor) -> Result<R, String>,
    {
        let mut guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        match guard.as_mut() {
            Some(processor) => f(processor),
            None => Err("Document session is closed".to_string()),
        }
    }
}

/// Creates a new empty document session with canvas dimensions.
pub fn create_document_session(
    id: String,
    title: String,
    width: u32,
    height: u32,
) -> Result<DocumentSession, String> {
    DocumentSession::new_empty(id, title, width, height)
}

/// Creates a sample graphic design document session for demo and testing.
pub fn create_sample_document_session(
    id: String,
    title: String,
) -> Result<DocumentSession, String> {
    DocumentSession::create_sample(id, title)
}

/// Opens an existing document from serialized JSON into a session.
pub fn open_document_session(json: String) -> Result<DocumentSession, String> {
    DocumentSession::from_json(json)
}

/// Returns engine status and capability information.
pub fn engine_info() -> EngineInfo {
    EngineInfo::current()
}

/// Simple health check and ping function.
pub fn ping() -> String {
    crate::ping().to_string()
}

/// Check if a specific engine capability is supported.
pub fn supports_capability(capability: EngineCapability) -> bool {
    EngineInfo::current().supports(capability)
}

/// Create a new cooperative cancellation token.
pub fn create_cancellation_token() -> CancellationToken {
    CancellationToken::new()
}

/// Cancel a cooperative cancellation token.
pub fn cancel_token(token: &CancellationToken) {
    token.cancel();
}

/// Check if a cooperative cancellation token is cancelled.
pub fn is_token_cancelled(token: &CancellationToken) -> bool {
    token.is_cancelled()
}

/// Progress event emitted by background tasks.
#[derive(Debug, Clone, PartialEq)]
pub struct TaskProgress {
    pub fraction: f64,
    pub message: Option<String>,
    pub error: Option<String>,
}

/// Runs a synthetic background task reporting progress through a StreamSink.
pub fn run_synthetic_task(
    token: &CancellationToken,
    sink: StreamSink<TaskProgress>,
    steps: u32,
    step_duration_ms: u64,
    fail_at_step: Option<u32>,
) {
    for i in 0..steps {
        if token.is_cancelled() {
            return;
        }

        if let Some(fail_step) = fail_at_step {
            if i == fail_step {
                let _ = sink.add(TaskProgress {
                    fraction: i as f64 / steps as f64,
                    message: None,
                    error: Some(format!("simulated failure at step {i}")),
                });
                return;
            }
        }

        if step_duration_ms > 0 {
            thread::sleep(Duration::from_millis(step_duration_ms));
        }

        if token.is_cancelled() {
            return;
        }

        let fraction = (i + 1) as f64 / steps as f64;
        let progress = TaskProgress {
            fraction,
            message: Some(format!("Step {}/{}", i + 1, steps)),
            error: None,
        };

        if sink.add(progress).is_err() {
            // Dart closed the stream
            return;
        }
    }
}

/// Asset media type classified by Kadra.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiAssetKind {
    Image,
    Video,
    Audio,
    Svg,
    Font,
    Other,
}

impl From<kadra_doc::asset::AssetKind> for FfiAssetKind {
    fn from(k: kadra_doc::asset::AssetKind) -> Self {
        match k {
            kadra_doc::asset::AssetKind::Image => FfiAssetKind::Image,
            kadra_doc::asset::AssetKind::Video => FfiAssetKind::Video,
            kadra_doc::asset::AssetKind::Audio => FfiAssetKind::Audio,
            kadra_doc::asset::AssetKind::Svg => FfiAssetKind::Svg,
            kadra_doc::asset::AssetKind::Font => FfiAssetKind::Font,
            kadra_doc::asset::AssetKind::Other => FfiAssetKind::Other,
        }
    }
}

/// Metadata record of an imported media asset in Kadra storage.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiAssetRecord {
    pub id: String,
    pub hash: String,
    pub name: String,
    pub kind: FfiAssetKind,
    pub file_extension: String,
    pub byte_size: u64,
    pub rel_path: String,
    pub created_at_ms: i64,
}

/// Result of verifying the on-disk SHA-256 hash of an asset.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiAssetIntegrity {
    Valid,
    Missing,
    Corrupted,
}

impl From<kadra_storage::AssetIntegrity> for FfiAssetIntegrity {
    fn from(i: kadra_storage::AssetIntegrity) -> Self {
        match i {
            kadra_storage::AssetIntegrity::Valid => FfiAssetIntegrity::Valid,
            kadra_storage::AssetIntegrity::Missing { .. } => FfiAssetIntegrity::Missing,
            kadra_storage::AssetIntegrity::Corrupted { .. } => FfiAssetIntegrity::Corrupted,
        }
    }
}

/// Status returned after importing an asset into the store.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiImportResult {
    pub record: FfiAssetRecord,
    pub is_deduplicated: bool,
}

/// A thread-safe, isolated session managing the content-addressed asset store
/// and SQLite metadata registry in Rust.
pub struct AssetSession {
    inner: Mutex<Option<kadra_storage::ProjectStore>>,
}

impl AssetSession {
    /// Opens or creates an asset store inside `storage_dir`.
    ///
    /// If `storage_dir` is empty, defaults to `<temp_dir>/kadra_storage`.
    pub fn open(storage_dir: String) -> Result<Self, String> {
        let path = if storage_dir.trim().is_empty() {
            std::env::temp_dir().join("kadra_storage")
        } else {
            std::path::PathBuf::from(storage_dir.trim())
        };

        let store = kadra_storage::ProjectStore::open(&path)
            .map_err(|e| format!("Failed to open asset store at {:?}: {e}", path))?;

        Ok(Self {
            inner: Mutex::new(Some(store)),
        })
    }

    /// Opens an in-memory asset store for ephemeral testing.
    pub fn open_in_memory() -> Result<Self, String> {
        let store = kadra_storage::ProjectStore::open_in_memory()
            .map_err(|e| format!("Failed to open in-memory asset store: {e}"))?;

        Ok(Self {
            inner: Mutex::new(Some(store)),
        })
    }

    /// Imports a media asset file from `file_path`, checking magic bytes and calculating SHA-256.
    pub fn import_asset(
        &self,
        file_path: String,
        preferred_name: Option<String>,
    ) -> Result<FfiImportResult, String> {
        let guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        let store = guard
            .as_ref()
            .ok_or_else(|| "AssetSession is closed".to_string())?;

        let path = std::path::Path::new(&file_path);
        let imported = store
            .import_media_file(path, preferred_name.as_deref(), None)
            .map_err(|e| format!("Import failed: {e}"))?;

        let stored = store
            .get_stored_asset(imported.entry.id.as_str())
            .map_err(|e| format!("Failed to get stored metadata: {e}"))?;

        Ok(FfiImportResult {
            record: FfiAssetRecord {
                id: imported.entry.id.to_string(),
                hash: imported.entry.hash,
                name: imported.entry.name,
                kind: FfiAssetKind::from(imported.entry.kind),
                file_extension: imported.entry.file_extension,
                byte_size: imported.entry.byte_size,
                rel_path: imported.rel_path,
                created_at_ms: stored.created_at_ms,
            },
            is_deduplicated: imported.is_deduplicated,
        })
    }

    /// Returns all assets registered in the store, ordered by newest first.
    pub fn list_assets(&self) -> Result<Vec<FfiAssetRecord>, String> {
        let guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        let store = guard
            .as_ref()
            .ok_or_else(|| "AssetSession is closed".to_string())?;

        let list = store
            .list_assets()
            .map_err(|e| format!("Failed to list assets: {e}"))?;

        Ok(list
            .into_iter()
            .map(|a| FfiAssetRecord {
                id: a.entry.id.to_string(),
                hash: a.entry.hash,
                name: a.entry.name,
                kind: FfiAssetKind::from(a.entry.kind),
                file_extension: a.entry.file_extension,
                byte_size: a.entry.byte_size,
                rel_path: a.rel_path,
                created_at_ms: a.created_at_ms,
            })
            .collect())
    }

    /// Retrieves asset record by its unique identifier.
    pub fn get_asset(&self, asset_id: String) -> Result<Option<FfiAssetRecord>, String> {
        let guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        let store = guard
            .as_ref()
            .ok_or_else(|| "AssetSession is closed".to_string())?;

        match store.get_stored_asset(&asset_id) {
            Ok(a) => Ok(Some(FfiAssetRecord {
                id: a.entry.id.to_string(),
                hash: a.entry.hash,
                name: a.entry.name,
                kind: FfiAssetKind::from(a.entry.kind),
                file_extension: a.entry.file_extension,
                byte_size: a.entry.byte_size,
                rel_path: a.rel_path,
                created_at_ms: a.created_at_ms,
            })),
            Err(kadra_storage::StorageError::AssetNotFound { .. }) => Ok(None),
            Err(e) => Err(format!("Failed to retrieve asset: {e}")),
        }
    }

    /// Checks on-disk cryptographic integrity (SHA-256) of an asset.
    pub fn verify_asset_integrity(&self, asset_id: String) -> Result<FfiAssetIntegrity, String> {
        let guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        let store = guard
            .as_ref()
            .ok_or_else(|| "AssetSession is closed".to_string())?;

        let integrity = store
            .verify_asset_integrity(&asset_id)
            .map_err(|e| format!("Integrity check failed: {e}"))?;

        Ok(FfiAssetIntegrity::from(integrity))
    }

    /// Deletes an asset from the store and disk if it is not referenced by any project.
    pub fn delete_asset(&self, asset_id: String) -> Result<(), String> {
        let guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        let store = guard
            .as_ref()
            .ok_or_else(|| "AssetSession is closed".to_string())?;

        store
            .delete_asset(&asset_id)
            .map_err(|e| format!("Failed to delete asset: {e}"))?;
        Ok(())
    }

    /// Closes the session and releases SQLite database locks and resources.
    pub fn close(&self) -> Result<(), String> {
        let mut guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        *guard = None;
        Ok(())
    }

    /// Returns true if the session is closed.
    pub fn is_closed(&self) -> bool {
        match self.inner.lock() {
            Ok(g) => g.is_none(),
            Err(_) => true,
        }
    }
}

/// Opens an asset session in `storage_dir`.
pub fn open_asset_session(storage_dir: String) -> Result<AssetSession, String> {
    AssetSession::open(storage_dir)
}

/// Opens an in-memory asset session.
pub fn open_in_memory_asset_session() -> Result<AssetSession, String> {
    AssetSession::open_in_memory()
}

/// Spatial bounding box and geometry metadata of a scene node in canvas space.
#[derive(Debug, Clone)]
pub struct SceneNodeBounds {
    pub node_id: String,
    pub parent_id: Option<String>,
    pub is_visible: bool,
    pub is_locked: bool,
    pub z_index: i32,
    pub aabb_x: f64,
    pub aabb_y: f64,
    pub aabb_width: f64,
    pub aabb_height: f64,
    pub corner_tl_x: f64,
    pub corner_tl_y: f64,
    pub corner_tr_x: f64,
    pub corner_tr_y: f64,
    pub corner_br_x: f64,
    pub corner_br_y: f64,
    pub corner_bl_x: f64,
    pub corner_bl_y: f64,
    pub center_x: f64,
    pub center_y: f64,
    pub rotation_deg: f64,
}

/// Output RGBA frame rendered from a Kadra scene or project.
#[derive(Debug, Clone)]
pub struct FfiRenderFrame {
    pub width: u32,
    pub height: u32,
    pub rgba_data: Vec<u8>,
    pub timestamp_us: i64,
    pub rendered_nodes_count: usize,
}

/// Metadata record for a typography font loaded in the rendering session.
#[derive(Debug, Clone, serde::Serialize, serde::Deserialize)]
pub struct FfiLoadedFont {
    pub id: String,
    pub family: String,
    pub weight: u16,
    pub style: String,
    pub sha256_hash: String,
    pub byte_size: usize,
    pub is_fallback: bool,
}

impl From<kadra_render::LoadedFontInfo> for FfiLoadedFont {
    fn from(info: kadra_render::LoadedFontInfo) -> Self {
        Self {
            id: info.id,
            family: info.family,
            weight: info.weight,
            style: info.style,
            sha256_hash: info.sha256_hash,
            byte_size: info.byte_size,
            is_fallback: info.is_fallback,
        }
    }
}

struct InnerRenderSession {
    renderer: kadra_render::SceneRenderer,
    project: Project,
    viewport_width: u32,
    viewport_height: u32,
}

/// An isolated, thread-safe session orchestrating 2D scene rendering in Rust.
pub struct RenderSession {
    inner: Mutex<Option<InnerRenderSession>>,
}

impl RenderSession {
    fn with_inner<F, R>(&self, f: F) -> Result<R, String>
    where
        F: FnOnce(&InnerRenderSession) -> Result<R, String>,
    {
        let guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        let inner = guard
            .as_ref()
            .ok_or_else(|| "RenderSession is closed".to_string())?;
        f(inner)
    }

    fn with_inner_mut<F, R>(&self, f: F) -> Result<R, String>
    where
        F: FnOnce(&mut InnerRenderSession) -> Result<R, String>,
    {
        let mut guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        let inner = guard
            .as_mut()
            .ok_or_else(|| "RenderSession is closed".to_string())?;
        f(inner)
    }

    /// Opens a render session from serialized project JSON string.
    pub fn open_from_json(project_json: String, width: u32, height: u32) -> Result<Self, String> {
        let project =
            Project::from_json(&project_json).map_err(|e| format!("JSON parsing error: {e}"))?;
        project
            .validate()
            .map_err(|e| format!("Validation error: {e}"))?;

        let vp_width = if width == 0 {
            project.settings.width
        } else {
            width
        };
        let vp_height = if height == 0 {
            project.settings.height
        } else {
            height
        };

        Self::validate_dimensions(vp_width, vp_height)?;

        let session = InnerRenderSession {
            renderer: kadra_render::SceneRenderer::new(),
            project,
            viewport_width: vp_width,
            viewport_height: vp_height,
        };

        Ok(Self {
            inner: Mutex::new(Some(session)),
        })
    }

    /// Opens an empty design render session.
    pub fn open_empty(title: String, width: u32, height: u32) -> Result<Self, String> {
        let width = if width == 0 { 1080 } else { width };
        let height = if height == 0 { 1080 } else { height };

        Self::validate_dimensions(width, height)?;

        let spec = CanvasSpec {
            width,
            height,
            frame_rate: FrameRate::fps_30(),
            color_space: ColorSpace::Srgb,
            sample_rate: 48000,
            mode: ProjectMode::Design,
            background_color: ColorRgba::WHITE,
        };

        let mut project = Project::new_empty("render_project", title, spec);
        project.scenes.push(kadra_doc::Scene::new(
            "scene-page-1",
            "Page 1",
            kadra_doc::TimeMicros(5_000_000),
        ));
        project
            .validate()
            .map_err(|e| format!("Validation error: {e}"))?;

        let session = InnerRenderSession {
            renderer: kadra_render::SceneRenderer::new(),
            project,
            viewport_width: width,
            viewport_height: height,
        };

        Ok(Self {
            inner: Mutex::new(Some(session)),
        })
    }

    fn validate_dimensions(width: u32, height: u32) -> Result<(), String> {
        if width == 0 || height == 0 {
            return Err("Canvas dimensions must be strictly positive".to_string());
        }
        if width > 16384 || height > 16384 {
            return Err(format!(
                "Canvas dimensions exceed maximum supported limit of 16384: {width}x{height}"
            ));
        }
        let total_pixels = (width as usize)
            .checked_mul(height as usize)
            .ok_or_else(|| "Dimension multiplication overflowed".to_string())?;
        total_pixels
            .checked_mul(4)
            .ok_or_else(|| "Buffer byte size overflowed".to_string())?;
        Ok(())
    }

    /// Renders a frame of the first scene at the given timestamp in microseconds.
    pub fn render_frame(&self, time_micros: i64) -> Result<FfiRenderFrame, String> {
        self.render_scene_internal(None, time_micros)
    }

    /// Renders a frame of the specified scene at the given timestamp in microseconds.
    pub fn render_scene(
        &self,
        scene_id: String,
        time_micros: i64,
    ) -> Result<FfiRenderFrame, String> {
        self.render_scene_internal(Some(kadra_doc::SceneId::new(scene_id)), time_micros)
    }

    fn render_scene_internal(
        &self,
        scene_id: Option<kadra_doc::SceneId>,
        time_micros: i64,
    ) -> Result<FfiRenderFrame, String> {
        self.with_inner_mut(|s| {
            if s.project.scenes.is_empty() {
                let width = s.viewport_width;
                let height = s.viewport_height;
                let total_bytes = (width as usize) * (height as usize) * 4;
                let bg = s.project.settings.background_color;
                let mut rgba_data = Vec::with_capacity(total_bytes);
                for _ in 0..(width * height) {
                    rgba_data.push(bg.r);
                    rgba_data.push(bg.g);
                    rgba_data.push(bg.b);
                    rgba_data.push(bg.a);
                }
                return Ok(FfiRenderFrame {
                    width,
                    height,
                    rgba_data,
                    timestamp_us: time_micros,
                    rendered_nodes_count: 0,
                });
            }

            let options = kadra_render::RenderOptions {
                time: kadra_doc::TimeMicros(time_micros),
                viewport_size: if s.viewport_width > 0 && s.viewport_height > 0 {
                    Some(kadra_doc::Size2D::new(
                        s.viewport_width as f64,
                        s.viewport_height as f64,
                    ))
                } else {
                    None
                },
                ..Default::default()
            };

            let res = s
                .renderer
                .render_project(&s.project, scene_id.as_ref(), &options)
                .map_err(|e| format!("Rendering error: {e}"))?;

            Ok(FfiRenderFrame {
                width: res.width,
                height: res.height,
                rgba_data: res.data,
                timestamp_us: time_micros,
                rendered_nodes_count: res.rendered_nodes_count,
            })
        })
    }

    /// Updates the document project model inside the session.
    pub fn update_document(&self, project_json: String) -> Result<(), String> {
        let project =
            Project::from_json(&project_json).map_err(|e| format!("JSON parsing error: {e}"))?;
        project
            .validate()
            .map_err(|e| format!("Validation error: {e}"))?;

        self.with_inner_mut(|s| {
            s.project = project;
            Ok(())
        })
    }

    /// Hit-tests a 2D point against the active scene in RenderSession.
    pub fn hit_test(
        &self,
        scene_id: Option<String>,
        x: f64,
        y: f64,
        time_micros: i64,
    ) -> Result<Option<String>, String> {
        self.with_inner(|s| {
            let scene = if let Some(ref sid) = scene_id {
                s.project
                    .find_scene(&kadra_doc::SceneId::new(sid))
                    .ok_or_else(|| format!("Scene '{sid}' not found"))?
            } else {
                s.project
                    .scenes
                    .first()
                    .ok_or_else(|| "Project contains no scenes".to_string())?
            };

            let pt = kadra_doc::Point2D::new(x, y);
            let time = kadra_doc::TimeMicros(time_micros);
            let hit = kadra_render::hit_test(scene, pt, time, false);
            Ok(hit.map(|h| h.node_id.to_string()))
        })
    }

    /// Computes spatial bounds for all visual nodes in the scene of RenderSession.
    pub fn get_scene_node_bounds(
        &self,
        scene_id: Option<String>,
        time_micros: i64,
    ) -> Result<Vec<SceneNodeBounds>, String> {
        self.with_inner(|s| {
            let scene = if let Some(ref sid) = scene_id {
                s.project
                    .find_scene(&kadra_doc::SceneId::new(sid))
                    .ok_or_else(|| format!("Scene '{sid}' not found"))?
            } else {
                s.project
                    .scenes
                    .first()
                    .ok_or_else(|| "Project contains no scenes".to_string())?
            };

            let time = kadra_doc::TimeMicros(time_micros);
            let bounds_list = kadra_render::compute_scene_node_bounds(scene, time, false);
            Ok(bounds_list
                .into_iter()
                .map(|b| SceneNodeBounds {
                    node_id: b.node_id.to_string(),
                    parent_id: b.parent_id.map(|p| p.to_string()),
                    is_visible: b.is_visible,
                    is_locked: b.is_locked,
                    z_index: b.z_index,
                    aabb_x: b.aabb.x,
                    aabb_y: b.aabb.y,
                    aabb_width: b.aabb.width,
                    aabb_height: b.aabb.height,
                    corner_tl_x: b.corners[0].x,
                    corner_tl_y: b.corners[0].y,
                    corner_tr_x: b.corners[1].x,
                    corner_tr_y: b.corners[1].y,
                    corner_br_x: b.corners[2].x,
                    corner_br_y: b.corners[2].y,
                    corner_bl_x: b.corners[3].x,
                    corner_bl_y: b.corners[3].y,
                    center_x: b.center.x,
                    center_y: b.center.y,
                    rotation_deg: b.rotation_deg,
                })
                .collect())
        })
    }

    /// Resizes the render viewport dimensions.
    pub fn resize(&self, width: u32, height: u32) -> Result<(), String> {
        Self::validate_dimensions(width, height)?;
        self.with_inner_mut(|s| {
            s.viewport_width = width;
            s.viewport_height = height;
            Ok(())
        })
    }

    /// Returns the current (width, height) dimensions of the session.
    pub fn get_dimensions(&self) -> Result<(u32, u32), String> {
        self.with_inner(|s| Ok((s.viewport_width, s.viewport_height)))
    }

    /// Returns a list of all font faces currently loaded in the render engine.
    pub fn list_fonts(&self) -> Result<Vec<FfiLoadedFont>, String> {
        self.with_inner(|s| {
            let guard = s.renderer.font_manager();
            let fm = guard
                .lock()
                .map_err(|e| format!("FontManager lock poisoned: {e}"))?;
            Ok(fm
                .list_loaded_fonts()
                .into_iter()
                .map(FfiLoadedFont::from)
                .collect())
        })
    }

    /// Loads custom font bytes into the render session font cache.
    pub fn load_font(
        &self,
        font_bytes: Vec<u8>,
        preferred_id: Option<String>,
    ) -> Result<Vec<FfiLoadedFont>, String> {
        self.with_inner(|s| {
            let guard = s.renderer.font_manager();
            let mut fm = guard
                .lock()
                .map_err(|e| format!("FontManager lock poisoned: {e}"))?;
            let res = fm
                .load_font_data(preferred_id.as_deref(), font_bytes)
                .map_err(|e| format!("Font load failed: {e}"))?;
            Ok(res.into_iter().map(FfiLoadedFont::from).collect())
        })
    }

    /// Synchronizes project font assets from disk store into the render session.
    pub fn sync_project_fonts(&self, store_path: String) -> Result<u32, String> {
        self.with_inner_mut(|s| {
            let store = kadra_storage::AssetStore::new(store_path)
                .map_err(|e| format!("Failed to open asset store: {e}"))?;
            let count = s
                .renderer
                .sync_fonts(&store, &s.project)
                .map_err(|e| format!("Font synchronization failed: {e}"))?;
            Ok(count as u32)
        })
    }

    /// Closes the session and frees native renderer resources.
    pub fn close(&self) -> Result<(), String> {
        let mut guard = self
            .inner
            .lock()
            .map_err(|e| format!("Lock poisoned: {e}"))?;
        *guard = None;
        Ok(())
    }

    /// Returns true if the session is closed.
    pub fn is_closed(&self) -> bool {
        match self.inner.lock() {
            Ok(g) => g.is_none(),
            Err(_) => true,
        }
    }
}

/// Opens a render session from serialized project JSON string.
pub fn open_render_session(
    project_json: String,
    width: u32,
    height: u32,
) -> Result<RenderSession, String> {
    RenderSession::open_from_json(project_json, width, height)
}

/// Opens an empty design render session.
pub fn open_empty_render_session(
    title: String,
    width: u32,
    height: u32,
) -> Result<RenderSession, String> {
    RenderSession::open_empty(title, width, height)
}
