//! Comprehensive integration tests for DocumentOp and CommandProcessor.

use kadra_doc::*;

fn sample_project() -> Project {
    Project::create_sample_design("proj-test", "Test Project")
}

#[test]
fn test_op_1_add_node_undo_redo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");

    let new_node = SceneNode::new_shape(
        "node-extra-rect",
        "Extra Rectangle",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size(Point2D::new(100.0, 100.0), Size2D::new(50.0, 50.0)),
        ShapeNode::default(),
    );

    // Apply AddNode
    let op = DocumentOp::AddNode {
        scene_id: scene_id.clone(),
        node: new_node.clone(),
        index: None,
    };
    assert!(processor.apply(op).is_ok());
    assert!(processor.can_undo());
    assert!(!processor.can_redo());
    assert!(processor
        .project()
        .find_node(&NodeId::new("node-extra-rect"))
        .is_some());

    // Undo
    assert!(processor.undo().is_ok());
    assert!(!processor.can_undo());
    assert!(processor.can_redo());
    assert!(processor
        .project()
        .find_node(&NodeId::new("node-extra-rect"))
        .is_none());

    // Redo
    assert!(processor.redo().is_ok());
    assert!(processor.can_undo());
    assert!(!processor.can_redo());
    assert!(processor
        .project()
        .find_node(&NodeId::new("node-extra-rect"))
        .is_some());
}

#[test]
fn test_op_2_delete_node_undo() {
    let project = sample_project();
    let initial_count = project.scenes[0].nodes.len();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let target_node_id = NodeId::new("node-accent-badge");

    // Delete node
    let op = DocumentOp::RemoveNode {
        scene_id: scene_id.clone(),
        node_id: target_node_id.clone(),
        index: None,
        removed_node: None,
    };
    assert!(processor.apply(op).is_ok());
    assert_eq!(processor.project().scenes[0].nodes.len(), initial_count - 1);
    assert!(processor.project().find_node(&target_node_id).is_none());

    // Undo: node must be restored at exact original position
    assert!(processor.undo().is_ok());
    assert_eq!(processor.project().scenes[0].nodes.len(), initial_count);
    let found = processor.project().find_node(&target_node_id);
    assert!(found.is_some());
    let (_, node) = found.unwrap();
    assert_eq!(node.name, "Accent Badge");
}

#[test]
fn test_op_3_update_transform_undo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    let old_pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(old_pos.x, 540.0);

    let new_transform =
        Transform2D::from_pos_size(Point2D::new(700.0, 300.0), Size2D::new(400.0, 50.0));
    let op = DocumentOp::UpdateTransform {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        new_transform: new_transform.clone(),
        old_transform: None,
    };
    assert!(processor.apply(op).is_ok());
    let current_pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(current_pos.x, 700.0);

    // Undo
    assert!(processor.undo().is_ok());
    let restored_pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(restored_pos.x, 540.0);

    // Redo
    assert!(processor.redo().is_ok());
    let redone_pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(redone_pos.x, 700.0);
}

#[test]
fn test_op_4_update_text_undo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    let op = DocumentOp::UpdateText {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        new_text: "Brand New Heading".to_string(),
        old_text: None,
    };
    assert!(processor.apply(op).is_ok());

    let (_, node) = processor.project().find_node(&node_id).unwrap();
    if let NodeKind::Text(t) = &node.kind {
        assert_eq!(t.text, "Brand New Heading");
    } else {
        panic!("Expected Text node");
    }

    // Undo
    assert!(processor.undo().is_ok());
    let (_, node_restored) = processor.project().find_node(&node_id).unwrap();
    if let NodeKind::Text(t) = &node_restored.kind {
        assert_eq!(t.text, "Design with Kadra");
    } else {
        panic!("Expected Text node");
    }
}

#[test]
fn test_op_5_reorder_layers_undo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");

    // Initial order of IDs in scene 0
    let initial_ids: Vec<String> = processor.project().scenes[0]
        .nodes
        .iter()
        .map(|n| n.id.0.clone())
        .collect();
    let node_to_move = NodeId::new(&initial_ids[0]);

    // Move first node (index 0) to end (index 3)
    let op = DocumentOp::ReorderNode {
        scene_id: scene_id.clone(),
        node_id: node_to_move.clone(),
        from_index: 0,
        to_index: 3,
    };
    assert!(processor.apply(op).is_ok());
    assert_eq!(processor.project().scenes[0].nodes[3].id, node_to_move);

    // Undo
    assert!(processor.undo().is_ok());
    let restored_ids: Vec<String> = processor.project().scenes[0]
        .nodes
        .iter()
        .map(|n| n.id.0.clone())
        .collect();
    assert_eq!(initial_ids, restored_ids);
}

#[test]
fn test_op_6_add_delete_track_undo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");

    assert_eq!(processor.project().scenes[0].tracks.len(), 0);

    // Add track
    let track = Track::new("track-audio", "Background Music", TrackKind::Audio, 0);
    let add_op = DocumentOp::AddTrack {
        scene_id: scene_id.clone(),
        track: track.clone(),
        index: None,
    };
    assert!(processor.apply(add_op).is_ok());
    assert_eq!(processor.project().scenes[0].tracks.len(), 1);

    // Undo AddTrack
    assert!(processor.undo().is_ok());
    assert_eq!(processor.project().scenes[0].tracks.len(), 0);

    // Redo AddTrack
    assert!(processor.redo().is_ok());
    assert_eq!(processor.project().scenes[0].tracks.len(), 1);

    // Delete track
    let del_op = DocumentOp::RemoveTrack {
        scene_id: scene_id.clone(),
        track_id: TrackId::new("track-audio"),
        index: None,
        removed_track: None,
    };
    assert!(processor.apply(del_op).is_ok());
    assert_eq!(processor.project().scenes[0].tracks.len(), 0);

    // Undo DeleteTrack
    assert!(processor.undo().is_ok());
    assert_eq!(processor.project().scenes[0].tracks.len(), 1);
    assert_eq!(
        processor.project().scenes[0].tracks[0].name,
        "Background Music"
    );
}

#[test]
fn test_op_7_rename_scene_undo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");

    let op = DocumentOp::RenameScene {
        scene_id: scene_id.clone(),
        new_name: "Instagram Post 1080x1080".to_string(),
        old_name: None,
    };
    assert!(processor.apply(op).is_ok());
    assert_eq!(
        processor.project().scenes[0].name,
        "Instagram Post 1080x1080"
    );

    // Undo
    assert!(processor.undo().is_ok());
    assert_eq!(processor.project().scenes[0].name, "Page 1");

    // Redo
    assert!(processor.redo().is_ok());
    assert_eq!(
        processor.project().scenes[0].name,
        "Instagram Post 1080x1080"
    );
}

#[test]
fn test_op_8_new_op_clears_redo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");

    // Perform op 1
    processor
        .apply(DocumentOp::RenameScene {
            scene_id: scene_id.clone(),
            new_name: "Step 1".to_string(),
            old_name: None,
        })
        .unwrap();

    // Perform op 2
    processor
        .apply(DocumentOp::RenameScene {
            scene_id: scene_id.clone(),
            new_name: "Step 2".to_string(),
            old_name: None,
        })
        .unwrap();

    // Undo op 2 -> redo becomes available
    processor.undo().unwrap();
    assert!(processor.can_redo());
    assert_eq!(processor.redo_count(), 1);

    // Perform new op 3 -> redo MUST be cleared
    processor
        .apply(DocumentOp::RenameScene {
            scene_id: scene_id.clone(),
            new_name: "Step 3 (Branch)".to_string(),
            old_name: None,
        })
        .unwrap();

    assert!(!processor.can_redo());
    assert_eq!(processor.redo_count(), 0);
}

#[test]
fn test_op_9_failed_op_leaves_document_unmodified() {
    let project = sample_project();
    let original_json = project.to_json().unwrap();
    let mut processor = CommandProcessor::new(project);

    // Apply op on non-existent scene
    let bad_op = DocumentOp::RenameScene {
        scene_id: SceneId::new("non-existent-scene"),
        new_name: "Fail".to_string(),
        old_name: None,
    };
    let res = processor.apply(bad_op);
    assert!(matches!(res, Err(OpError::SceneNotFound(_))));

    // Verify document was untouched
    assert_eq!(processor.project().to_json().unwrap(), original_json);
    assert_eq!(processor.undo_count(), 0);
    assert!(!processor.can_undo());

    // Apply invalid text update on a shape node
    let bad_type_op = DocumentOp::UpdateText {
        scene_id: SceneId::new("scene-page-1"),
        node_id: NodeId::new("node-card-bg"), // ShapeNode, not TextNode
        new_text: "Should Fail".to_string(),
        old_text: None,
    };
    let res2 = processor.apply(bad_type_op);
    assert!(matches!(res2, Err(OpError::InvalidNodeType { .. })));
    assert_eq!(processor.project().to_json().unwrap(), original_json);
    assert_eq!(processor.undo_count(), 0);
}

#[test]
fn test_op_10_transaction_rollback_on_failure() {
    let project = sample_project();
    let original_json = project.to_json().unwrap();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");

    // Create a batch with 2 valid ops and 1 failing op
    let valid_op_1 = DocumentOp::RenameScene {
        scene_id: scene_id.clone(),
        new_name: "Renamed in batch".to_string(),
        old_name: None,
    };
    let valid_op_2 = DocumentOp::UpdateText {
        scene_id: scene_id.clone(),
        node_id: NodeId::new("node-title"),
        new_text: "Modified in batch".to_string(),
        old_text: None,
    };
    let invalid_op_3 = DocumentOp::UpdateText {
        scene_id: scene_id.clone(),
        node_id: NodeId::new("node-card-bg"), // Fails: ShapeNode
        new_text: "Impossible".to_string(),
        old_text: None,
    };

    let batch = DocumentOp::Batch {
        operations: vec![valid_op_1, valid_op_2, invalid_op_3],
    };

    let res = processor.apply(batch);
    assert!(matches!(
        res,
        Err(OpError::TransactionFailed {
            failed_index: 2,
            ..
        })
    ));

    // Verify that atomic rollback restored exact pre-transaction state
    assert_eq!(processor.project().to_json().unwrap(), original_json);
    assert_eq!(processor.project().scenes[0].name, "Page 1");
    assert_eq!(processor.undo_count(), 0);
}

#[test]
fn test_op_11_history_size_limit() {
    let project = sample_project();
    let max_history = 5;
    let mut processor = CommandProcessor::with_max_history(project, max_history);
    let scene_id = SceneId::new("scene-page-1");

    // Perform 12 sequential renames
    for i in 1..=12 {
        processor
            .apply(DocumentOp::RenameScene {
                scene_id: scene_id.clone(),
                new_name: format!("Version {}", i),
                old_name: None,
            })
            .unwrap();
    }

    assert_eq!(processor.undo_count(), max_history);

    // Can undo exactly 5 times
    for _ in 0..max_history {
        assert!(processor.can_undo());
        processor.undo().unwrap();
    }

    // Now undo stack must be empty
    assert!(!processor.can_undo());
    assert_eq!(processor.undo_count(), 0);
    assert!(matches!(processor.undo(), Err(OpError::NothingToUndo)));

    // And redo can redo all 5
    assert_eq!(processor.redo_count(), max_history);
    for _ in 0..max_history {
        assert!(processor.can_redo());
        processor.redo().unwrap();
    }
    assert_eq!(processor.project().scenes[0].name, "Version 12");
}

#[test]
fn test_op_12_sequence_of_100_plus_ops_preserves_integrity() {
    let project = sample_project();
    let mut processor = CommandProcessor::with_max_history(project, 200);
    let scene_id = SceneId::new("scene-page-1");

    for i in 0..120 {
        let op = if i % 2 == 0 {
            DocumentOp::UpdateTransform {
                scene_id: scene_id.clone(),
                node_id: NodeId::new("node-title"),
                new_transform: Transform2D::from_pos_size(
                    Point2D::new(540.0 + (i as f64), 520.0),
                    Size2D::new(760.0, 80.0),
                ),
                old_transform: None,
            }
        } else {
            DocumentOp::UpdateText {
                scene_id: scene_id.clone(),
                node_id: NodeId::new("node-subtitle"),
                new_text: format!("Sequential mutation #{}", i),
                old_text: None,
            }
        };
        processor.apply(op).unwrap();
    }

    assert_eq!(processor.undo_count(), 120);
    assert!(processor.project().validate().is_ok());

    // Undo 50 operations
    for _ in 0..50 {
        processor.undo().unwrap();
    }
    assert_eq!(processor.undo_count(), 70);
    assert_eq!(processor.redo_count(), 50);
    assert!(processor.project().validate().is_ok());

    // Redo 30 operations
    for _ in 0..30 {
        processor.redo().unwrap();
    }
    assert_eq!(processor.undo_count(), 100);
    assert_eq!(processor.redo_count(), 20);
    assert!(processor.project().validate().is_ok());
}

#[test]
fn test_op_13_serialization_after_undo_restores_identical_state() {
    let project = sample_project();
    let initial_json = project.to_json_pretty().unwrap();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");

    // Perform multiple heterogeneous operations
    processor
        .apply(DocumentOp::RenameScene {
            scene_id: scene_id.clone(),
            new_name: "Temporarily Renamed".to_string(),
            old_name: None,
        })
        .unwrap();

    let new_node = SceneNode::new_shape(
        "temp-node",
        "Temp Node",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::default(),
        ShapeNode::default(),
    );
    processor
        .apply(DocumentOp::AddNode {
            scene_id: scene_id.clone(),
            node: new_node,
            index: Some(1),
        })
        .unwrap();

    processor
        .apply(DocumentOp::UpdateText {
            scene_id: scene_id.clone(),
            node_id: NodeId::new("node-title"),
            new_text: "Temporary Title".to_string(),
            old_text: None,
        })
        .unwrap();

    // Verify document changed
    assert_ne!(processor.project().to_json_pretty().unwrap(), initial_json);

    // Undo all 3 operations
    processor.undo().unwrap();
    processor.undo().unwrap();
    processor.undo().unwrap();

    // Restored state must be 100% byte-for-byte identical to initial JSON
    let restored_json = processor.project().to_json_pretty().unwrap();
    assert_eq!(initial_json, restored_json);
}

#[test]
fn test_op_14_parent_child_and_group_constraints() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");

    // Set parent of subtitle to title
    let parent_op = DocumentOp::SetParentNode {
        scene_id: scene_id.clone(),
        node_id: NodeId::new("node-subtitle"),
        new_parent_id: Some(NodeId::new("node-title")),
        old_parent_id: None,
    };
    assert!(processor.apply(parent_op).is_ok());

    // Attempting to delete the parent node while a child references it MUST fail with ConstraintViolation
    let del_parent_op = DocumentOp::RemoveNode {
        scene_id: scene_id.clone(),
        node_id: NodeId::new("node-title"),
        index: None,
        removed_node: None,
    };
    let err = processor.apply(del_parent_op);
    assert!(matches!(err, Err(OpError::ConstraintViolation(_))));

    // In an atomic transaction, unparent the child and delete the parent:
    let transaction = DocumentOp::Batch {
        operations: vec![
            DocumentOp::SetParentNode {
                scene_id: scene_id.clone(),
                node_id: NodeId::new("node-subtitle"),
                new_parent_id: None,
                old_parent_id: None,
            },
            DocumentOp::RemoveNode {
                scene_id: scene_id.clone(),
                node_id: NodeId::new("node-title"),
                index: None,
                removed_node: None,
            },
        ],
    };
    assert!(processor.apply(transaction).is_ok());
    assert!(processor
        .project()
        .find_node(&NodeId::new("node-title"))
        .is_none());

    // Undo the transaction: both the parent node and the child relationship are restored!
    assert!(processor.undo().is_ok());
    let title_restored = processor.project().find_node(&NodeId::new("node-title"));
    assert!(title_restored.is_some());
    let subtitle_restored = processor.project().find_node(&NodeId::new("node-subtitle"));
    assert_eq!(
        subtitle_restored.unwrap().1.parent_id,
        Some(NodeId::new("node-title"))
    );
}

// ============================================================================
// Continuous Gesture Coalescing Tests (P2-03)
// ============================================================================

#[test]
fn test_gesture_1_100_transform_updates_single_undo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    let initial_pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(initial_pos.x, 540.0);
    assert_eq!(initial_pos.y, 520.0);

    // Begin interactive drag gesture
    assert!(processor.begin_gesture("Drag Title Node").is_ok());
    assert!(processor.is_gesture_active());
    assert_eq!(processor.active_gesture().unwrap().label, "Drag Title Node");

    // Simulate 100 high-frequency pointer moves
    for i in 1..=100 {
        let new_pos = Point2D::new(540.0 + (i as f64) * 2.0, 520.0 + (i as f64));
        let new_transform = Transform2D::from_pos_size(new_pos, Size2D::new(760.0, 80.0));
        assert!(processor
            .update_gesture_transform(scene_id.clone(), node_id.clone(), new_transform)
            .is_ok());
    }

    assert_eq!(processor.active_gesture().unwrap().update_count, 100);
    // Crucial: intermediate updates MUST NOT pollute the undo stack
    assert_eq!(processor.undo_count(), 0);
    assert!(!processor.can_undo());

    // Commit the gesture (mouse/touch release)
    let committed = processor.commit_gesture().unwrap();
    assert!(committed);
    assert!(!processor.is_gesture_active());

    // Exactly ONE undo record created for all 100 updates
    assert_eq!(processor.undo_count(), 1);
    assert!(processor.can_undo());

    // Final position is verified
    let current_pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(current_pos.x, 740.0);
    assert_eq!(current_pos.y, 620.0);
}

#[test]
fn test_gesture_2_undo_restores_initial_position() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    processor.begin_gesture("Move Title").unwrap();
    for i in 1..=50 {
        let t = Transform2D::from_pos_size(
            Point2D::new(540.0 + (i as f64), 520.0),
            Size2D::new(760.0, 80.0),
        );
        processor
            .update_gesture_transform(scene_id.clone(), node_id.clone(), t)
            .unwrap();
    }
    processor.commit_gesture().unwrap();

    // Call undo: MUST restore position to (540, 520)
    assert!(processor.undo().is_ok());
    let pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(pos.x, 540.0);
    assert_eq!(pos.y, 520.0);
    assert_eq!(processor.undo_count(), 0);
    assert_eq!(processor.redo_count(), 1);
}

#[test]
fn test_gesture_3_redo_restores_final_position() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    processor.begin_gesture("Move Title").unwrap();
    for i in 1..=60 {
        let t = Transform2D::from_pos_size(
            Point2D::new(540.0 + (i as f64), 520.0),
            Size2D::new(760.0, 80.0),
        );
        processor
            .update_gesture_transform(scene_id.clone(), node_id.clone(), t)
            .unwrap();
    }
    processor.commit_gesture().unwrap();

    // Undo -> Redo
    processor.undo().unwrap();
    processor.redo().unwrap();

    let pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(pos.x, 600.0);
    assert_eq!(pos.y, 520.0);
    assert_eq!(processor.undo_count(), 1);
    assert_eq!(processor.redo_count(), 0);
}

#[test]
fn test_gesture_4_cancel_restores_initial_state() {
    let project = sample_project();
    let initial_json = project.to_json_pretty().unwrap();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    processor.begin_gesture("Move Title and Cancel").unwrap();
    for i in 1..=50 {
        let t = Transform2D::from_pos_size(
            Point2D::new(100.0 + (i as f64), 200.0),
            Size2D::new(760.0, 80.0),
        );
        processor
            .update_gesture_transform(scene_id.clone(), node_id.clone(), t)
            .unwrap();
    }

    // Cancel gesture (e.g. Esc pressed or pointer dragged off-screen)
    assert!(processor.cancel_gesture().is_ok());
    assert!(!processor.is_gesture_active());

    // Document must be exactly identical to pre-gesture state
    let pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(pos.x, 540.0);
    assert_eq!(pos.y, 520.0);
    assert_eq!(processor.project().to_json_pretty().unwrap(), initial_json);
}

#[test]
fn test_gesture_5_cancel_preserves_undo_redo_history() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");

    // Establish existing history
    processor
        .apply(DocumentOp::RenameScene {
            scene_id: scene_id.clone(),
            new_name: "Prior Action".to_string(),
            old_name: None,
        })
        .unwrap();
    assert_eq!(processor.undo_count(), 1);

    // Start a gesture and then cancel it
    processor.begin_gesture("Cancelled Drag").unwrap();
    processor
        .update_gesture_transform(
            scene_id.clone(),
            NodeId::new("node-title"),
            Transform2D::from_pos_size(Point2D::new(999.0, 999.0), Size2D::new(100.0, 100.0)),
        )
        .unwrap();
    processor.cancel_gesture().unwrap();

    // Existing undo stack must be unchanged (still 1 entry, unaffected)
    assert_eq!(processor.undo_count(), 1);
    assert_eq!(processor.redo_count(), 0);

    // Can still undo the prior action
    processor.undo().unwrap();
    assert_eq!(processor.project().scenes[0].name, "Page 1");
}

#[test]
fn test_gesture_6_zero_delta_gesture_adds_no_history() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    let original_transform = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .clone();

    // Case A: Gesture with zero updates
    processor.begin_gesture("No-op Gesture").unwrap();
    let committed_a = processor.commit_gesture().unwrap();
    assert!(!committed_a);
    assert_eq!(processor.undo_count(), 0);

    // Case B: Dragged and returned to exact original position
    processor.begin_gesture("Returned Drag").unwrap();
    let moved_transform =
        Transform2D::from_pos_size(Point2D::new(999.0, 999.0), Size2D::new(100.0, 100.0));
    processor
        .update_gesture_transform(scene_id.clone(), node_id.clone(), moved_transform)
        .unwrap();

    // Return back to starting transform
    processor
        .update_gesture_transform(scene_id, node_id, original_transform)
        .unwrap();

    let committed_b = processor.commit_gesture().unwrap();
    assert!(!committed_b);
    assert_eq!(processor.undo_count(), 0);
}

#[test]
fn test_gesture_7_multi_object_gesture_single_undo_batch() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node1_id = NodeId::new("node-title");
    let node2_id = NodeId::new("node-subtitle");

    // Begin multi-selection drag
    processor.begin_gesture("Drag 2 Selected Objects").unwrap();

    for i in 1..=50 {
        let t1 = Transform2D::from_pos_size(
            Point2D::new(540.0 + (i as f64), 520.0),
            Size2D::new(760.0, 80.0),
        );
        let t2 = Transform2D::from_pos_size(
            Point2D::new(540.0 + (i as f64), 620.0),
            Size2D::new(720.0, 60.0),
        );

        processor
            .update_gesture_transform(scene_id.clone(), node1_id.clone(), t1)
            .unwrap();
        processor
            .update_gesture_transform(scene_id.clone(), node2_id.clone(), t2)
            .unwrap();
    }

    processor.commit_gesture().unwrap();

    // Exactly 1 undo record on the stack (a Batch of 2 operations)
    assert_eq!(processor.undo_count(), 1);

    // Undo: both objects revert simultaneously
    assert!(processor.undo().is_ok());
    let p1 = processor
        .project()
        .find_node(&node1_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    let p2 = processor
        .project()
        .find_node(&node2_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(p1.x, 540.0);
    assert_eq!(p2.x, 540.0);

    // Redo: both objects advance simultaneously
    assert!(processor.redo().is_ok());
    let r1 = processor
        .project()
        .find_node(&node1_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    let r2 = processor
        .project()
        .find_node(&node2_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(r1.x, 590.0);
    assert_eq!(r2.x, 590.0);
}

#[test]
fn test_gesture_8_concurrent_gesture_returns_error() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);

    processor.begin_gesture("First Gesture").unwrap();
    let err = processor.begin_gesture("Second Conflicting Gesture");
    assert!(matches!(err, Err(OpError::GestureInProgress)));
}

#[test]
fn test_gesture_9_undo_during_gesture_returns_error() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");

    processor
        .apply(DocumentOp::RenameScene {
            scene_id: scene_id.clone(),
            new_name: "Setup".to_string(),
            old_name: None,
        })
        .unwrap();

    processor.begin_gesture("Active Gesture").unwrap();

    // Calling undo while a gesture is active is strictly rejected
    let err_undo = processor.undo();
    assert!(matches!(err_undo, Err(OpError::GestureInProgress)));

    // Same for redo, apply, and clear_history
    let err_redo = processor.redo();
    assert!(matches!(err_redo, Err(OpError::GestureInProgress)));

    let err_apply = processor.apply(DocumentOp::RenameScene {
        scene_id,
        new_name: "Illegal".to_string(),
        old_name: None,
    });
    assert!(matches!(err_apply, Err(OpError::GestureInProgress)));

    let err_clear = processor.clear_history();
    assert!(matches!(err_clear, Err(OpError::GestureInProgress)));
}

#[test]
fn test_gesture_10_update_error_preserves_document() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    processor.begin_gesture("Gesture With Error").unwrap();

    // 1st update: valid
    let valid_t = Transform2D::from_pos_size(Point2D::new(560.0, 520.0), Size2D::new(760.0, 80.0));
    processor
        .update_gesture_transform(scene_id.clone(), node_id.clone(), valid_t)
        .unwrap();

    // 2nd update: invalid (NaN in position)
    let bad_t = Transform2D::from_pos_size(Point2D::new(f64::NAN, 520.0), Size2D::new(760.0, 80.0));
    let err = processor.update_gesture_transform(scene_id.clone(), node_id.clone(), bad_t);
    assert!(matches!(err, Err(OpError::ValidationFailed(_))));

    // Document position remained at 560.0 (not corrupted by NaN)
    let current_pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(current_pos.x, 560.0);

    // Can still cancel or commit smoothly
    processor.cancel_gesture().unwrap();
    let restored_pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(restored_pos.x, 540.0);
}

#[test]
fn test_gesture_11_commit_after_cancel_returns_error() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);

    processor.begin_gesture("Transient Gesture").unwrap();
    processor.cancel_gesture().unwrap();

    // Calling commit when no gesture is active must return NoActiveGesture
    let err = processor.commit_gesture();
    assert!(matches!(err, Err(OpError::NoActiveGesture)));

    // Calling cancel again also returns NoActiveGesture
    let err_cancel = processor.cancel_gesture();
    assert!(matches!(err_cancel, Err(OpError::NoActiveGesture)));
}

#[test]
fn test_gesture_12_op_after_gesture_undo_clears_redo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    processor.begin_gesture("Drag Node").unwrap();
    processor
        .update_gesture_transform(
            scene_id.clone(),
            node_id.clone(),
            Transform2D::from_pos_size(Point2D::new(700.0, 520.0), Size2D::new(760.0, 80.0)),
        )
        .unwrap();
    processor.commit_gesture().unwrap();

    processor.undo().unwrap();
    assert!(processor.can_redo());
    assert_eq!(processor.redo_count(), 1);

    // Apply a regular non-gesture op -> redo must be cleared
    processor
        .apply(DocumentOp::RenameScene {
            scene_id,
            new_name: "Branching Scene".to_string(),
            old_name: None,
        })
        .unwrap();

    assert!(!processor.can_redo());
    assert_eq!(processor.redo_count(), 0);
}

#[test]
fn test_gesture_13_1000_updates_coalesce_to_single_entry() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    processor.begin_gesture("1000 FPS stress drag").unwrap();
    for i in 1..=1000 {
        let t = Transform2D::from_pos_size(
            Point2D::new(540.0 + (i as f64) * 0.1, 520.0),
            Size2D::new(760.0, 80.0),
        );
        processor
            .update_gesture_transform(scene_id.clone(), node_id.clone(), t)
            .unwrap();
    }
    processor.commit_gesture().unwrap();

    // 1000 high-frequency frames resulted in exactly 1 undo record
    assert_eq!(processor.undo_count(), 1);
    let pos = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(pos.x, 640.0);

    processor.undo().unwrap();
    let pos_undone = processor
        .project()
        .find_node(&node_id)
        .unwrap()
        .1
        .transform
        .position
        .static_value()
        .cloned()
        .unwrap();
    assert_eq!(pos_undone.x, 540.0);
}

#[test]
fn test_gesture_14_document_validation_after_commit_and_undo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    processor.begin_gesture("Rotate and Move").unwrap();
    let mut t = Transform2D::from_pos_size(Point2D::new(600.0, 500.0), Size2D::new(760.0, 80.0));
    t.rotation_deg = Animatable::from_static(45.0);
    processor
        .update_gesture_transform(scene_id.clone(), node_id, t)
        .unwrap();
    processor.commit_gesture().unwrap();

    // Validate project after commit
    assert!(processor.project().validate().is_ok());

    // Validate project after undo
    processor.undo().unwrap();
    assert!(processor.project().validate().is_ok());

    // Validate project after redo
    processor.redo().unwrap();
    assert!(processor.project().validate().is_ok());
}

#[test]
fn test_gesture_15_opacity_slider_gesture() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    assert_eq!(
        processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .opacity
            .static_value()
            .copied(),
        Some(1.0)
    );

    processor.begin_gesture("Opacity Slider Scrub").unwrap();
    for i in (0..=80).rev() {
        let opac = (i as f64) / 100.0;
        processor
            .update_gesture_opacity(
                scene_id.clone(),
                node_id.clone(),
                Animatable::from_static(opac),
            )
            .unwrap();
    }
    processor.commit_gesture().unwrap();

    assert_eq!(processor.undo_count(), 1);
    assert_eq!(
        processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .opacity
            .static_value()
            .copied(),
        Some(0.0)
    );

    // Undo restores 100% opacity
    processor.undo().unwrap();
    assert_eq!(
        processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .opacity
            .static_value()
            .copied(),
        Some(1.0)
    );

    // Redo restores 0% opacity
    processor.redo().unwrap();
    assert_eq!(
        processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .opacity
            .static_value()
            .copied(),
        Some(0.0)
    );
}

#[test]
fn test_gesture_16_general_op_dispatch() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    processor.begin_gesture("General Op Dispatch").unwrap();

    // Update via DocumentOp::UpdateTransform
    let op_transform = DocumentOp::UpdateTransform {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        new_transform: Transform2D::from_pos_size(
            Point2D::new(650.0, 520.0),
            Size2D::new(760.0, 80.0),
        ),
        old_transform: None,
    };
    assert!(processor.update_gesture(op_transform).is_ok());

    // Update via DocumentOp::UpdateText
    let op_text = DocumentOp::UpdateText {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        new_text: "Live Text Scrubbing".to_string(),
        old_text: None,
    };
    assert!(processor.update_gesture(op_text).is_ok());

    // Unsupported op during gesture (e.g. AddTrack) returns ConstraintViolation
    let bad_op = DocumentOp::AddTrack {
        scene_id,
        track: Track::new("t", "T", TrackKind::Audio, 0),
        index: None,
    };
    assert!(matches!(
        processor.update_gesture(bad_op),
        Err(OpError::ConstraintViolation(_))
    ));

    processor.commit_gesture().unwrap();
    assert_eq!(processor.undo_count(), 1);

    // Undo restores both transform and text simultaneously
    processor.undo().unwrap();
    let node = processor.project().find_node(&node_id).unwrap().1;
    assert_eq!(node.transform.position.static_value().unwrap().x, 540.0);
    if let NodeKind::Text(t) = &node.kind {
        assert_eq!(t.text, "Design with Kadra");
    }
}

#[test]
fn test_op_17_visibility_undo_redo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-card-bg");

    assert!(
        processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .is_visible
    );

    // Hide node
    let op = DocumentOp::UpdateVisibility {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        is_visible: false,
        old_is_visible: None,
    };
    assert!(processor.apply(op).is_ok());
    assert!(
        !processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .is_visible
    );

    // Undo -> visible again
    assert!(processor.undo().is_ok());
    assert!(
        processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .is_visible
    );

    // Redo -> hidden again
    assert!(processor.redo().is_ok());
    assert!(
        !processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .is_visible
    );
}

#[test]
fn test_op_18_lock_undo_redo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-card-bg");

    assert!(!processor.project().find_node(&node_id).unwrap().1.is_locked);

    // Lock node
    let op = DocumentOp::UpdateLock {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        is_locked: true,
        old_is_locked: None,
    };
    assert!(processor.apply(op).is_ok());
    assert!(processor.project().find_node(&node_id).unwrap().1.is_locked);

    // Undo
    assert!(processor.undo().is_ok());
    assert!(!processor.project().find_node(&node_id).unwrap().1.is_locked);

    // Redo
    assert!(processor.redo().is_ok());
    assert!(processor.project().find_node(&node_id).unwrap().1.is_locked);
}

#[test]
fn test_op_19_blend_mode_undo_redo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-card-bg");

    assert_eq!(
        processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .blend_mode,
        BlendMode::Normal
    );

    // Change to Multiply
    let op = DocumentOp::UpdateBlendMode {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        blend_mode: BlendMode::Multiply,
        old_blend_mode: None,
    };
    assert!(processor.apply(op).is_ok());
    assert_eq!(
        processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .blend_mode,
        BlendMode::Multiply
    );

    // Undo
    assert!(processor.undo().is_ok());
    assert_eq!(
        processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .blend_mode,
        BlendMode::Normal
    );

    // Redo
    assert!(processor.redo().is_ok());
    assert_eq!(
        processor
            .project()
            .find_node(&node_id)
            .unwrap()
            .1
            .blend_mode,
        BlendMode::Multiply
    );
}

#[test]
fn test_op_20_node_name_undo_redo() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    assert_eq!(
        processor.project().find_node(&node_id).unwrap().1.name,
        "Hero Heading"
    );

    let op = DocumentOp::UpdateNodeName {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        new_name: "Custom Heading Name".to_string(),
        old_name: None,
    };
    assert!(processor.apply(op).is_ok());
    assert_eq!(
        processor.project().find_node(&node_id).unwrap().1.name,
        "Custom Heading Name"
    );

    assert!(processor.undo().is_ok());
    assert_eq!(
        processor.project().find_node(&node_id).unwrap().1.name,
        "Hero Heading"
    );

    assert!(processor.redo().is_ok());
    assert_eq!(
        processor.project().find_node(&node_id).unwrap().1.name,
        "Custom Heading Name"
    );
}

#[test]
fn test_op_21_shape_style_undo_redo_and_validation() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-card-bg");

    // Invalid shape validation: negative corner radius
    let bad_shape = ShapeNode {
        shape_type: ShapeType::RoundedRectangle {
            corner_radius: -5.0,
        },
        fill: ShapeFill::Solid {
            color: ColorRgba::rgb(255, 0, 0),
        },
        stroke: None,
    };
    let bad_op = DocumentOp::UpdateShapeStyle {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        new_shape: bad_shape,
        old_shape: None,
    };
    assert!(matches!(
        processor.apply(bad_op),
        Err(OpError::ValidationFailed(_))
    ));

    // Valid update: switch to ellipse with red fill
    let new_shape = ShapeNode {
        shape_type: ShapeType::Ellipse,
        fill: ShapeFill::Solid {
            color: ColorRgba::rgb(255, 0, 0),
        },
        stroke: Some(ShapeStroke {
            color: ColorRgba::BLACK,
            width: 4.0,
        }),
    };
    let valid_op = DocumentOp::UpdateShapeStyle {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        new_shape: new_shape.clone(),
        old_shape: None,
    };
    assert!(processor.apply(valid_op).is_ok());

    let node = processor.project().find_node(&node_id).unwrap().1;
    if let NodeKind::Shape(s) = &node.kind {
        assert_eq!(s.shape_type, ShapeType::Ellipse);
        assert_eq!(
            s.fill,
            ShapeFill::Solid {
                color: ColorRgba::rgb(255, 0, 0)
            }
        );
    } else {
        panic!("Expected Shape node");
    }

    // Undo
    assert!(processor.undo().is_ok());
    let node = processor.project().find_node(&node_id).unwrap().1;
    if let NodeKind::Shape(s) = &node.kind {
        assert!(matches!(s.shape_type, ShapeType::RoundedRectangle { .. }));
    } else {
        panic!("Expected Shape node");
    }

    // Redo
    assert!(processor.redo().is_ok());
    let node = processor.project().find_node(&node_id).unwrap().1;
    if let NodeKind::Shape(s) = &node.kind {
        assert_eq!(s.shape_type, ShapeType::Ellipse);
    } else {
        panic!("Expected Shape node");
    }
}

#[test]
fn test_op_22_text_style_undo_redo_and_validation() {
    let project = sample_project();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-title");

    // Invalid: font_size <= 0
    let bad_style = TextNode {
        font_size: 0.0,
        ..Default::default()
    };
    let bad_op = DocumentOp::UpdateTextStyle {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        new_style: bad_style,
        old_style: None,
    };
    assert!(matches!(
        processor.apply(bad_op),
        Err(OpError::ValidationFailed(_))
    ));

    // Valid update: change font size, weight, alignment
    let new_style = TextNode {
        text: "Design with Kadra".to_string(),
        font_size: 64.0,
        font_weight: 800,
        alignment: TextAlignment::Center,
        color: ColorRgba::rgb(255, 0, 128),
        ..Default::default()
    };

    let valid_op = DocumentOp::UpdateTextStyle {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        new_style: new_style.clone(),
        old_style: None,
    };
    assert!(processor.apply(valid_op).is_ok());

    let node = processor.project().find_node(&node_id).unwrap().1;
    if let NodeKind::Text(t) = &node.kind {
        assert_eq!(t.font_size, 64.0);
        assert_eq!(t.font_weight, 800);
        assert_eq!(t.alignment, TextAlignment::Center);
    } else {
        panic!("Expected Text node");
    }

    // Undo
    assert!(processor.undo().is_ok());
    let node = processor.project().find_node(&node_id).unwrap().1;
    if let NodeKind::Text(t) = &node.kind {
        assert_eq!(t.font_size, 56.0);
        assert_eq!(t.alignment, TextAlignment::Center);
    } else {
        panic!("Expected Text node");
    }

    // Redo
    assert!(processor.redo().is_ok());
    let node = processor.project().find_node(&node_id).unwrap().1;
    if let NodeKind::Text(t) = &node.kind {
        assert_eq!(t.font_size, 64.0);
        assert_eq!(t.alignment, TextAlignment::Center);
    } else {
        panic!("Expected Text node");
    }
}

#[test]
fn test_op_23_media_fit_undo_redo() {
    let mut project = sample_project();
    let scene_id = SceneId::new("scene-page-1");
    // Register an image asset and add an ImageNode
    let asset = AssetEntry::new(
        "asset-img-1",
        "photo.png",
        "hash123",
        AssetKind::Image,
        "png",
        1024,
    );
    project.assets.push(asset);

    let img_node = SceneNode::new_image(
        "node-img",
        "Photo",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::default(),
        ImageNode {
            asset_id: AssetId::new("asset-img-1"),
            fit: MediaFit::Contain,
        },
    );
    let scene = project.find_scene_mut(&scene_id).unwrap();
    scene.add_node(img_node);

    let mut processor = CommandProcessor::new(project);
    let node_id = NodeId::new("node-img");

    // Change fit to Cover
    let op = DocumentOp::UpdateMediaFit {
        scene_id: scene_id.clone(),
        node_id: node_id.clone(),
        new_fit: MediaFit::Cover,
        old_fit: None,
    };
    assert!(processor.apply(op).is_ok());
    let node = processor.project().find_node(&node_id).unwrap().1;
    if let NodeKind::Image(img) = &node.kind {
        assert_eq!(img.fit, MediaFit::Cover);
    } else {
        panic!("Expected Image node");
    }

    // Undo
    assert!(processor.undo().is_ok());
    let node = processor.project().find_node(&node_id).unwrap().1;
    if let NodeKind::Image(img) = &node.kind {
        assert_eq!(img.fit, MediaFit::Contain);
    } else {
        panic!("Expected Image node");
    }
}

#[test]
fn test_op_24_batch_with_new_ops_atomicity_and_serialization() {
    let project = sample_project();
    let initial_json = project.to_json_pretty().unwrap();
    let mut processor = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let node_id = NodeId::new("node-card-bg");

    // Atomic batch combining visibility, lock, blend_mode, name
    let batch = DocumentOp::Batch {
        operations: vec![
            DocumentOp::UpdateVisibility {
                scene_id: scene_id.clone(),
                node_id: node_id.clone(),
                is_visible: false,
                old_is_visible: None,
            },
            DocumentOp::UpdateLock {
                scene_id: scene_id.clone(),
                node_id: node_id.clone(),
                is_locked: true,
                old_is_locked: None,
            },
            DocumentOp::UpdateBlendMode {
                scene_id: scene_id.clone(),
                node_id: node_id.clone(),
                blend_mode: BlendMode::Overlay,
                old_blend_mode: None,
            },
            DocumentOp::UpdateNodeName {
                scene_id: scene_id.clone(),
                node_id: node_id.clone(),
                new_name: "Renamed Background".to_string(),
                old_name: None,
            },
        ],
    };

    // Serialize to JSON and deserialize back
    let serialized = serde_json::to_string(&batch).unwrap();
    let deserialized: DocumentOp = serde_json::from_str(&serialized).unwrap();
    assert_eq!(batch, deserialized);

    // Apply batch
    assert!(processor.apply(batch).is_ok());
    assert_eq!(processor.undo_count(), 1);

    let node = processor.project().find_node(&node_id).unwrap().1;
    assert!(!node.is_visible);
    assert!(node.is_locked);
    assert_eq!(node.blend_mode, BlendMode::Overlay);
    assert_eq!(node.name, "Renamed Background");

    // Single undo restores all 4 fields at once
    assert!(processor.undo().is_ok());
    let node = processor.project().find_node(&node_id).unwrap().1;
    assert!(node.is_visible);
    assert!(!node.is_locked);
    assert_eq!(node.blend_mode, BlendMode::Normal);
    assert_eq!(node.name, "Background Card");

    let restored_json = processor.project().to_json_pretty().unwrap();
    assert_eq!(initial_json, restored_json);
}
