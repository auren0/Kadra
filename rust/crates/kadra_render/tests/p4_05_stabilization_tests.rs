//! P4-05 Stabilization & Regression Test Suite (Rust)
//!
//! Covers all four audit defects:
//! - Hierarchical Lock Propagation (tests 1..5)
//! - Deterministic Hierarchical Layer Ordering (tests 6..14)
//! - Font Asset Identity Synchronization (tests 15..20)
//! - Continuous Property Gesture Coalescing for Shape/Text Styles (test 21)

use kadra_doc::{
    Animatable, AssetId, BlendMode, CanvasSpec, ColorRgba, CommandProcessor, DocumentOp, GroupNode,
    NodeId, NodeKind, OpError, Point2D, Project, Scale2D, Scene, SceneId, SceneNode, ShapeFill,
    ShapeNode, ShapeStroke, ShapeType, Size2D, TextAlignment, TextNode, TimeMicros, TimeRange,
    Track, TrackId, TrackKind, Transform2D, Validate,
};
use kadra_render::{
    compute_scene_node_bounds, compute_scene_node_bounds_with_fonts, hit_test, hit_test_with_fonts,
    FontManager, RenderOptions, SceneRenderer,
};
use kadra_storage::ProjectStore;
use tempfile::tempdir;

static NOTO_SANS_BYTES: &[u8] = include_bytes!("../assets/fonts/NotoSans.ttf");
static NOTO_ARABIC_BYTES: &[u8] = include_bytes!("../assets/fonts/NotoSansArabic.ttf");

fn rect_node(id: &str, name: &str, x: f64, y: f64, w: f64, h: f64, color: ColorRgba) -> SceneNode {
    SceneNode::new_shape(
        id,
        name,
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(x, y), Size2D::new(w, h)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid { color },
            stroke: None,
        },
    )
}

fn group_node(id: &str, name: &str, children: Vec<&str>, locked: bool) -> SceneNode {
    SceneNode {
        id: NodeId::new(id),
        name: name.to_string(),
        time_range: TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        track_id: None,
        parent_id: None,
        transform: Transform2D {
            position: Animatable::from_static(Point2D::ZERO),
            size: Size2D::ZERO,
            scale: Animatable::from_static(Scale2D::ONE),
            rotation_deg: Animatable::from_static(0.0),
            anchor: Point2D::ZERO,
        },
        opacity: Animatable::from_static(1.0),
        blend_mode: BlendMode::Normal,
        is_visible: true,
        is_locked: locked,
        z_index: 0,
        kind: NodeKind::Group(GroupNode {
            children_ids: children.into_iter().map(NodeId::new).collect(),
        }),
    }
}

fn test_spec(width: u32, height: u32) -> CanvasSpec {
    CanvasSpec {
        width,
        height,
        background_color: ColorRgba::WHITE,
        ..CanvasSpec::design_square_1080()
    }
}

// ============================================================================
// Defect #1 — Hierarchical Lock Propagation (Tests 1..5)
// ============================================================================

#[test]
fn test_lock_1_locked_parent_excludes_child_from_hit_test() {
    let mut scene = Scene::new("s1", "Scene", TimeMicros::from_seconds_f64(5.0));

    let bg = rect_node(
        "bg-unlocked",
        "Unlocked Background",
        0.0,
        0.0,
        100.0,
        100.0,
        ColorRgba::rgb(0, 200, 0),
    );
    let grp = group_node("grp-1", "Locked Group", vec!["child-1"], true);
    let mut child = rect_node(
        "child-1",
        "Child Box",
        10.0,
        10.0,
        80.0,
        80.0,
        ColorRgba::rgb(255, 0, 0),
    );
    child.parent_id = Some(NodeId::new("grp-1"));
    child.is_locked = false;

    scene.nodes.push(bg);
    scene.nodes.push(grp);
    scene.nodes.push(child);

    // Hit at (50, 50) skips child-1 (effectively locked via grp-1) and strikes bg-unlocked beneath
    let hit = hit_test(&scene, Point2D::new(50.0, 50.0), TimeMicros::ZERO, false)
        .expect("should hit unlocked node beneath locked group");
    assert_eq!(hit.node_id.as_str(), "bg-unlocked");
}

#[test]
fn test_lock_2_multi_level_nested_group_lock_propagation_and_cycle_safety() {
    let mut scene = Scene::new("s1", "Nested Lock", TimeMicros::from_seconds_f64(5.0));

    // 3-level hierarchy: root_grp (locked) -> mid_grp (unlocked) -> leaf_grp (unlocked) -> leaf (unlocked)
    let root_grp = group_node("grp-root", "Root Group", vec!["grp-mid"], true);
    let mut mid_grp = group_node("grp-mid", "Mid Group", vec!["grp-leaf"], false);
    mid_grp.parent_id = Some(NodeId::new("grp-root"));
    let mut leaf_grp = group_node("grp-leaf", "Leaf Group", vec!["leaf-rect"], false);
    leaf_grp.parent_id = Some(NodeId::new("grp-mid"));

    let mut leaf = rect_node(
        "leaf-rect",
        "Deep Leaf",
        10.0,
        10.0,
        80.0,
        80.0,
        ColorRgba::rgb(0, 0, 255),
    );
    leaf.parent_id = Some(NodeId::new("grp-leaf"));
    leaf.is_locked = false;

    scene.nodes.push(root_grp);
    scene.nodes.push(mid_grp);
    scene.nodes.push(leaf_grp);
    scene.nodes.push(leaf);

    assert!(
        hit_test(&scene, Point2D::new(50.0, 50.0), TimeMicros::ZERO, false).is_none(),
        "Leaf under locked great-grandparent must be excluded from hit-testing"
    );

    let bounds = compute_scene_node_bounds(&scene, TimeMicros::ZERO, false);
    assert_eq!(bounds.len(), 1);
    assert!(!bounds[0].is_locked);
    assert!(bounds[0].effective_locked);

    // Corrupted cyclic hierarchy must terminate safely without infinite recursion
    let mut cyclic_scene = Scene::new("s-cyc", "Cyclic", TimeMicros::from_seconds_f64(5.0));
    let mut g_a = group_node("g-a", "A", vec!["g-b"], false);
    g_a.parent_id = Some(NodeId::new("g-b"));
    let mut g_b = group_node("g-b", "B", vec!["g-a", "leaf-c"], true);
    g_b.parent_id = Some(NodeId::new("g-a"));
    let mut leaf_c = rect_node(
        "leaf-c",
        "Cyclic Leaf",
        0.0,
        0.0,
        50.0,
        50.0,
        ColorRgba::BLACK,
    );
    leaf_c.parent_id = Some(NodeId::new("g-a"));
    cyclic_scene.nodes.push(g_a);
    cyclic_scene.nodes.push(g_b);
    cyclic_scene.nodes.push(leaf_c);

    let cyclic_bounds = compute_scene_node_bounds(&cyclic_scene, TimeMicros::ZERO, false);
    assert_eq!(cyclic_bounds.len(), 1);
    assert!(cyclic_bounds[0].effective_locked);
    assert!(hit_test(
        &cyclic_scene,
        Point2D::new(25.0, 25.0),
        TimeMicros::ZERO,
        false
    )
    .is_none());
}

#[test]
fn test_lock_3_unlocking_group_preserves_child_own_lock() {
    let mut project = Project::new_empty("p-lock", "Lock Preserve", test_spec(200, 200));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    let grp = group_node(
        "grp-1",
        "Group",
        vec!["child-own-locked", "child-free"],
        false,
    );
    let mut child_locked = rect_node(
        "child-own-locked",
        "Own Locked Child",
        10.0,
        10.0,
        40.0,
        40.0,
        ColorRgba::rgb(255, 0, 0),
    );
    child_locked.parent_id = Some(NodeId::new("grp-1"));
    child_locked.is_locked = true;

    let mut child_free = rect_node(
        "child-free",
        "Unlocked Child",
        100.0,
        10.0,
        40.0,
        40.0,
        ColorRgba::rgb(0, 255, 0),
    );
    child_free.parent_id = Some(NodeId::new("grp-1"));
    child_free.is_locked = false;

    scene.nodes.push(grp);
    scene.nodes.push(child_locked);
    scene.nodes.push(child_free);
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);

    // Lock parent group via DocumentOp
    proc.apply(DocumentOp::UpdateLock {
        scene_id: SceneId::new("s1"),
        node_id: NodeId::new("grp-1"),
        is_locked: true,
        old_is_locked: None,
    })
    .unwrap();

    // Own is_locked flags of children must NOT have been mutated
    assert!(
        proc.project()
            .find_node(&NodeId::new("child-own-locked"))
            .unwrap()
            .1
            .is_locked
    );
    assert!(
        !proc
            .project()
            .find_node(&NodeId::new("child-free"))
            .unwrap()
            .1
            .is_locked
    );

    // Both children are effectively locked while group is locked
    let bounds_locked =
        compute_scene_node_bounds(&proc.project().scenes[0], TimeMicros::ZERO, false);
    assert!(bounds_locked.iter().all(|b| b.effective_locked));

    // Unlock parent group
    proc.apply(DocumentOp::UpdateLock {
        scene_id: SceneId::new("s1"),
        node_id: NodeId::new("grp-1"),
        is_locked: false,
        old_is_locked: None,
    })
    .unwrap();

    // child-own-locked remains locked; child-free becomes unlocked and hit-testable
    let bounds_after =
        compute_scene_node_bounds(&proc.project().scenes[0], TimeMicros::ZERO, false);
    let b_own = bounds_after
        .iter()
        .find(|b| b.node_id.as_str() == "child-own-locked")
        .unwrap();
    let b_free = bounds_after
        .iter()
        .find(|b| b.node_id.as_str() == "child-free")
        .unwrap();
    assert!(b_own.is_locked && b_own.effective_locked);
    assert!(!b_free.is_locked && !b_free.effective_locked);

    assert!(hit_test(
        &proc.project().scenes[0],
        Point2D::new(25.0, 25.0),
        TimeMicros::ZERO,
        false
    )
    .is_none());
    let hit_free = hit_test(
        &proc.project().scenes[0],
        Point2D::new(120.0, 25.0),
        TimeMicros::ZERO,
        false,
    );
    assert_eq!(hit_free.unwrap().node_id.as_str(), "child-free");
}

#[test]
fn test_lock_4_effective_lock_propagated_through_bounds_and_not_serialized() {
    let mut project = Project::new_empty("p-bounds", "Bounds Lock", test_spec(200, 200));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    let grp = group_node("grp-1", "Locked Group", vec!["c1"], true);
    let mut c1 = rect_node(
        "c1",
        "Child",
        20.0,
        20.0,
        60.0,
        60.0,
        ColorRgba::rgb(10, 20, 30),
    );
    c1.parent_id = Some(NodeId::new("grp-1"));
    c1.is_locked = false;

    scene.nodes.push(grp);
    scene.nodes.push(c1);
    project.scenes.push(scene);

    let bounds = compute_scene_node_bounds(&project.scenes[0], TimeMicros::ZERO, false);
    assert_eq!(bounds.len(), 1);
    assert!(!bounds[0].is_locked, "Own lock flag must stay false");
    assert!(
        bounds[0].effective_locked,
        "Effective lock must be true when parent is locked"
    );

    // effective_locked is computed state and must NEVER be written into serialized Project JSON
    let json = project.to_json().unwrap();
    assert!(
        !json.contains("effective_locked"),
        "Serialized document JSON must not contain effective_locked"
    );
}

#[test]
fn test_lock_5_locking_does_not_change_rendered_pixels() {
    let spec = test_spec(100, 100);
    let mut scene = Scene::new("s1", "Render Lock", TimeMicros::from_seconds_f64(5.0));

    let grp = group_node("grp-1", "Group", vec!["c1"], false);
    let mut c1 = rect_node(
        "c1",
        "Red Box",
        20.0,
        20.0,
        60.0,
        60.0,
        ColorRgba::rgb(220, 40, 40),
    );
    c1.parent_id = Some(NodeId::new("grp-1"));
    scene.nodes.push(grp);
    scene.nodes.push(c1);

    let mut renderer = SceneRenderer::new();
    let unlocked_frame = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .unwrap();

    // Lock both parent group and child node
    scene.nodes[0].is_locked = true;
    scene.nodes[1].is_locked = true;

    let locked_frame = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .unwrap();

    assert_eq!(
        unlocked_frame.data, locked_frame.data,
        "Locking must produce bit-for-bit identical rendered pixels"
    );
    assert_eq!(
        locked_frame.get_pixel(50, 50).unwrap(),
        ColorRgba::rgb(220, 40, 40)
    );
}

// ============================================================================
// Defect #2 — Deterministic Hierarchical Layer Ordering (Tests 6..14)
// ============================================================================

#[test]
fn test_order_6_reorder_same_z_index() {
    let mut project = Project::new_empty("p-ord6", "Same Z", test_spec(100, 100));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    scene.nodes.push(rect_node(
        "a",
        "A",
        10.0,
        10.0,
        50.0,
        50.0,
        ColorRgba::rgb(255, 0, 0),
    ));
    scene.nodes.push(rect_node(
        "b",
        "B",
        10.0,
        10.0,
        50.0,
        50.0,
        ColorRgba::rgb(0, 255, 0),
    ));
    scene.nodes.push(rect_node(
        "c",
        "C",
        10.0,
        10.0,
        50.0,
        50.0,
        ColorRgba::rgb(0, 0, 255),
    ));
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);
    // Move "a" (sibling 0) to top (sibling 2)
    proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("a"),
        2,
        Some(None),
        Some(None),
    ))
    .unwrap();

    let order: Vec<&str> = proc.project().scenes[0]
        .composition_order_indices()
        .into_iter()
        .map(|i| proc.project().scenes[0].nodes[i].id.as_str())
        .collect();
    assert_eq!(order, vec!["b", "c", "a"]);
}

#[test]
fn test_order_7_reorder_different_z_index() {
    let mut project = Project::new_empty("p-ord7", "Diff Z", test_spec(100, 100));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    let mut a = rect_node("a", "A", 10.0, 10.0, 60.0, 60.0, ColorRgba::rgb(255, 0, 0));
    a.z_index = 20;
    let mut b = rect_node("b", "B", 10.0, 10.0, 60.0, 60.0, ColorRgba::rgb(0, 255, 0));
    b.z_index = 0;
    let mut c = rect_node("c", "C", 10.0, 10.0, 60.0, 60.0, ColorRgba::rgb(0, 0, 255));
    c.z_index = 10;

    // Deliberately pushed out of z_index order into scene.nodes
    scene.nodes.push(a);
    scene.nodes.push(b);
    scene.nodes.push(c);
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);

    // Initial canonical order is b (z=0), c (z=10), a (z=20)
    let before: Vec<&str> = proc.project().scenes[0]
        .composition_order_indices()
        .into_iter()
        .map(|i| proc.project().scenes[0].nodes[i].id.as_str())
        .collect();
    assert_eq!(before, vec!["b", "c", "a"]);

    // Move "a" (top, z=20) down between "b" and "c" (sibling index 1)
    proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("a"),
        1,
        Some(None),
        Some(None),
    ))
    .unwrap();

    let after_mid: Vec<&str> = proc.project().scenes[0]
        .composition_order_indices()
        .into_iter()
        .map(|i| proc.project().scenes[0].nodes[i].id.as_str())
        .collect();
    assert_eq!(after_mid, vec!["b", "a", "c"]);

    // Move "c" (top, z=10) to very bottom (sibling index 0)
    proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("c"),
        0,
        Some(None),
        Some(None),
    ))
    .unwrap();

    let after_bottom: Vec<&str> = proc.project().scenes[0]
        .composition_order_indices()
        .into_iter()
        .map(|i| proc.project().scenes[0].nodes[i].id.as_str())
        .collect();
    assert_eq!(after_bottom, vec!["c", "b", "a"]);
}

#[test]
fn test_order_8_reorder_inside_group() {
    let mut project = Project::new_empty("p-ord8", "Group Reorder", test_spec(100, 100));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    let grp = group_node("grp", "Group", vec!["c1", "c2", "c3"], false);
    let mut c1 = rect_node(
        "c1",
        "C1",
        10.0,
        10.0,
        60.0,
        60.0,
        ColorRgba::rgb(255, 0, 0),
    );
    c1.parent_id = Some(NodeId::new("grp"));
    c1.z_index = 0;
    let mut c2 = rect_node(
        "c2",
        "C2",
        10.0,
        10.0,
        60.0,
        60.0,
        ColorRgba::rgb(0, 255, 0),
    );
    c2.parent_id = Some(NodeId::new("grp"));
    c2.z_index = 5;
    let mut c3 = rect_node(
        "c3",
        "C3",
        10.0,
        10.0,
        60.0,
        60.0,
        ColorRgba::rgb(0, 0, 255),
    );
    c3.parent_id = Some(NodeId::new("grp"));
    c3.z_index = 15;

    scene.nodes.push(grp);
    scene.nodes.push(c1);
    scene.nodes.push(c2);
    scene.nodes.push(c3);
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);

    // Move c3 (top child, z=15) to bottom of group (sibling index 0)
    proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("c3"),
        0,
        Some(Some(NodeId::new("grp"))),
        Some(None),
    ))
    .unwrap();

    let order: Vec<&str> = proc.project().scenes[0]
        .ordered_children_indices(&NodeId::new("grp"))
        .into_iter()
        .map(|i| proc.project().scenes[0].nodes[i].id.as_str())
        .collect();
    assert_eq!(order, vec!["c3", "c1", "c2"]);

    // Verify parent_id integrity preserved for all children
    for cid in ["c1", "c2", "c3"] {
        assert_eq!(
            proc.project()
                .find_node(&NodeId::new(cid))
                .unwrap()
                .1
                .parent_id,
            Some(NodeId::new("grp"))
        );
    }
}

#[test]
fn test_order_9_group_children_ids_consistency() {
    let mut project = Project::new_empty("p-ord9", "Children IDs Sync", test_spec(100, 100));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    let grp = group_node("grp", "Group", vec!["c1", "c2", "c3"], false);
    let mut c1 = rect_node("c1", "C1", 0.0, 0.0, 50.0, 50.0, ColorRgba::rgb(255, 0, 0));
    c1.parent_id = Some(NodeId::new("grp"));
    let mut c2 = rect_node("c2", "C2", 0.0, 0.0, 50.0, 50.0, ColorRgba::rgb(0, 255, 0));
    c2.parent_id = Some(NodeId::new("grp"));
    let mut c3 = rect_node("c3", "C3", 0.0, 0.0, 50.0, 50.0, ColorRgba::rgb(0, 0, 255));
    c3.parent_id = Some(NodeId::new("grp"));

    scene.nodes.push(grp);
    scene.nodes.push(c1);
    scene.nodes.push(c2);
    scene.nodes.push(c3);
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);
    proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("c1"),
        2,
        Some(Some(NodeId::new("grp"))),
        None,
    ))
    .unwrap();

    let grp_node = proc.project().find_node(&NodeId::new("grp")).unwrap().1;
    let children_ids = match &grp_node.kind {
        NodeKind::Group(g) => g
            .children_ids
            .iter()
            .map(|id| id.as_str())
            .collect::<Vec<_>>(),
        _ => panic!("expected group"),
    };
    assert_eq!(children_ids, vec!["c2", "c3", "c1"]);

    // Verify no duplicate IDs and document passes Validate
    assert!(proc.project().validate().is_ok());
}

#[test]
fn test_order_10_reject_invalid_cross_group_and_cross_track_moves() {
    let mut project = Project::new_empty("p-ord10", "Invalid Moves", test_spec(100, 100));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    let t1 = Track::new("trk-1", "Track 1", TrackKind::VisualOverlay, 0);
    let t2 = Track::new("trk-2", "Track 2", TrackKind::VisualOverlay, 10);
    scene.tracks.push(t1);
    scene.tracks.push(t2);

    let grp1 = group_node("grp-1", "Group 1", vec!["c1"], false);
    let mut c1 = rect_node("c1", "Child 1", 0.0, 0.0, 30.0, 30.0, ColorRgba::BLACK);
    c1.parent_id = Some(NodeId::new("grp-1"));

    let mut root_t1 = rect_node("r-t1", "Root T1", 0.0, 0.0, 30.0, 30.0, ColorRgba::BLACK);
    root_t1.track_id = Some(TrackId::new("trk-1"));
    let mut root_t2 = rect_node("r-t2", "Root T2", 0.0, 0.0, 30.0, 30.0, ColorRgba::BLACK);
    root_t2.track_id = Some(TrackId::new("trk-2"));

    scene.nodes.push(grp1);
    scene.nodes.push(c1);
    scene.nodes.push(root_t1);
    scene.nodes.push(root_t2);
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);

    // 1. Cross-group move rejected (attempting to drop child c1 into root)
    let cross_grp_err = proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("c1"),
        0,
        Some(None), // expected root, but c1 belongs to grp-1
        None,
    ));
    assert!(matches!(
        cross_grp_err,
        Err(OpError::ConstraintViolation(_))
    ));
    assert_eq!(proc.undo_count(), 0);

    // 2. Cross-track move rejected (r-t1 onto r-t2)
    let cross_trk_err = proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("r-t1"),
        0,
        Some(None),
        Some(Some(TrackId::new("trk-2"))),
    ));
    assert!(matches!(
        cross_trk_err,
        Err(OpError::ConstraintViolation(_))
    ));
    assert_eq!(proc.undo_count(), 0);

    // 3. Legacy cross-parent move rejected (c1 at idx 1 to grp1 at idx 0)
    let legacy_cross_err = proc.apply(DocumentOp::reorder_node(
        SceneId::new("s1"),
        NodeId::new("c1"),
        1,
        0,
    ));
    assert!(matches!(
        legacy_cross_err,
        Err(OpError::ConstraintViolation(_))
    ));
    assert_eq!(proc.undo_count(), 0);

    // 4. No-op reorder creates 0 Undo records
    proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("r-t1"),
        0,
        Some(None),
        Some(Some(TrackId::new("trk-1"))),
    ))
    .unwrap();
    assert_eq!(proc.undo_count(), 0);
}

#[test]
fn test_order_11_undo_redo_restores_composition_order_and_z_index() {
    let mut project = Project::new_empty("p-ord11", "Undo Redo Order", test_spec(100, 100));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    let grp = group_node("grp", "Group", vec!["c1", "c2"], false);
    let mut c1 = rect_node("c1", "C1", 0.0, 0.0, 50.0, 50.0, ColorRgba::rgb(255, 0, 0));
    c1.parent_id = Some(NodeId::new("grp"));
    c1.z_index = 2;
    let mut c2 = rect_node("c2", "C2", 0.0, 0.0, 50.0, 50.0, ColorRgba::rgb(0, 0, 255));
    c2.parent_id = Some(NodeId::new("grp"));
    c2.z_index = 17;

    scene.nodes.push(grp);
    scene.nodes.push(c1);
    scene.nodes.push(c2);
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);
    let initial_json = proc.project().to_json().unwrap();

    // Move c2 below c1 -> 1 undo record
    proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("c2"),
        0,
        Some(Some(NodeId::new("grp"))),
        None,
    ))
    .unwrap();
    assert_eq!(proc.undo_count(), 1);
    let reordered_json = proc.project().to_json().unwrap();
    assert_ne!(initial_json, reordered_json);

    // Undo restores exact initial order, exact z_index (17), and exact children_ids
    proc.undo().unwrap();
    assert_eq!(proc.project().to_json().unwrap(), initial_json);
    assert_eq!(
        proc.project()
            .find_node(&NodeId::new("c2"))
            .unwrap()
            .1
            .z_index,
        17
    );

    // Redo reproduces exact reordered state
    proc.redo().unwrap();
    assert_eq!(proc.project().to_json().unwrap(), reordered_json);
}

#[test]
fn test_order_12_hit_test_selects_new_top_after_reorder() {
    let mut project = Project::new_empty("p-ord12", "HitTest Reorder", test_spec(100, 100));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    let mut bottom = rect_node(
        "bottom",
        "Bottom",
        10.0,
        10.0,
        80.0,
        80.0,
        ColorRgba::rgb(255, 0, 0),
    );
    bottom.z_index = 0;
    let mut top = rect_node(
        "top",
        "Top",
        10.0,
        10.0,
        80.0,
        80.0,
        ColorRgba::rgb(0, 0, 255),
    );
    top.z_index = 50;

    scene.nodes.push(bottom);
    scene.nodes.push(top);
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);
    assert_eq!(
        hit_test(
            &proc.project().scenes[0],
            Point2D::new(50.0, 50.0),
            TimeMicros::ZERO,
            false
        )
        .unwrap()
        .node_id
        .as_str(),
        "top"
    );

    // Reorder bottom above top
    proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("bottom"),
        1,
        Some(None),
        Some(None),
    ))
    .unwrap();

    assert_eq!(
        hit_test(
            &proc.project().scenes[0],
            Point2D::new(50.0, 50.0),
            TimeMicros::ZERO,
            false
        )
        .unwrap()
        .node_id
        .as_str(),
        "bottom"
    );
}

#[test]
fn test_order_13_real_pixels_of_overlapping_shapes_after_reorder() {
    let spec = test_spec(100, 100);
    let mut project = Project::new_empty("p-ord13", "Pixels Reorder", spec);
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    let mut red = rect_node(
        "red",
        "Red",
        10.0,
        10.0,
        80.0,
        80.0,
        ColorRgba::rgb(255, 0, 0),
    );
    red.z_index = 0;
    let mut green = rect_node(
        "green",
        "Green",
        10.0,
        10.0,
        80.0,
        80.0,
        ColorRgba::rgb(0, 255, 0),
    );
    green.z_index = 5;
    let mut blue = rect_node(
        "blue",
        "Blue",
        10.0,
        10.0,
        80.0,
        80.0,
        ColorRgba::rgb(0, 0, 255),
    );
    blue.z_index = 100;

    scene.nodes.push(red);
    scene.nodes.push(green);
    scene.nodes.push(blue);
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);
    let mut renderer = SceneRenderer::new();

    // Initially blue (z=100) is painted on top
    let frame0 = renderer
        .render_project(proc.project(), None, &RenderOptions::default())
        .unwrap();
    assert_eq!(frame0.get_pixel(50, 50).unwrap(), ColorRgba::rgb(0, 0, 255));

    // Move red (z=0) to top (sibling 2)
    proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("red"),
        2,
        Some(None),
        Some(None),
    ))
    .unwrap();

    let frame1 = renderer
        .render_project(proc.project(), None, &RenderOptions::default())
        .unwrap();
    assert_eq!(frame1.get_pixel(50, 50).unwrap(), ColorRgba::rgb(255, 0, 0));

    // Move blue (z=100, now middle) to bottom (sibling 0) and red to middle -> green becomes top?
    // First test Undo restores blue on top!
    proc.undo().unwrap();
    let frame_undo = renderer
        .render_project(proc.project(), None, &RenderOptions::default())
        .unwrap();
    assert_eq!(
        frame_undo.get_pixel(50, 50).unwrap(),
        ColorRgba::rgb(0, 0, 255)
    );

    // Redo restores red on top!
    proc.redo().unwrap();
    let frame_redo = renderer
        .render_project(proc.project(), None, &RenderOptions::default())
        .unwrap();
    assert_eq!(
        frame_redo.get_pixel(50, 50).unwrap(),
        ColorRgba::rgb(255, 0, 0)
    );
}

#[test]
fn test_order_14_failed_reorder_leaves_document_unmodified() {
    let mut project = Project::new_empty("p-ord14", "Failed Reorder", test_spec(100, 100));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));
    scene
        .nodes
        .push(rect_node("a", "A", 0.0, 0.0, 40.0, 40.0, ColorRgba::BLACK));
    scene
        .nodes
        .push(rect_node("b", "B", 0.0, 0.0, 40.0, 40.0, ColorRgba::BLACK));
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);
    let before_json = proc.project().to_json().unwrap();

    // Out-of-bounds sibling index
    let err1 = proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("a"),
        99,
        Some(None),
        None,
    ));
    assert!(matches!(err1, Err(OpError::IndexOutOfBounds { .. })));

    // Missing node ID
    let err2 = proc.apply(DocumentOp::reorder_node_in_scope(
        SceneId::new("s1"),
        NodeId::new("missing-node"),
        0,
        None,
        None,
    ));
    assert!(matches!(err2, Err(OpError::NodeNotFound(_))));

    assert_eq!(proc.project().to_json().unwrap(), before_json);
    assert_eq!(proc.undo_count(), 0);
    assert_eq!(proc.redo_count(), 0);
}

// ============================================================================
// Defect #3 — Font Asset Identity Synchronization (Tests 15..20)
// ============================================================================

#[test]
fn test_font_15_switch_between_two_project_fonts() {
    let mut project = Project::new_empty("p-font15", "Two Project Fonts", test_spec(400, 120));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));

    let text_node = SceneNode::new_text(
        "t1",
        "Heading",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size(Point2D::new(200.0, 60.0), Size2D::new(360.0, 80.0)),
        TextNode {
            text: "Kadra Font Switch".to_string(),
            font_family: "Noto Sans".to_string(),
            font_size: 32.0,
            font_weight: 400,
            color: ColorRgba::BLACK,
            alignment: TextAlignment::Left,
            letter_spacing: 0.0,
            line_height: 1.2,
            font_asset_id: Some(AssetId::new("asset-font-latin")),
        },
    );
    scene.add_node(text_node);
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);
    let mut renderer = SceneRenderer::new();
    {
        let fm_arc = renderer.font_manager();
        let mut fm = fm_arc.lock().unwrap();
        fm.load_font_data(Some("asset-font-latin"), NOTO_SANS_BYTES.to_vec())
            .unwrap();
        fm.load_font_data(Some("asset-font-arabic"), NOTO_ARABIC_BYTES.to_vec())
            .unwrap();
    }

    // Switch atomically to second project font asset
    let new_style = TextNode {
        text: "Kadra Font Switch".to_string(),
        font_family: "Noto Sans Arabic".to_string(),
        font_size: 32.0,
        font_weight: 400,
        color: ColorRgba::BLACK,
        alignment: TextAlignment::Left,
        letter_spacing: 0.0,
        line_height: 1.2,
        font_asset_id: Some(AssetId::new("asset-font-arabic")),
    };
    proc.apply(DocumentOp::UpdateTextStyle {
        scene_id: SceneId::new("s1"),
        node_id: NodeId::new("t1"),
        new_style,
        old_style: None,
    })
    .unwrap();

    let node = proc.project().find_node(&NodeId::new("t1")).unwrap().1;
    if let NodeKind::Text(ref t) = node.kind {
        assert_eq!(t.font_family, "Noto Sans Arabic");
        assert_eq!(t.font_asset_id, Some(AssetId::new("asset-font-arabic")));
    } else {
        panic!("expected text node");
    }

    let fm_arc = renderer.font_manager();
    let resolved = fm_arc.lock().unwrap().resolve_font(
        Some(&AssetId::new("asset-font-arabic")),
        "Noto Sans Arabic",
        400,
    );
    assert!(!resolved.asset_missing);
    assert_eq!(resolved.font_id.as_deref(), Some("asset-font-arabic"));
    assert_eq!(resolved.family, "Noto Sans Arabic");

    let frame = renderer
        .render_project(proc.project(), None, &RenderOptions::default())
        .unwrap();
    assert_eq!(frame.rendered_nodes_count, 1);
}

#[test]
fn test_font_16_switch_from_project_font_to_builtin_preserves_asset_store() {
    let dir = tempdir().unwrap();
    let pstore = ProjectStore::open(dir.path()).unwrap();

    let font_file = dir.path().join("ProjectLatin.ttf");
    std::fs::write(&font_file, NOTO_SANS_BYTES).unwrap();
    let imported = pstore
        .import_media_file(&font_file, Some("ProjectLatin.ttf"), None)
        .unwrap();

    let mut project = Project::new_empty("p-font16", "Proj to Builtin", test_spec(400, 120));
    project.assets.push(imported.entry.clone());
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));
    scene.add_node(SceneNode::new_text(
        "t1",
        "Text",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size(Point2D::new(200.0, 60.0), Size2D::new(300.0, 60.0)),
        TextNode {
            text: "Switch to builtin".to_string(),
            font_family: "Noto Sans".to_string(),
            font_asset_id: Some(imported.entry.id.clone()),
            ..Default::default()
        },
    ));
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);

    // Switch to builtin font -> font_asset_id explicitly cleared to None
    proc.apply(DocumentOp::UpdateTextStyle {
        scene_id: SceneId::new("s1"),
        node_id: NodeId::new("t1"),
        new_style: TextNode {
            text: "Switch to builtin".to_string(),
            font_family: "Noto Sans".to_string(),
            font_weight: 400,
            font_asset_id: None,
            ..Default::default()
        },
        old_style: None,
    })
    .unwrap();

    let node = proc.project().find_node(&NodeId::new("t1")).unwrap().1;
    if let NodeKind::Text(ref t) = node.kind {
        assert_eq!(t.font_family, "Noto Sans");
        assert!(t.font_asset_id.is_none());
    } else {
        panic!("expected text node");
    }

    // Asset MUST still exist in project.assets and AssetStore!
    assert!(proc
        .project()
        .assets
        .iter()
        .any(|a| a.id == imported.entry.id));
    assert!(pstore.get_stored_asset(imported.entry.id.as_str()).is_ok());
}

#[test]
fn test_font_17_switch_from_builtin_to_project_font() {
    let mut project = Project::new_empty("p-font17", "Builtin to Proj", test_spec(400, 120));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));
    scene.add_node(SceneNode::new_text(
        "t1",
        "Text",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size(Point2D::new(200.0, 60.0), Size2D::new(300.0, 60.0)),
        TextNode {
            text: "Builtin first".to_string(),
            font_family: "Noto Sans".to_string(),
            font_weight: 400,
            font_asset_id: None,
            ..Default::default()
        },
    ));
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);
    proc.apply(DocumentOp::UpdateTextStyle {
        scene_id: SceneId::new("s1"),
        node_id: NodeId::new("t1"),
        new_style: TextNode {
            text: "Builtin first".to_string(),
            font_family: "Noto Sans Arabic".to_string(),
            font_weight: 400,
            font_asset_id: Some(AssetId::new("asset-proj-1")),
            ..Default::default()
        },
        old_style: None,
    })
    .unwrap();

    let node = proc.project().find_node(&NodeId::new("t1")).unwrap().1;
    if let NodeKind::Text(ref t) = node.kind {
        assert_eq!(t.font_family, "Noto Sans Arabic");
        assert_eq!(t.font_asset_id, Some(AssetId::new("asset-proj-1")));
    } else {
        panic!("expected text node");
    }
}

#[test]
fn test_font_18_undo_redo_font_switch_restores_full_identity() {
    let mut project = Project::new_empty("p-font18", "Undo Font", test_spec(400, 120));
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));
    scene.add_node(SceneNode::new_text(
        "t1",
        "Text",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size(Point2D::new(200.0, 60.0), Size2D::new(300.0, 60.0)),
        TextNode {
            text: "Undo Identity".to_string(),
            font_family: "CustomBrand".to_string(),
            font_weight: 700,
            font_asset_id: Some(AssetId::new("asset-brand-bold")),
            ..Default::default()
        },
    ));
    project.scenes.push(scene);

    let mut proc = CommandProcessor::new(project);

    // One atomic change: project font -> builtin font
    proc.apply(DocumentOp::UpdateTextStyle {
        scene_id: SceneId::new("s1"),
        node_id: NodeId::new("t1"),
        new_style: TextNode {
            text: "Undo Identity".to_string(),
            font_family: "Noto Sans".to_string(),
            font_weight: 400,
            font_asset_id: None,
            ..Default::default()
        },
        old_style: None,
    })
    .unwrap();
    assert_eq!(proc.undo_count(), 1);

    // Undo restores exact family, weight, AND font_asset_id
    proc.undo().unwrap();
    if let NodeKind::Text(ref t) = proc.project().find_node(&NodeId::new("t1")).unwrap().1.kind {
        assert_eq!(t.font_family, "CustomBrand");
        assert_eq!(t.font_weight, 700);
        assert_eq!(t.font_asset_id, Some(AssetId::new("asset-brand-bold")));
    } else {
        panic!("expected text node");
    }

    // Redo restores builtin font with cleared font_asset_id
    proc.redo().unwrap();
    if let NodeKind::Text(ref t) = proc.project().find_node(&NodeId::new("t1")).unwrap().1.kind {
        assert_eq!(t.font_family, "Noto Sans");
        assert_eq!(t.font_weight, 400);
        assert!(t.font_asset_id.is_none());
    } else {
        panic!("expected text node");
    }
}

#[test]
fn test_font_19_serialize_and_reopen_project_restores_font() {
    let dir = tempdir().unwrap();
    let pstore = ProjectStore::open(dir.path()).unwrap();

    let font_file = dir.path().join("ArabicBrand.ttf");
    std::fs::write(&font_file, NOTO_ARABIC_BYTES).unwrap();
    let imported = pstore
        .import_media_file(&font_file, Some("ArabicBrand.ttf"), None)
        .unwrap();

    let mut project = Project::new_empty("p-font19", "Reopen Font", test_spec(400, 120));
    project.assets.push(imported.entry.clone());
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));
    scene.add_node(SceneNode::new_text(
        "t1",
        "Title",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size(Point2D::new(200.0, 60.0), Size2D::new(320.0, 80.0)),
        TextNode {
            text: "مرحبا Kadra".to_string(),
            font_family: "Noto Sans Arabic".to_string(),
            font_size: 30.0,
            font_weight: 400,
            font_asset_id: Some(imported.entry.id.clone()),
            ..Default::default()
        },
    ));
    project.scenes.push(scene);

    // Serialize -> Reopen into brand new Project and fresh SceneRenderer
    let saved_json = project.to_json().unwrap();
    let reopened = Project::from_json(&saved_json).unwrap();
    assert!(reopened.validate().is_ok());

    if let NodeKind::Text(ref t) = reopened.find_node(&NodeId::new("t1")).unwrap().1.kind {
        assert_eq!(t.font_asset_id, Some(imported.entry.id.clone()));
    } else {
        panic!("expected text node");
    }

    let mut fresh_renderer = SceneRenderer::new();
    let synced = fresh_renderer
        .sync_fonts(pstore.assets(), &reopened)
        .unwrap();
    assert_eq!(synced, 1);

    let fm_arc = fresh_renderer.font_manager();
    let resolved =
        fm_arc
            .lock()
            .unwrap()
            .resolve_font(Some(&imported.entry.id), "Noto Sans Arabic", 400);
    assert!(!resolved.asset_missing);
    assert_eq!(
        resolved.font_id.as_deref(),
        Some(imported.entry.id.as_str())
    );

    let frame = fresh_renderer
        .render_project(&reopened, None, &RenderOptions::default())
        .unwrap();
    assert_eq!(frame.rendered_nodes_count, 1);
}

#[test]
fn test_font_20_missing_font_asset_handled_gracefully() {
    let spec = test_spec(300, 100);
    let mut project = Project::new_empty("p-font20", "Missing Font", spec);
    let mut scene = Scene::new("s1", "Page 1", TimeMicros::from_seconds_f64(5.0));
    scene.add_node(SceneNode::new_text(
        "t1",
        "Orphan Font Text",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size(Point2D::new(150.0, 50.0), Size2D::new(0.0, 0.0)),
        TextNode {
            text: "Fallback Works".to_string(),
            font_family: "DeletedCustomFont".to_string(),
            font_size: 24.0,
            font_weight: 400,
            color: ColorRgba::BLACK,
            alignment: TextAlignment::Left,
            letter_spacing: 0.0,
            line_height: 1.2,
            font_asset_id: Some(AssetId::new("asset-deleted-999")),
        },
    ));
    project.scenes.push(scene);

    let mut fm = FontManager::new();
    let resolved = fm.resolve_font(
        Some(&AssetId::new("asset-deleted-999")),
        "DeletedCustomFont",
        400,
    );
    assert!(resolved.asset_missing);
    assert!(resolved.is_fallback);
    assert_eq!(resolved.family, "Noto Sans");

    // Bounds computation and hit-testing succeed cleanly with fallback font
    let bounds = compute_scene_node_bounds_with_fonts(
        &project.scenes[0],
        TimeMicros::ZERO,
        false,
        Some(&mut fm),
    );
    assert_eq!(bounds.len(), 1);
    assert!(bounds[0].aabb.width > 50.0);
    assert!(bounds[0].aabb.height >= 20.0);

    let hit = hit_test_with_fonts(
        &project.scenes[0],
        bounds[0].center,
        TimeMicros::ZERO,
        false,
        Some(&mut fm),
    );
    assert_eq!(hit.unwrap().node_id.as_str(), "t1");

    // Rendering succeeds cleanly without panic
    let mut renderer = SceneRenderer::new();
    let frame = renderer
        .render_project(&project, None, &RenderOptions::default())
        .unwrap();
    assert_eq!(frame.rendered_nodes_count, 1);
}

// ============================================================================
// Defect #4 — Continuous ShapeStyle & TextStyle Gesture Coalescing (Test 21)
// ============================================================================

#[test]
fn test_gesture_21_shape_and_text_style_continuous_gestures() {
    let project = Project::create_sample_design("p-gest21", "Style Gestures");
    let mut proc = CommandProcessor::new(project);
    let scene_id = SceneId::new("scene-page-1");
    let shape_id = NodeId::new("node-card-bg");
    let text_id = NodeId::new("node-title");

    // 1a. Cancelled shape style gesture leaves 0 Undo records and restores original value
    proc.begin_gesture("Cancelled Corner Radius").unwrap();
    for r in 1..=10 {
        let shape = ShapeNode {
            shape_type: ShapeType::RoundedRectangle {
                corner_radius: r as f64 * 2.0,
            },
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(243, 244, 246),
            },
            stroke: Some(ShapeStroke {
                color: ColorRgba::rgb(209, 213, 219),
                width: 2.0 + (r as f64) * 0.5,
            }),
        };
        proc.update_gesture(DocumentOp::UpdateShapeStyle {
            scene_id: scene_id.clone(),
            node_id: shape_id.clone(),
            new_shape: shape,
            old_shape: None,
        })
        .unwrap();
    }
    proc.cancel_gesture().unwrap();
    assert_eq!(proc.undo_count(), 0);
    if let NodeKind::Shape(ref s) = proc.project().find_node(&shape_id).unwrap().1.kind {
        assert_eq!(
            s.shape_type,
            ShapeType::RoundedRectangle {
                corner_radius: 32.0
            }
        );
    }

    proc.begin_gesture("Adjust Shape Style").unwrap();
    for r in 1..=15 {
        let shape = ShapeNode {
            shape_type: ShapeType::RoundedRectangle {
                corner_radius: r as f64 * 3.0,
            },
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(243, 244, 246),
            },
            stroke: Some(ShapeStroke {
                color: ColorRgba::rgb(209, 213, 219),
                width: 4.0,
            }),
        };
        proc.update_gesture(DocumentOp::UpdateShapeStyle {
            scene_id: scene_id.clone(),
            node_id: shape_id.clone(),
            new_shape: shape,
            old_shape: None,
        })
        .unwrap();
    }
    assert!(proc.commit_gesture().unwrap());
    assert_eq!(proc.undo_count(), 1);

    // 2. Continuous typography font size drag -> 1 Undo record
    proc.begin_gesture("Adjust Font Size").unwrap();
    for s in 30..=60 {
        let style = TextNode {
            text: "Design with Kadra".to_string(),
            font_family: "Inter".to_string(),
            font_size: s as f64,
            font_weight: 800,
            color: ColorRgba::rgb(17, 24, 39),
            alignment: TextAlignment::Center,
            letter_spacing: -0.5,
            line_height: 1.15,
            font_asset_id: None,
        };
        proc.update_gesture(DocumentOp::UpdateTextStyle {
            scene_id: scene_id.clone(),
            node_id: text_id.clone(),
            new_style: style,
            old_style: None,
        })
        .unwrap();
    }
    assert!(proc.commit_gesture().unwrap());
    assert_eq!(proc.undo_count(), 2);

    // Undo text size restores 56.0
    proc.undo().unwrap();
    if let NodeKind::Text(ref t) = proc.project().find_node(&text_id).unwrap().1.kind {
        assert_eq!(t.font_size, 56.0);
    }

    // Undo shape style restores corner_radius 32.0
    proc.undo().unwrap();
    if let NodeKind::Shape(ref s) = proc.project().find_node(&shape_id).unwrap().1.kind {
        assert_eq!(
            s.shape_type,
            ShapeType::RoundedRectangle {
                corner_radius: 32.0
            }
        );
    }
}
