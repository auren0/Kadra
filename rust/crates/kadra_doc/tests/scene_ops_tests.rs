use kadra_doc::{
    Animatable, AssetEntry, AssetId, AssetKind, BlendMode, CanvasSpec, ColorRgba, CommandProcessor,
    DocumentOp, GroupNode, ImageNode, MediaFit, NodeId, NodeKind, OpError, Point2D, Project, Scene,
    SceneId, SceneNode, ShapeNode, Size2D, TextAlignment, TextNode, TimeMicros, TimeRange, Track,
    TrackId, TrackKind, Transform2D, Validate,
};

fn build_single_page_project() -> Project {
    let spec = CanvasSpec::design_square_1080();
    let mut project = Project::new_empty("proj-pages", "Multi-Page Test", spec);
    project.assets.push(AssetEntry::new(
        "asset-photo-1",
        "photo.png",
        "a1b2c3d4e5f60718293a4b5c6d7e8f90",
        AssetKind::Image,
        "png",
        1024,
    ));

    let dur = TimeMicros::from_seconds_f64(5.0);
    let range = TimeRange::new(TimeMicros::ZERO, dur);
    let mut scene1 = Scene::new("scene-1", "Page 1", dur);
    scene1.add_track(Track::new(
        "track-1",
        "Main Track",
        TrackKind::VisualOverlay,
        0,
    ));

    let group = SceneNode {
        id: NodeId::new("node-group"),
        name: "Card Group".to_string(),
        time_range: range,
        track_id: Some(TrackId::new("track-1")),
        parent_id: None,
        transform: Transform2D::from_pos_size(
            Point2D::new(540.0, 540.0),
            Size2D::new(400.0, 400.0),
        ),
        opacity: Animatable::from_static(1.0),
        blend_mode: BlendMode::Normal,
        is_visible: true,
        is_locked: false,
        z_index: 10,
        kind: NodeKind::Group(GroupNode {
            children_ids: vec![NodeId::new("node-img"), NodeId::new("node-text")],
        }),
    };

    let mut img_node = SceneNode::new_image(
        "node-img",
        "Hero Photo",
        range,
        Transform2D::from_pos_size(Point2D::new(540.0, 500.0), Size2D::new(200.0, 200.0)),
        ImageNode {
            asset_id: AssetId::new("asset-photo-1"),
            fit: MediaFit::Cover,
        },
    );
    img_node.parent_id = Some(NodeId::new("node-group"));
    img_node.z_index = 0;

    let mut txt_node = SceneNode::new_text(
        "node-text",
        "Caption",
        range,
        Transform2D::from_pos_size(Point2D::new(540.0, 620.0), Size2D::new(300.0, 60.0)),
        TextNode {
            text: "Hello".to_string(),
            font_family: "Noto Sans".to_string(),
            font_size: 32.0,
            font_weight: 700,
            color: ColorRgba::BLACK,
            alignment: TextAlignment::Center,
            letter_spacing: 0.0,
            line_height: 1.2,
            font_asset_id: None,
        },
    );
    txt_node.parent_id = Some(NodeId::new("node-group"));
    txt_node.z_index = 1;

    scene1.add_node(group);
    scene1.add_node(img_node);
    scene1.add_node(txt_node);
    project.scenes.push(scene1);
    project
}

#[test]
fn test_add_scene_undo_redo_and_duplicate_id_rejection() {
    let project = build_single_page_project();
    let initial_json = project.to_json_pretty().unwrap();
    let mut processor = CommandProcessor::new(project);

    let dur = TimeMicros::from_seconds_f64(5.0);
    let mut scene2 = Scene::new("scene-2", "Page 2", dur);
    scene2.add_node(SceneNode::new_shape(
        "s2-rect",
        "Rect",
        TimeRange::new(TimeMicros::ZERO, dur),
        Transform2D::default(),
        ShapeNode::default(),
    ));

    processor
        .apply(DocumentOp::AddScene {
            scene: scene2.clone(),
            index: None,
        })
        .unwrap();
    assert_eq!(processor.project().scenes.len(), 2);
    assert_eq!(processor.undo_count(), 1);

    // Duplicate scene ID must fail without mutating document or undo stack
    let err = processor.apply(DocumentOp::AddScene {
        scene: scene2,
        index: None,
    });
    assert!(matches!(err, Err(OpError::SceneAlreadyExists(_))));
    assert_eq!(processor.project().scenes.len(), 2);
    assert_eq!(processor.undo_count(), 1);

    // Undo restores exact initial single-page state
    processor.undo().unwrap();
    assert_eq!(processor.project().to_json_pretty().unwrap(), initial_json);

    // Redo restores Page 2
    processor.redo().unwrap();
    assert_eq!(processor.project().scenes.len(), 2);
    assert_eq!(processor.project().scenes[1].id.as_str(), "scene-2");
}

#[test]
fn test_duplicate_scene_remaps_ids_preserves_hierarchy_order_and_assets() {
    let project = build_single_page_project();
    let mut processor = CommandProcessor::new(project);

    processor
        .apply(DocumentOp::DuplicateScene {
            source_scene_id: SceneId::new("scene-1"),
            new_scene_id: SceneId::new("scene-1-dup"),
            new_name: Some("Page 1 Copy".to_string()),
            index: None,
        })
        .unwrap();

    assert_eq!(processor.project().scenes.len(), 2);
    assert_eq!(processor.undo_count(), 1);
    processor.project().validate().unwrap();

    let src = &processor.project().scenes[0];
    let dup = &processor.project().scenes[1];
    assert_eq!(dup.id.as_str(), "scene-1-dup");
    assert_eq!(dup.name, "Page 1 Copy");
    assert_eq!(dup.nodes.len(), src.nodes.len());
    assert_eq!(dup.tracks.len(), src.tracks.len());

    // Every NodeId and TrackId in dup must differ from source
    let src_ids: Vec<&str> = src.nodes.iter().map(|n| n.id.as_str()).collect();
    for dup_node in &dup.nodes {
        assert!(!src_ids.contains(&dup_node.id.as_str()));
    }
    assert_ne!(dup.tracks[0].id, src.tracks[0].id);
    assert_eq!(dup.nodes[0].track_id.as_ref(), Some(&dup.tracks[0].id));

    // Group children_ids and child parent_id must reference the new IDs, preserving order
    let dup_group_id = dup.nodes[0].id.clone();
    let dup_img_id = dup.nodes[1].id.clone();
    let dup_txt_id = dup.nodes[2].id.clone();
    if let NodeKind::Group(GroupNode { children_ids }) = &dup.nodes[0].kind {
        assert_eq!(children_ids, &vec![dup_img_id.clone(), dup_txt_id.clone()]);
    } else {
        panic!("Expected Group node at index 0");
    }
    assert_eq!(dup.nodes[1].parent_id.as_ref(), Some(&dup_group_id));
    assert_eq!(dup.nodes[2].parent_id.as_ref(), Some(&dup_group_id));
    assert_eq!(dup.nodes[1].z_index, 0);
    assert_eq!(dup.nodes[2].z_index, 1);

    // Asset reference preserved
    if let NodeKind::Image(img) = &dup.nodes[1].kind {
        assert_eq!(img.asset_id.as_str(), "asset-photo-1");
    } else {
        panic!("Expected Image node at index 1");
    }

    let dup_snapshot = dup.clone();

    // Undo removes duplicated scene; Redo restores exact same duplicated scene & NodeIds
    processor.undo().unwrap();
    assert_eq!(processor.project().scenes.len(), 1);
    processor.redo().unwrap();
    assert_eq!(processor.project().scenes.len(), 2);
    assert_eq!(processor.project().scenes[1], dup_snapshot);
}

#[test]
fn test_remove_scene_rejects_last_page_and_restores_exact_index_on_undo() {
    let project = build_single_page_project();
    let mut processor = CommandProcessor::new(project);

    // Cannot remove the only remaining page
    let err = processor.apply(DocumentOp::RemoveScene {
        scene_id: SceneId::new("scene-1"),
        index: None,
        removed_scene: None,
    });
    assert!(matches!(err, Err(OpError::ConstraintViolation(_))));
    assert_eq!(processor.project().scenes.len(), 1);
    assert_eq!(processor.undo_count(), 0);

    // Add two more pages -> [scene-1, scene-2, scene-3]
    let dur = TimeMicros::from_seconds_f64(5.0);
    processor
        .apply(DocumentOp::AddScene {
            scene: Scene::new("scene-2", "Page 2", dur),
            index: None,
        })
        .unwrap();
    processor
        .apply(DocumentOp::AddScene {
            scene: Scene::new("scene-3", "Page 3", dur),
            index: None,
        })
        .unwrap();

    // Remove middle page (scene-2)
    processor
        .apply(DocumentOp::RemoveScene {
            scene_id: SceneId::new("scene-2"),
            index: None,
            removed_scene: None,
        })
        .unwrap();
    assert_eq!(
        processor
            .project()
            .scenes
            .iter()
            .map(|s| s.id.as_str())
            .collect::<Vec<_>>(),
        vec!["scene-1", "scene-3"]
    );

    // Undo restores scene-2 at index 1
    processor.undo().unwrap();
    assert_eq!(
        processor
            .project()
            .scenes
            .iter()
            .map(|s| s.id.as_str())
            .collect::<Vec<_>>(),
        vec!["scene-1", "scene-2", "scene-3"]
    );
}

#[test]
fn test_reorder_scene_undo_redo_and_bounds_check() {
    let project = build_single_page_project();
    let mut processor = CommandProcessor::new(project);
    let dur = TimeMicros::from_seconds_f64(5.0);

    processor
        .apply(DocumentOp::AddScene {
            scene: Scene::new("scene-2", "Page 2", dur),
            index: None,
        })
        .unwrap();
    processor
        .apply(DocumentOp::AddScene {
            scene: Scene::new("scene-3", "Page 3", dur),
            index: None,
        })
        .unwrap();

    let undo_before = processor.undo_count();

    // Out-of-bounds reorder fails cleanly without changing document or undo stack
    let oob = processor.apply(DocumentOp::ReorderScene {
        scene_id: SceneId::new("scene-1"),
        from_index: 0,
        to_index: 99,
    });
    assert!(matches!(oob, Err(OpError::IndexOutOfBounds { .. })));
    assert_eq!(processor.undo_count(), undo_before);

    // No-op reorder (0 -> 0) adds 0 Undo entries
    processor
        .apply(DocumentOp::ReorderScene {
            scene_id: SceneId::new("scene-1"),
            from_index: 0,
            to_index: 0,
        })
        .unwrap();
    assert_eq!(processor.undo_count(), undo_before);

    // Move scene-1 from index 0 to index 2 -> [scene-2, scene-3, scene-1]
    processor
        .apply(DocumentOp::ReorderScene {
            scene_id: SceneId::new("scene-1"),
            from_index: 0,
            to_index: 2,
        })
        .unwrap();
    assert_eq!(processor.undo_count(), undo_before + 1);
    assert_eq!(
        processor
            .project()
            .scenes
            .iter()
            .map(|s| s.id.as_str())
            .collect::<Vec<_>>(),
        vec!["scene-2", "scene-3", "scene-1"]
    );

    processor.undo().unwrap();
    assert_eq!(
        processor
            .project()
            .scenes
            .iter()
            .map(|s| s.id.as_str())
            .collect::<Vec<_>>(),
        vec!["scene-1", "scene-2", "scene-3"]
    );

    processor.redo().unwrap();
    assert_eq!(
        processor
            .project()
            .scenes
            .iter()
            .map(|s| s.id.as_str())
            .collect::<Vec<_>>(),
        vec!["scene-2", "scene-3", "scene-1"]
    );
}
