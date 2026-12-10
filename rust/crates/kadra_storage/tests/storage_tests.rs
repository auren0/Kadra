//! Comprehensive integration tests for Kadra Storage (SQLite WAL & Content-Addressed Assets).
//!
//! Covers 16 distinct functional and resilience scenarios:
//! 1. Create and load project round-trip.
//! 2. Save incremental snapshots and load latest.
//! 3. Reject unsupported schema versions (version 0 and future versions).
//! 4. List projects with metadata and sorting.
//! 5. Delete project with cascading snapshot/op-log deletion.
//! 6. Append operation log and read sequential history.
//! 7. Asset import with SHA-256 calculation and directory structure.
//! 8. Asset deduplication across duplicate content.
//! 9. Path traversal attack prevention.
//! 10. Atomic asset import (temp file cleanup + atomic rename).
//! 11. Streaming large file with bounded chunk memory and hash verification.
//! 12. Corrupt asset detection on disk.
//! 13. Missing asset detection on disk.
//! 14. Shared asset deletion protection and reference counting.
//! 15. Orphaned temp file cleanup from interrupted sessions.
//! 16. Simulated crash recovery and transaction rollback in SQLite WAL.

use kadra_doc::asset::{AssetKind, AssetMetadata};
use kadra_doc::id::{ProjectId, SceneId};
use kadra_doc::node::{NodeKind, SceneNode, TextAlignment, TextNode};
use kadra_doc::op::DocumentOp;
use kadra_doc::project::{Project, CURRENT_SCHEMA_VERSION};
use kadra_doc::scene::Scene;
use kadra_doc::spec::{CanvasSpec, ColorRgba};
use kadra_doc::time::{TimeMicros, TimeRange};
use kadra_doc::transform::{Point2D, Size2D, Transform2D};
use kadra_storage::{AssetIntegrity, AssetStore, ProjectStore, StorageError};
use sha2::{Digest, Sha256};
use std::fs::{self, File};
use std::io::Write;
use tempfile::TempDir;

/// Helper to create a valid minimal test project.
fn create_test_project(id: &str, title: &str) -> Project {
    let mut project = Project::new_empty(id, title, CanvasSpec::design_square_1080());
    project.created_at_ms = 1_700_000_000_000;
    project.updated_at_ms = 1_700_000_000_000;

    let duration = TimeMicros::from_seconds_f64(5.0);
    let mut scene = Scene::new("scene-1", "Main Page", duration);
    let full_time = TimeRange::new(TimeMicros::ZERO, duration);

    let text_node = SceneNode::new_text(
        "node-text-1",
        "Greeting Text",
        full_time,
        Transform2D::from_pos_size(Point2D::new(540.0, 540.0), Size2D::new(400.0, 100.0)),
        TextNode {
            text: "Hello Kadra".to_string(),
            font_family: "Inter".to_string(),
            font_size: 48.0,
            font_weight: 700,
            color: ColorRgba::rgb(0, 0, 0),
            alignment: TextAlignment::Center,
            letter_spacing: 0.0,
            line_height: 1.2,
            font_asset_id: None,
        },
    );
    scene.add_node(text_node);
    project.scenes.push(scene);

    project
}

// --- Test 1: Create and Load Project ---
#[test]
fn test_1_create_and_load_project() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let project = create_test_project("proj-1", "First Kadra Design");
    store.create_project(&project).unwrap();

    // Check project metadata
    let meta = store.get_project_meta(&ProjectId::new("proj-1")).unwrap();
    assert_eq!(meta.id.as_str(), "proj-1");
    assert_eq!(meta.title, "First Kadra Design");
    assert_eq!(meta.schema_version, CURRENT_SCHEMA_VERSION);
    assert_eq!(meta.snapshot_count, 1);

    // Load latest snapshot and verify deep equality
    let loaded = store
        .load_latest_snapshot(&ProjectId::new("proj-1"))
        .unwrap();
    assert_eq!(loaded.id.as_str(), "proj-1");
    assert_eq!(loaded.title, "First Kadra Design");
    assert_eq!(loaded.scenes.len(), 1);
    assert_eq!(loaded.scenes[0].nodes.len(), 1);

    let node = &loaded.scenes[0].nodes[0];
    if let NodeKind::Text(t) = &node.kind {
        assert_eq!(t.text, "Hello Kadra");
    } else {
        panic!("Expected text node");
    }
}

// --- Test 2: Save Incremental Snapshots and Load Latest ---
#[test]
fn test_2_save_snapshot_and_load_latest() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let mut project = create_test_project("proj-snaps", "Version 0");
    store.create_project(&project).unwrap();

    // Snapshot 1: modify title
    project.title = "Version 1 - Title Changed".to_string();
    project.updated_at_ms += 1000;
    let idx1 = store.save_snapshot(&project).unwrap();
    assert_eq!(idx1, 1);

    // Snapshot 2: add a second node
    project.title = "Version 2 - Node Added".to_string();
    project.updated_at_ms += 2000;
    let new_node = SceneNode::new_text(
        "node-text-2",
        "Subtitle",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size(Point2D::new(540.0, 680.0), Size2D::new(300.0, 50.0)),
        TextNode {
            text: "Subtitle text".to_string(),
            font_family: "Inter".to_string(),
            font_size: 24.0,
            font_weight: 400,
            color: ColorRgba::rgb(50, 50, 50),
            alignment: TextAlignment::Center,
            letter_spacing: 0.0,
            line_height: 1.2,
            font_asset_id: None,
        },
    );
    project.scenes[0].add_node(new_node);
    let idx2 = store.save_snapshot(&project).unwrap();
    assert_eq!(idx2, 2);

    // Load latest: should be Version 2 with 2 nodes
    let latest = store
        .load_latest_snapshot(&ProjectId::new("proj-snaps"))
        .unwrap();
    assert_eq!(latest.title, "Version 2 - Node Added");
    assert_eq!(latest.scenes[0].nodes.len(), 2);

    // Load historical snapshot 0: should be Version 0 with 1 node
    let snap0 = store
        .load_snapshot(&ProjectId::new("proj-snaps"), 0)
        .unwrap();
    assert_eq!(snap0.title, "Version 0");
    assert_eq!(snap0.scenes[0].nodes.len(), 1);

    // Verify snapshot list
    let snaps = store.list_snapshots(&ProjectId::new("proj-snaps")).unwrap();
    assert_eq!(snaps.len(), 3);
    assert_eq!(snaps[0].snapshot_index, 0);
    assert_eq!(snaps[1].snapshot_index, 1);
    assert_eq!(snaps[2].snapshot_index, 2);
}

// --- Test 3: Reject Unsupported Schema Versions ---
#[test]
fn test_3_reject_unsupported_schema_version() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    // 1. Schema version 0 is invalid
    let mut proj_zero = create_test_project("proj-zero", "Invalid Version Zero");
    proj_zero.schema_version = 0;
    let res = store.create_project(&proj_zero);
    assert!(matches!(
        res,
        Err(StorageError::UnsupportedSchemaVersion { version: 0, .. })
    ));

    // 2. Future schema version 999 is unsupported
    let mut proj_future = create_test_project("proj-future", "Unsupported Future Version");
    proj_future.schema_version = 999;
    let res = store.create_project(&proj_future);
    assert!(matches!(
        res,
        Err(StorageError::UnsupportedSchemaVersion { version: 999, .. })
    ));

    // 3. Reject loading snapshot with unsupported version directly from DB
    let valid_proj = create_test_project("proj-valid", "Valid");
    store.create_project(&valid_proj).unwrap();

    // Tamper with schema_version in DB
    store
        .with_connection(|conn| {
            conn.execute(
                "UPDATE snapshots SET schema_version = 999 WHERE project_id = 'proj-valid'",
                [],
            )?;
            Ok(())
        })
        .unwrap();

    let load_res = store.load_latest_snapshot(&ProjectId::new("proj-valid"));
    assert!(matches!(
        load_res,
        Err(StorageError::UnsupportedSchemaVersion { version: 999, .. })
    ));
}

// --- Test 4: List Projects ---
#[test]
fn test_4_list_projects() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let mut p1 = create_test_project("p1", "Project 1");
    p1.updated_at_ms = 1_000;
    store.create_project(&p1).unwrap();

    let mut p2 = create_test_project("p2", "Project 2");
    p2.updated_at_ms = 3_000;
    store.create_project(&p2).unwrap();

    let mut p3 = create_test_project("p3", "Project 3");
    p3.updated_at_ms = 2_000;
    store.create_project(&p3).unwrap();

    let list = store.list_projects().unwrap();
    assert_eq!(list.len(), 3);

    // Sorted by updated_at_ms DESC: p2 (3000), p3 (2000), p1 (1000)
    assert_eq!(list[0].id.as_str(), "p2");
    assert_eq!(list[1].id.as_str(), "p3");
    assert_eq!(list[2].id.as_str(), "p1");
}

// --- Test 5: Delete Project ---
#[test]
fn test_5_delete_project() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let p1 = create_test_project("del-p1", "To Be Deleted");
    let p2 = create_test_project("keep-p2", "To Be Kept");

    store.create_project(&p1).unwrap();
    store.create_project(&p2).unwrap();

    // Add an op log to p1
    let op = DocumentOp::RenameScene {
        scene_id: SceneId::new("scene-1"),
        new_name: "Renamed".to_string(),
        old_name: Some("Main Page".to_string()),
    };
    store.append_op_log(&ProjectId::new("del-p1"), &op).unwrap();

    // Delete p1
    let deleted = store.delete_project(&ProjectId::new("del-p1")).unwrap();
    assert!(deleted);

    // Verify p1 is gone
    let list = store.list_projects().unwrap();
    assert_eq!(list.len(), 1);
    assert_eq!(list[0].id.as_str(), "keep-p2");

    let load_res = store.load_latest_snapshot(&ProjectId::new("del-p1"));
    assert!(matches!(load_res, Err(StorageError::ProjectNotFound(_))));

    // Verify cascading deletion of snapshots and op logs
    store
        .with_connection(|conn| {
            let snap_count: i64 = conn.query_row(
                "SELECT COUNT(*) FROM snapshots WHERE project_id = 'del-p1'",
                [],
                |r| r.get(0),
            )?;
            assert_eq!(snap_count, 0);

            let op_count: i64 = conn.query_row(
                "SELECT COUNT(*) FROM op_log WHERE project_id = 'del-p1'",
                [],
                |r| r.get(0),
            )?;
            assert_eq!(op_count, 0);
            Ok(())
        })
        .unwrap();
}

// --- Test 6: Append Op Log and Read ---
#[test]
fn test_6_append_op_log_and_read() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let pid = ProjectId::new("proj-ops");
    let project = create_test_project("proj-ops", "Op Log Test");
    store.create_project(&project).unwrap();

    let op1 = DocumentOp::RenameScene {
        scene_id: SceneId::new("scene-1"),
        new_name: "Page A".to_string(),
        old_name: Some("Main Page".to_string()),
    };
    let op2 = DocumentOp::RenameScene {
        scene_id: SceneId::new("scene-1"),
        new_name: "Page B".to_string(),
        old_name: Some("Page A".to_string()),
    };

    let seq1 = store.append_op_log(&pid, &op1).unwrap();
    let seq2 = store.append_op_log(&pid, &op2).unwrap();

    assert_eq!(seq1, 1);
    assert_eq!(seq2, 2);

    let log = store.get_op_log(&pid).unwrap();
    assert_eq!(log.len(), 2);
    assert_eq!(log[0].sequence_num, 1);
    assert_eq!(log[0].op, op1);
    assert_eq!(log[1].sequence_num, 2);
    assert_eq!(log[1].op, op2);
}

// --- Test 7: Asset Import with SHA-256 Calculation ---
#[test]
fn test_7_import_asset_sha256() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let content = b"Kadra Creative Media Asset Bytes 1234567890";
    let mut hasher = Sha256::new();
    hasher.update(content);
    let expected_hash = hex::encode(hasher.finalize());

    let imported = store
        .import_asset_bytes(
            content,
            "sample.png",
            "png",
            AssetKind::Image,
            Some(AssetMetadata {
                width: Some(1920),
                height: Some(1080),
                duration: None,
                mime_type: Some("image/png".to_string()),
            }),
        )
        .unwrap();

    assert_eq!(imported.entry.hash, expected_hash);
    assert!(!imported.is_deduplicated);
    assert_eq!(imported.entry.byte_size, content.len() as u64);

    // Verify stored location
    let sub = &expected_hash[0..2];
    assert_eq!(imported.rel_path, format!("{sub}/{expected_hash}.png"));

    let resolved_path = store
        .assets()
        .resolve_asset_path(&imported.rel_path)
        .unwrap();
    assert!(resolved_path.exists());

    // Verify metadata query
    let fetched = store.get_asset(imported.entry.id.as_str()).unwrap();
    assert_eq!(fetched.hash, expected_hash);
    assert_eq!(fetched.metadata.width, Some(1920));
    assert_eq!(fetched.metadata.height, Some(1080));
}

// --- Test 8: Asset Deduplication ---
#[test]
fn test_8_asset_deduplication() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let content = b"Identical asset content for deduplication test";

    // Import first copy
    let res1 = store
        .import_asset_bytes(content, "original.jpg", "jpg", AssetKind::Image, None)
        .unwrap();
    assert!(!res1.is_deduplicated);

    // Import second copy with different name
    let res2 = store
        .import_asset_bytes(content, "copy.jpg", "jpg", AssetKind::Image, None)
        .unwrap();
    assert!(res2.is_deduplicated);

    // Must share same hash and relative path
    assert_eq!(res1.entry.hash, res2.entry.hash);
    assert_eq!(res1.rel_path, res2.rel_path);

    // Only one file should exist in the target subfolder
    let sub_dir = store.assets().root_dir().join(&res1.entry.hash[0..2]);
    let files: Vec<_> = fs::read_dir(sub_dir).unwrap().flatten().collect();
    assert_eq!(files.len(), 1);
}

// --- Test 9: Path Traversal Attack Prevention ---
#[test]
fn test_9_path_traversal_prevention() {
    let tmp = TempDir::new().unwrap();
    let store = AssetStore::new(tmp.path().join("assets")).unwrap();

    // 1. Parent traversal attempts
    let attacks = [
        "../secret.txt",
        "../../etc/passwd",
        "a/b/../../../escaped.png",
        "assets/../../outside",
        "/etc/passwd",
        "/var/data/bad.png",
    ];

    for attack in attacks {
        let res = store.resolve_asset_path(attack);
        assert!(
            matches!(res, Err(StorageError::PathTraversal(_))),
            "Expected PathTraversal error for '{attack}', got: {res:?}"
        );
    }

    // 2. Legitimate relative path succeeds
    let valid = store.resolve_asset_path("ab/abcdef123456.png");
    assert!(valid.is_ok());
    assert!(valid.unwrap().starts_with(store.root_dir()));
}

// --- Test 10: Atomic Asset Import ---
#[test]
fn test_10_atomic_asset_import() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let data = b"Atomic test asset data";
    let imported = store
        .import_asset_bytes(data, "atomic.png", "png", AssetKind::Image, None)
        .unwrap();

    // Verify temp directory has no leftover .tmp files
    let tmp_files: Vec<_> = fs::read_dir(store.assets().tmp_dir())
        .unwrap()
        .flatten()
        .collect();
    assert_eq!(tmp_files.len(), 0);

    // Destination file exists and has correct content
    let path = store
        .assets()
        .resolve_asset_path(&imported.rel_path)
        .unwrap();
    assert!(path.exists());
    let read_back = fs::read(path).unwrap();
    assert_eq!(read_back, data);
}

// --- Test 11: Streaming Large File with Bounded RAM ---
#[test]
fn test_11_streaming_large_file() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    // Generate a 4 MB file in chunks
    let source_file_path = tmp.path().join("large_video.bin");
    let chunk = vec![0xAB; 64 * 1024]; // 64 KB pattern
    let total_chunks = 64; // 64 * 64 KB = 4 MB

    let mut hasher = Sha256::new();
    {
        let mut f = File::create(&source_file_path).unwrap();
        for _ in 0..total_chunks {
            f.write_all(&chunk).unwrap();
            hasher.update(&chunk);
        }
    }
    let expected_hash = hex::encode(hasher.finalize());

    // Import file via streaming
    let imported = store
        .import_asset_file(&source_file_path, Some("video.mp4"), AssetKind::Video, None)
        .unwrap();

    assert_eq!(imported.entry.hash, expected_hash);
    assert_eq!(imported.entry.byte_size, 4 * 1024 * 1024);

    // Verify integrity of imported file
    let integrity = store
        .verify_asset_integrity(imported.entry.id.as_str())
        .unwrap();
    assert_eq!(integrity, AssetIntegrity::Valid);
}

// --- Test 12: Corrupt Asset Detection on Disk ---
#[test]
fn test_12_corrupt_asset_detection() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let data = b"Authentic unaltered asset content";
    let imported = store
        .import_asset_bytes(data, "photo.png", "png", AssetKind::Image, None)
        .unwrap();

    // Initial check: Valid
    let check1 = store
        .verify_asset_integrity(imported.entry.id.as_str())
        .unwrap();
    assert_eq!(check1, AssetIntegrity::Valid);

    // Tamper with file on disk
    let file_path = store
        .assets()
        .resolve_asset_path(&imported.rel_path)
        .unwrap();
    let mut file = fs::OpenOptions::new().write(true).open(&file_path).unwrap();
    file.write_all(b"TAMPERED").unwrap();
    drop(file);

    // Re-check: must report Corrupted
    let check2 = store
        .verify_asset_integrity(imported.entry.id.as_str())
        .unwrap();
    if let AssetIntegrity::Corrupted {
        expected_hash,
        actual_hash,
        path,
    } = check2
    {
        assert_eq!(expected_hash, imported.entry.hash);
        assert_ne!(actual_hash, expected_hash);
        assert_eq!(path, file_path);
    } else {
        panic!("Expected AssetIntegrity::Corrupted, got: {check2:?}");
    }
}

// --- Test 13: Missing Asset Detection on Disk ---
#[test]
fn test_13_missing_asset_detection() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let data = b"Asset destined to vanish";
    let imported = store
        .import_asset_bytes(data, "vanish.png", "png", AssetKind::Image, None)
        .unwrap();

    // Delete file from disk
    let file_path = store
        .assets()
        .resolve_asset_path(&imported.rel_path)
        .unwrap();
    fs::remove_file(&file_path).unwrap();

    // Verify check detects missing file
    let check = store
        .verify_asset_integrity(imported.entry.id.as_str())
        .unwrap();
    if let AssetIntegrity::Missing { path } = check {
        assert_eq!(path, file_path);
    } else {
        panic!("Expected AssetIntegrity::Missing, got: {check:?}");
    }
}

// --- Test 14: Shared Asset Deletion Protection ---
#[test]
fn test_14_shared_asset_deletion_protection() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    // Import shared asset
    let asset = store
        .import_asset_bytes(
            b"Shared company logo",
            "logo.svg",
            "svg",
            AssetKind::Svg,
            None,
        )
        .unwrap();
    let asset_id = asset.entry.id.clone();

    // Create Project 1 referencing asset
    let mut p1 = create_test_project("proj-A", "Project A");
    p1.assets.push(asset.entry.clone());
    store.create_project(&p1).unwrap();

    // Create Project 2 referencing same asset
    let mut p2 = create_test_project("proj-B", "Project B");
    p2.assets.push(asset.entry.clone());
    store.create_project(&p2).unwrap();

    // 1. Attempt to delete asset directly while referenced -> Must Fail
    let del_err = store.delete_asset(asset_id.as_str());
    assert!(
        matches!(del_err, Err(StorageError::AssetInUse { .. })),
        "Expected AssetInUse error, got: {del_err:?}"
    );

    // 2. Delete Project A -> Asset must still be protected by Project B
    store.delete_project(&ProjectId::new("proj-A")).unwrap();
    let del_err_2 = store.delete_asset(asset_id.as_str());
    assert!(matches!(del_err_2, Err(StorageError::AssetInUse { .. })));

    // 3. Delete Project B -> Now asset has 0 references, deletion succeeds
    store.delete_project(&ProjectId::new("proj-B")).unwrap();
    let del_ok = store.delete_asset(asset_id.as_str());
    assert!(del_ok.is_ok());

    // Verify file is removed from disk
    let disk_path = store.assets().resolve_asset_path(&asset.rel_path).unwrap();
    assert!(!disk_path.exists());
}

// --- Test 15: Orphaned Temp File Cleanup ---
#[test]
fn test_15_clean_orphaned_temp_files() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let tmp_dir = store.assets().tmp_dir();

    // Simulate 3 leftover .tmp files from crashed processes
    fs::write(tmp_dir.join("crashed_import_1.tmp"), b"partial 1").unwrap();
    fs::write(tmp_dir.join("crashed_import_2.tmp"), b"partial 2").unwrap();
    fs::write(tmp_dir.join("crashed_import_3.tmp"), b"partial 3").unwrap();
    // Non-tmp file should not be touched
    fs::write(tmp_dir.join("keep_me.txt"), b"important").unwrap();

    let cleaned = store.clean_orphaned_temp_files().unwrap();
    assert_eq!(cleaned, 3);

    // Verify .tmp files are gone, but non-tmp file remains
    assert!(!tmp_dir.join("crashed_import_1.tmp").exists());
    assert!(!tmp_dir.join("crashed_import_2.tmp").exists());
    assert!(!tmp_dir.join("crashed_import_3.tmp").exists());
    assert!(tmp_dir.join("keep_me.txt").exists());
}

// --- Test 16: Crash Recovery & Transaction Rollback ---
#[test]
fn test_16_crash_recovery_transaction_rollback() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    let initial = create_test_project("proj-rollback", "Initial State");
    store.create_project(&initial).unwrap();

    // Verify initial state
    let loaded = store
        .load_latest_snapshot(&ProjectId::new("proj-rollback"))
        .unwrap();
    assert_eq!(loaded.title, "Initial State");

    // Simulate an interrupted/failed transaction:
    // Open transaction, make partial changes, then abort (drop tx without commit)
    store
        .with_connection(|conn| {
            let tx = conn.transaction()?;

            // Attempt update
            tx.execute(
                "UPDATE project_meta SET title = 'Corrupted Mid-Flight' WHERE id = 'proj-rollback'",
                [],
            )?;
            tx.execute(
                r#"
                INSERT INTO snapshots (project_id, snapshot_index, created_at_ms, data_json, schema_version)
                VALUES ('proj-rollback', 99, 12345, '{"corrupted": true}', 1)
                "#,
                [],
            )?;

            // Simulating power failure / crash: do NOT commit, transaction rolls back on drop!
            drop(tx);
            Ok(())
        })
        .unwrap();

    // Verify database rolled back cleanly:
    // Title is still "Initial State", no snapshot 99 exists!
    let check_proj = store
        .load_latest_snapshot(&ProjectId::new("proj-rollback"))
        .unwrap();
    assert_eq!(check_proj.title, "Initial State");

    let snaps = store
        .list_snapshots(&ProjectId::new("proj-rollback"))
        .unwrap();
    assert_eq!(snaps.len(), 1);
    assert_eq!(snaps[0].snapshot_index, 0);

    // Verify subsequent normal transactions continue to succeed flawlessly
    let mut next = initial.clone();
    next.title = "Committed Recovery".to_string();
    next.updated_at_ms += 5000;
    let next_idx = store.save_snapshot(&next).unwrap();
    assert_eq!(next_idx, 1);

    let final_check = store
        .load_latest_snapshot(&ProjectId::new("proj-rollback"))
        .unwrap();
    assert_eq!(final_check.title, "Committed Recovery");
}

#[test]
fn test_17_import_media_file_and_list_assets() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    // 1. Create a valid PNG image
    let img_path = tmp.path().join("photo.png");
    let mut png_bytes = vec![0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    png_bytes.extend(vec![0; 100]);
    fs::write(&img_path, &png_bytes).unwrap();

    // 2. Create a valid MP4 video
    let video_path = tmp.path().join("clip.mp4");
    let mut mp4_bytes = vec![
        0x00, 0x00, 0x00, 0x18, b'f', b't', b'y', b'p', b'i', b's', b'o', b'm',
    ];
    mp4_bytes.extend(vec![0; 200]);
    fs::write(&video_path, &mp4_bytes).unwrap();

    // 3. Create a valid MP3 audio
    let audio_path = tmp.path().join("track.mp3");
    let mut mp3_bytes = vec![b'I', b'D', b'3', 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00];
    mp3_bytes.extend(vec![0; 150]);
    fs::write(&audio_path, &mp3_bytes).unwrap();

    // Import all 3
    let res_img = store
        .import_media_file(&img_path, Some("Custom Photo.png"), None)
        .unwrap();
    assert_eq!(res_img.entry.kind, AssetKind::Image);
    assert_eq!(res_img.entry.name, "Custom Photo.png");
    assert!(!res_img.is_deduplicated);

    let res_video = store.import_media_file(&video_path, None, None).unwrap();
    assert_eq!(res_video.entry.kind, AssetKind::Video);
    assert_eq!(res_video.entry.name, "clip.mp4");

    let res_audio = store.import_media_file(&audio_path, None, None).unwrap();
    assert_eq!(res_audio.entry.kind, AssetKind::Audio);

    // List assets
    let list = store.list_assets().unwrap();
    assert_eq!(list.len(), 3);

    // Get stored asset by ID
    let stored = store.get_stored_asset(res_img.entry.id.as_str()).unwrap();
    assert_eq!(stored.entry.id, res_img.entry.id);
    assert_eq!(stored.entry.hash, res_img.entry.hash);
    assert_eq!(stored.rel_path, res_img.rel_path);

    // Verify integrity of imported asset
    let integrity = store
        .verify_asset_integrity(res_img.entry.id.as_str())
        .unwrap();
    assert_eq!(integrity, AssetIntegrity::Valid);
}

#[test]
fn test_18_reject_unsupported_and_invalid_media_files() {
    let tmp = TempDir::new().unwrap();
    let store = ProjectStore::open(tmp.path()).unwrap();

    // 1. Unsupported extension (.txt)
    let txt_path = tmp.path().join("notes.txt");
    fs::write(&txt_path, b"Hello Kadra!").unwrap();
    let err_txt = store.import_media_file(&txt_path, None, None);
    assert!(matches!(err_txt, Err(StorageError::InvalidAssetData(_))));

    // 2. Mismatched content (PNG extension but plain text content)
    let fake_png = tmp.path().join("fake.png");
    fs::write(&fake_png, b"This is not a png file!").unwrap();
    let err_fake = store.import_media_file(&fake_png, None, None);
    assert!(matches!(err_fake, Err(StorageError::InvalidAssetData(_))));

    // 3. Empty file (0 bytes)
    let empty_mp4 = tmp.path().join("empty.mp4");
    File::create(&empty_mp4).unwrap();
    let err_empty = store.import_media_file(&empty_mp4, None, None);
    assert!(matches!(err_empty, Err(StorageError::InvalidAssetData(_))));

    // 4. Missing file
    let missing_path = tmp.path().join("ghost.png");
    let err_missing = store.import_media_file(&missing_path, None, None);
    assert!(matches!(err_missing, Err(StorageError::Io(_))));
}
