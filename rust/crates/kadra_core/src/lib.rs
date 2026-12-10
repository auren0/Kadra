//! `kadra_core` — Core engine definitions, capability models, and cancellation primitives for Kadra.

pub mod api;
mod frb_generated;

pub use api::{AssetSession, DocumentSession, FfiRenderFrame, RenderSession};

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

/// Features an engine backend may provide.
/// Mirrors `EngineCapability` in `packages/kadra_engine/lib/src/engine_gateway.dart`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum EngineCapability {
    DocumentCore,
    FfmpegMedia,
    WebCodecsMedia,
    HardwareVideoDecode,
    HardwareVideoEncode,
    GpuCompositing,
    ExternalTextures,
    LocalAi,
}

/// Information describing the engine backend, version, and supported capabilities.
/// Mirrors `EngineInfo` in `packages/kadra_engine/lib/src/engine_gateway.dart`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct EngineInfo {
    pub backend: String,
    pub version: String,
    pub capabilities: Vec<EngineCapability>,
}

impl EngineInfo {
    /// Returns default engine info for the native Rust core.
    pub fn current() -> Self {
        Self {
            backend: "rust-core".to_string(),
            version: env!("CARGO_PKG_VERSION").to_string(),
            capabilities: vec![EngineCapability::DocumentCore],
        }
    }

    /// Checks if a capability is supported.
    pub fn supports(&self, capability: EngineCapability) -> bool {
        self.capabilities.contains(&capability)
    }
}

/// Simple health check and ping function.
pub fn ping() -> &'static str {
    "pong"
}

/// Cooperative cancellation token shared across threads and tasks.
///
/// Thread-safe, clonable handle holding an atomic cancellation flag.
/// Multiple clones observe the same cancellation state.
#[derive(Debug, Clone, Default)]
pub struct CancellationToken {
    cancelled: Arc<AtomicBool>,
}

impl CancellationToken {
    /// Creates a new uncancelled token.
    pub fn new() -> Self {
        Self {
            cancelled: Arc::new(AtomicBool::new(false)),
        }
    }

    /// Requests cancellation. Safe to call multiple times.
    pub fn cancel(&self) {
        self.cancelled.store(true, Ordering::Release);
    }

    /// Checks if cancellation has been requested.
    pub fn is_cancelled(&self) -> bool {
        self.cancelled.load(Ordering::Acquire)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::mpsc;
    use std::thread;
    use std::time::Duration;

    #[test]
    fn test_ping_works() {
        assert_eq!(ping(), "pong");
    }

    #[test]
    fn test_engine_info_returns_correct_data() {
        let info = EngineInfo::current();
        assert_eq!(info.backend, "rust-core");
        assert_eq!(info.version, env!("CARGO_PKG_VERSION"));
        assert!(info.supports(EngineCapability::DocumentCore));
        assert!(!info.supports(EngineCapability::HardwareVideoEncode));
    }

    #[test]
    fn test_new_cancellation_token_is_not_cancelled() {
        let token = CancellationToken::new();
        assert!(!token.is_cancelled());
    }

    #[test]
    fn test_cancellation_changes_state() {
        let token = CancellationToken::new();
        token.cancel();
        assert!(token.is_cancelled());
    }

    #[test]
    fn test_repeated_cancellation_is_safe() {
        let token = CancellationToken::new();
        token.cancel();
        token.cancel();
        assert!(token.is_cancelled());
    }

    #[test]
    fn test_cancellation_visible_from_another_thread() {
        let token = CancellationToken::new();
        let token_clone = token.clone();

        let handle = thread::spawn(move || {
            let mut counter = 0;
            while !token_clone.is_cancelled() {
                thread::sleep(Duration::from_millis(5));
                counter += 1;
                if counter > 200 {
                    panic!("Timeout waiting for cancellation token");
                }
            }
            assert!(token_clone.is_cancelled());
        });

        thread::sleep(Duration::from_millis(20));
        token.cancel();

        handle.join().expect("Worker thread panicked");
        assert!(token.is_cancelled());
    }

    #[test]
    fn test_api_ping_and_info() {
        assert_eq!(api::ping(), "pong");
        let info = api::engine_info();
        assert_eq!(info.backend, "rust-core");
        assert!(api::supports_capability(EngineCapability::DocumentCore));
        assert!(!api::supports_capability(
            EngineCapability::HardwareVideoDecode
        ));
    }

    // Helper fake sink for pure Rust testing of the synthetic task logic
    struct TestProgressSink {
        sender: mpsc::Sender<api::TaskProgress>,
    }

    impl TestProgressSink {
        fn new() -> (Self, mpsc::Receiver<api::TaskProgress>) {
            let (sender, receiver) = mpsc::channel();
            (Self { sender }, receiver)
        }

        fn send(&self, progress: api::TaskProgress) -> Result<(), ()> {
            self.sender.send(progress).map_err(|_| ())
        }
    }

    // Pure Rust runner exercising the same logic as api::run_synthetic_task
    fn run_task_with_sender(
        token: &CancellationToken,
        sink: &TestProgressSink,
        steps: u32,
        fail_at_step: Option<u32>,
    ) {
        for i in 0..steps {
            if token.is_cancelled() {
                return;
            }
            if let Some(fail_step) = fail_at_step {
                if i == fail_step {
                    let _ = sink.send(api::TaskProgress {
                        fraction: i as f64 / steps as f64,
                        message: None,
                        error: Some(format!("simulated failure at step {i}")),
                    });
                    return;
                }
            }
            let fraction = (i + 1) as f64 / steps as f64;
            let progress = api::TaskProgress {
                fraction,
                message: Some(format!("Step {}/{}", i + 1, steps)),
                error: None,
            };
            if sink.send(progress).is_err() {
                return;
            }
        }
    }

    #[test]
    fn test_task_successful_completion_and_progress_order() {
        let token = CancellationToken::new();
        let (sink, rx) = TestProgressSink::new();
        run_task_with_sender(&token, &sink, 4, None);
        drop(sink);

        let events: Vec<_> = rx.into_iter().collect();
        assert_eq!(events.len(), 4);
        assert_eq!(events[0].fraction, 0.25);
        assert_eq!(events[0].error, None);
        assert_eq!(events[1].fraction, 0.5);
        assert_eq!(events[2].fraction, 0.75);
        assert_eq!(events[3].fraction, 1.0);
    }

    #[test]
    fn test_task_cancellation_stops_work() {
        let token = CancellationToken::new();
        token.cancel();
        let (sink, rx) = TestProgressSink::new();
        run_task_with_sender(&token, &sink, 10, None);
        drop(sink);
        let events: Vec<_> = rx.into_iter().collect();
        assert_eq!(events.len(), 0);
    }

    #[test]
    fn test_task_error_handling() {
        let token = CancellationToken::new();
        let (sink, rx) = TestProgressSink::new();
        run_task_with_sender(&token, &sink, 5, Some(2));
        drop(sink);
        let events: Vec<_> = rx.into_iter().collect();
        assert_eq!(events.len(), 3);
        assert_eq!(events[0].error, None);
        assert_eq!(events[1].error, None);
        assert_eq!(
            events[2].error.as_deref(),
            Some("simulated failure at step 2")
        );
    }

    #[test]
    fn test_parallel_independent_tasks() {
        let token1 = CancellationToken::new();
        let token2 = CancellationToken::new();
        token2.cancel();

        let (sink1, rx1) = TestProgressSink::new();
        let (sink2, rx2) = TestProgressSink::new();

        let t1 = thread::spawn(move || run_task_with_sender(&token1, &sink1, 3, None));
        let t2 = thread::spawn(move || run_task_with_sender(&token2, &sink2, 5, None));

        t1.join().unwrap();
        t2.join().unwrap();

        assert_eq!(rx1.into_iter().count(), 3);
        assert_eq!(rx2.into_iter().count(), 0);
    }

    #[test]
    fn test_document_session_lifecycle() {
        let session = DocumentSession::new_empty(
            "proj-test".to_string(),
            "Test Project".to_string(),
            1920,
            1080,
        )
        .unwrap();

        assert!(!session.is_closed());
        assert!(!session.can_undo().unwrap());
        assert!(!session.can_redo().unwrap());
        assert_eq!(session.undo_count().unwrap(), 0);
        assert_eq!(session.redo_count().unwrap(), 0);

        // Get JSON snapshot
        let json = session.get_json().unwrap();
        assert!(json.contains("Test Project"));

        // Rename scene via DocumentOp JSON
        // First add a scene
        let add_scene_op = r#"{
            "type": "rename_scene",
            "scene_id": "nonexistent",
            "new_name": "New Name",
            "old_name": "Old Name"
        }"#;

        // Applying op with nonexistent scene returns error, document remains intact
        let res = session.apply_op(add_scene_op.to_string());
        assert!(res.is_err());

        // Close session
        session.close().unwrap();
        assert!(session.is_closed());

        // Operations after close return error
        assert!(session.get_json().is_err());
        assert!(session.undo().is_err());
        assert!(session.can_undo().is_err());
    }

    #[test]
    fn test_document_session_sample_and_undo_redo() {
        let session =
            DocumentSession::create_sample("sample-proj".to_string(), "Sample Title".to_string())
                .unwrap();

        let json = session.get_json().unwrap();
        assert!(json.contains("Design with Kadra"));

        // Rename page 1
        let rename_op = r#"{
            "type": "rename_scene",
            "scene_id": "scene-page-1",
            "new_name": "Renamed Page",
            "old_name": "Page 1"
        }"#;

        session.apply_op(rename_op.to_string()).unwrap();
        assert!(session.can_undo().unwrap());
        assert_eq!(session.undo_count().unwrap(), 1);
        assert!(!session.can_redo().unwrap());

        let json_renamed = session.get_json().unwrap();
        assert!(json_renamed.contains("Renamed Page"));

        // Undo
        session.undo().unwrap();
        assert!(!session.can_undo().unwrap());
        assert!(session.can_redo().unwrap());
        assert_eq!(session.redo_count().unwrap(), 1);

        let json_undone = session.get_json().unwrap();
        assert!(json_undone.contains("Page 1"));

        // Redo
        session.redo().unwrap();
        assert!(session.can_undo().unwrap());
        assert!(!session.can_redo().unwrap());

        let json_redone = session.get_json().unwrap();
        assert!(json_redone.contains("Renamed Page"));
    }

    #[test]
    fn test_document_session_gesture_coalescing() {
        let session =
            DocumentSession::create_sample("gesture-proj".to_string(), "Gesture Title".to_string())
                .unwrap();

        assert!(!session.is_gesture_active().unwrap());
        session.begin_gesture("Drag Object".to_string()).unwrap();
        assert!(session.is_gesture_active().unwrap());

        // Update gesture transform
        let update_op = r#"{
            "type": "update_transform",
            "scene_id": "scene-page-1",
            "node_id": "node-card-bg",
            "new_transform": {
                "position": { "type": "static", "value": { "x": 600.0, "y": 600.0 } },
                "size": { "width": 880.0, "height": 880.0 },
                "scale": { "type": "static", "value": { "x": 1.0, "y": 1.0 } },
                "rotation_deg": { "type": "static", "value": 0.0 },
                "anchor": { "x": 0.5, "y": 0.5 }
            },
            "old_transform": {
                "position": { "type": "static", "value": { "x": 540.0, "y": 540.0 } },
                "size": { "width": 880.0, "height": 880.0 },
                "scale": { "type": "static", "value": { "x": 1.0, "y": 1.0 } },
                "rotation_deg": { "type": "static", "value": 0.0 },
                "anchor": { "x": 0.5, "y": 0.5 }
            }
        }"#;

        session.update_gesture(update_op.to_string()).unwrap();

        // Commit gesture
        let committed = session.commit_gesture().unwrap();
        assert!(committed);
        assert!(!session.is_gesture_active().unwrap());
        assert_eq!(session.undo_count().unwrap(), 1);

        // Undo restores position
        session.undo().unwrap();
        let json = session.get_json().unwrap();
        assert!(json.contains("540.0"));
    }

    #[test]
    fn test_document_session_isolation() {
        let s1 = DocumentSession::create_sample("s1".to_string(), "Doc 1".to_string()).unwrap();
        let s2 = DocumentSession::create_sample("s2".to_string(), "Doc 2".to_string()).unwrap();

        let op = r#"{
            "type": "rename_scene",
            "scene_id": "scene-page-1",
            "new_name": "Only in Doc 1",
            "old_name": "Page 1"
        }"#;

        s1.apply_op(op.to_string()).unwrap();
        assert!(s1.can_undo().unwrap());
        assert!(!s2.can_undo().unwrap()); // s2 is unaffected!

        let j1 = s1.get_json().unwrap();
        let j2 = s2.get_json().unwrap();
        assert!(j1.contains("Only in Doc 1"));
        assert!(!j2.contains("Only in Doc 1"));
        assert!(j2.contains("Page 1"));
    }

    #[test]
    fn test_asset_session_lifecycle_and_import() {
        let session = api::open_in_memory_asset_session().unwrap();
        assert!(!session.is_closed());

        let temp_dir = std::env::temp_dir().join(format!("kadra_test_{}", std::process::id()));
        std::fs::create_dir_all(&temp_dir).unwrap();

        let file_path = temp_dir.join("test_image.png");
        let mut png_bytes = vec![0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
        png_bytes.extend(vec![0; 50]);
        std::fs::write(&file_path, &png_bytes).unwrap();

        let import_res = session
            .import_asset(
                file_path.to_string_lossy().to_string(),
                Some("Test Image.png".to_string()),
            )
            .unwrap();

        assert_eq!(import_res.record.name, "Test Image.png");
        assert_eq!(import_res.record.kind, api::FfiAssetKind::Image);
        assert!(!import_res.is_deduplicated);

        // List assets
        let assets = session.list_assets().unwrap();
        assert_eq!(assets.len(), 1);
        assert_eq!(assets[0].id, import_res.record.id);

        // Integrity
        let integrity = session
            .verify_asset_integrity(import_res.record.id.clone())
            .unwrap();
        assert_eq!(integrity, api::FfiAssetIntegrity::Valid);

        // Deduplication
        let dup_res = session
            .import_asset(file_path.to_string_lossy().to_string(), None)
            .unwrap();
        assert!(dup_res.is_deduplicated);

        // Close
        session.close().unwrap();
        assert!(session.is_closed());
        assert!(session.list_assets().is_err());

        let _ = std::fs::remove_dir_all(&temp_dir);
    }

    #[test]
    fn test_render_session_lifecycle() {
        let session = api::open_empty_render_session("Test Design".to_string(), 200, 100).unwrap();
        assert!(!session.is_closed());

        let (w, h) = session.get_dimensions().unwrap();
        assert_eq!(w, 200);
        assert_eq!(h, 100);

        let frame = session.render_frame(0).unwrap();
        assert_eq!(frame.width, 200);
        assert_eq!(frame.height, 100);
        assert_eq!(frame.rgba_data.len(), 200 * 100 * 4);

        // Resize
        session.resize(400, 300).unwrap();
        let (w2, h2) = session.get_dimensions().unwrap();
        assert_eq!(w2, 400);
        assert_eq!(h2, 300);

        let frame2 = session.render_frame(100_000).unwrap();
        assert_eq!(frame2.width, 400);
        assert_eq!(frame2.height, 300);
        assert_eq!(frame2.rgba_data.len(), 400 * 300 * 4);

        // Close
        session.close().unwrap();
        assert!(session.is_closed());

        assert!(session.render_frame(0).is_err());
        assert!(session.resize(500, 500).is_err());
        assert!(session.get_dimensions().is_err());
    }

    #[test]
    fn test_render_session_from_sample_json() {
        let project = kadra_doc::Project::create_sample_design("sample_1", "Sample Design");
        let json = project.to_json().unwrap();

        let session = api::open_render_session(json.clone(), 0, 0).unwrap();
        assert!(!session.is_closed());

        let (w, h) = session.get_dimensions().unwrap();
        assert_eq!(w, project.settings.width);
        assert_eq!(h, project.settings.height);

        let frame = session.render_frame(0).unwrap();
        assert_eq!(frame.width, project.settings.width);
        assert_eq!(frame.height, project.settings.height);
        assert_eq!(
            frame.rgba_data.len(),
            (project.settings.width * project.settings.height * 4) as usize
        );
        assert!(frame.rendered_nodes_count > 0);

        // Test update_document
        session.update_document(json).unwrap();
        let frame_after_update = session.render_frame(0).unwrap();
        assert_eq!(
            frame_after_update.rendered_nodes_count,
            frame.rendered_nodes_count
        );
    }

    #[test]
    fn test_render_session_validation_and_errors() {
        // Zero dimensions rejected
        assert!(api::open_empty_render_session("Zero".to_string(), 0, 100).is_ok()); // 0 defaults to 1080
        assert!(RenderSession::open_from_json("invalid json".to_string(), 100, 100).is_err());

        let session = api::open_empty_render_session("Valid".to_string(), 100, 100).unwrap();
        assert!(session.resize(0, 100).is_err());
        assert!(session.resize(100, 0).is_err());
        assert!(session.resize(20_000, 100).is_err());
    }
}
