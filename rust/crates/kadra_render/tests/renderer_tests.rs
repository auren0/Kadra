//! Comprehensive integration and unit test suite for `kadra_render` (Phase P4-01).

use kadra_doc::{
    Animatable, BlendMode, CanvasSpec, ColorRgba, GroupNode, NodeId, NodeKind, Point2D, Project,
    Scale2D, Scene, SceneNode, ShapeFill, ShapeNode, ShapeStroke, ShapeType, Size2D, TimeMicros,
    TimeRange, Track, TrackKind, Transform2D,
};
use kadra_render::{NullGpuBackend, RenderError, RenderOptions, SceneRenderer};

fn create_test_spec(width: u32, height: u32, bg: ColorRgba) -> CanvasSpec {
    CanvasSpec {
        width,
        height,
        background_color: bg,
        ..CanvasSpec::design_square_1080()
    }
}

// 1. Empty canvas
#[test]
fn test_1_empty_canvas() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(100, 100, ColorRgba::rgb(40, 50, 60));
    let scene = Scene::new("scene-1", "Empty Scene", TimeMicros::from_seconds_f64(5.0));

    let result = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("render should succeed");

    assert_eq!(result.width, 100);
    assert_eq!(result.height, 100);
    assert_eq!(result.rendered_nodes_count, 0);

    // Verify background color across sampling points
    for y in [0, 50, 99] {
        for x in [0, 50, 99] {
            let pixel = result.get_pixel(x, y).expect("pixel within bounds");
            assert_eq!(pixel, ColorRgba::rgba(40, 50, 60, 255));
        }
    }
}

// 2. Rectangle
#[test]
fn test_2_rectangle() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(200, 200, ColorRgba::WHITE);
    let mut scene = Scene::new("scene-1", "Rect Scene", TimeMicros::from_seconds_f64(5.0));

    // Red rectangle at (50, 50) of size 100x100
    let node = SceneNode::new_shape(
        "rect-1",
        "Red Box",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(50.0, 50.0), Size2D::new(100.0, 100.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(255, 0, 0),
            },
            stroke: None,
        },
    );
    scene.nodes.push(node);

    let result = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("render should succeed");

    assert_eq!(result.rendered_nodes_count, 1);

    // Center of rectangle should be pure Red
    let inside = result.get_pixel(100, 100).expect("pixel exists");
    assert_eq!(inside, ColorRgba::rgb(255, 0, 0));

    // Outside rectangle should remain pure White
    let outside = result.get_pixel(10, 10).expect("pixel exists");
    assert_eq!(outside, ColorRgba::WHITE);
}

// 3. Layer ordering
#[test]
fn test_3_layer_ordering() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(200, 200, ColorRgba::WHITE);
    let mut scene = Scene::new("scene-1", "Layers Scene", TimeMicros::from_seconds_f64(5.0));

    let time_range = TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0));

    // Lower layer: Blue rectangle (z_index = 0)
    let mut blue_node = SceneNode::new_shape(
        "blue-box",
        "Blue Box",
        time_range,
        Transform2D::from_pos_size_top_left(Point2D::new(50.0, 50.0), Size2D::new(100.0, 100.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(0, 0, 255),
            },
            stroke: None,
        },
    );
    blue_node.z_index = 0;

    // Upper layer: Yellow rectangle (z_index = 10) covering the same area
    let mut yellow_node = SceneNode::new_shape(
        "yellow-box",
        "Yellow Box",
        time_range,
        Transform2D::from_pos_size_top_left(Point2D::new(50.0, 50.0), Size2D::new(100.0, 100.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(255, 255, 0),
            },
            stroke: None,
        },
    );
    yellow_node.z_index = 10;

    // Add in reverse order into scene.nodes to prove z_index dictates painter's order
    scene.nodes.push(yellow_node);
    scene.nodes.push(blue_node);

    let result = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("render should succeed");

    // Overlapping center pixel must be Yellow because yellow_node has higher z_index
    let pixel = result.get_pixel(100, 100).expect("pixel exists");
    assert_eq!(pixel, ColorRgba::rgb(255, 255, 0));
}

// 4. Opacity & Alpha blending
#[test]
fn test_4_opacity() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(200, 200, ColorRgba::WHITE);
    let mut scene = Scene::new(
        "scene-1",
        "Opacity Scene",
        TimeMicros::from_seconds_f64(5.0),
    );

    let mut black_node = SceneNode::new_shape(
        "black-box",
        "50% Opacity Black Box",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(50.0, 50.0), Size2D::new(100.0, 100.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::BLACK,
            },
            stroke: None,
        },
    );
    black_node.opacity = Animatable::from_static(0.5);
    scene.nodes.push(black_node);

    let result = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("render should succeed");

    let blended = result.get_pixel(100, 100).expect("pixel exists");

    // Pure black at 50% over pure white blends to approximately (127..129, 127..129, 127..129, 255)
    assert!(
        (blended.r as i16 - 128).abs() <= 2,
        "Expected ~128 red, got {}",
        blended.r
    );
    assert!(
        (blended.g as i16 - 128).abs() <= 2,
        "Expected ~128 green, got {}",
        blended.g
    );
    assert!(
        (blended.b as i16 - 128).abs() <= 2,
        "Expected ~128 blue, got {}",
        blended.b
    );
    assert_eq!(blended.a, 255);
}

// 5. Scale (positive and negative)
#[test]
fn test_5_scale() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(200, 200, ColorRgba::WHITE);
    let mut scene = Scene::new("scene-1", "Scale Scene", TimeMicros::from_seconds_f64(5.0));

    // Base size 40x40 at anchor center (100, 100), scaled 2x -> 80x80 (bounds [60, 140])
    let mut node = SceneNode::new_shape(
        "scaled-box",
        "Scaled Box",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size(Point2D::new(100.0, 100.0), Size2D::new(40.0, 40.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(0, 255, 0),
            },
            stroke: None,
        },
    );
    node.transform.scale = Animatable::from_static(Scale2D::new(2.0, 2.0));
    scene.nodes.push(node);

    let result = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("render should succeed");

    // Center (100, 100) must be Green
    assert_eq!(
        result.get_pixel(100, 100).unwrap(),
        ColorRgba::rgb(0, 255, 0)
    );
    // Point at (70, 70) within 2x scale bounds must be Green
    assert_eq!(result.get_pixel(70, 70).unwrap(), ColorRgba::rgb(0, 255, 0));
    // Point at (50, 50) outside 2x scale bounds must remain White
    assert_eq!(result.get_pixel(50, 50).unwrap(), ColorRgba::WHITE);
}

// 6. Rotation
#[test]
fn test_6_rotation() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(200, 200, ColorRgba::WHITE);
    let mut scene = Scene::new(
        "scene-1",
        "Rotation Scene",
        TimeMicros::from_seconds_f64(5.0),
    );

    // Square 60x60 centered at (100, 100) rotated 45 degrees
    let mut node = SceneNode::new_shape(
        "diamond",
        "Rotated Diamond",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size(Point2D::new(100.0, 100.0), Size2D::new(60.0, 60.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(255, 0, 255),
            },
            stroke: None,
        },
    );
    node.transform.rotation_deg = Animatable::from_static(45.0);
    scene.nodes.push(node);

    let result = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("render should succeed");

    // Center is magenta
    assert_eq!(
        result.get_pixel(100, 100).unwrap(),
        ColorRgba::rgb(255, 0, 255)
    );
    // At 45 deg, tip extends to distance ~42 px: (100, 135) should be magenta
    assert_eq!(
        result.get_pixel(100, 135).unwrap(),
        ColorRgba::rgb(255, 0, 255)
    );
    // Corner of original unrotated square (75, 75) is outside the diamond, remains white
    assert_eq!(result.get_pixel(75, 75).unwrap(), ColorRgba::WHITE);
}

// 7. Position and anchor
#[test]
fn test_7_position_and_anchor() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(200, 200, ColorRgba::WHITE);
    let mut scene = Scene::new("scene-1", "Anchor Scene", TimeMicros::from_seconds_f64(5.0));

    // Top-left anchor: position (100, 100), size (50, 50) -> bounds [100, 150]
    let node = SceneNode::new_shape(
        "anchored",
        "Top-left anchored",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(100.0, 100.0), Size2D::new(50.0, 50.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(10, 20, 30),
            },
            stroke: None,
        },
    );
    scene.nodes.push(node);

    let result = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("render should succeed");

    // Inside bounds (125, 125) must be shape color
    assert_eq!(
        result.get_pixel(125, 125).unwrap(),
        ColorRgba::rgb(10, 20, 30)
    );
    // Negative direction (80, 80) must remain white
    assert_eq!(result.get_pixel(80, 80).unwrap(), ColorRgba::WHITE);
}

// 8. Nested groups
#[test]
fn test_8_nested_groups() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(200, 200, ColorRgba::WHITE);
    let mut scene = Scene::new("scene-1", "Group Scene", TimeMicros::from_seconds_f64(5.0));

    let time_range = TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0));

    // Parent group positioned at (50, 50) with 50% opacity
    let group = SceneNode {
        id: NodeId::new("group-1"),
        name: "Main Group".to_string(),
        time_range,
        track_id: None,
        parent_id: None,
        transform: Transform2D {
            position: Animatable::from_static(Point2D::new(50.0, 50.0)),
            size: Size2D::ZERO,
            scale: Animatable::from_static(Scale2D::ONE),
            rotation_deg: Animatable::from_static(0.0),
            anchor: Point2D::ZERO,
        },
        opacity: Animatable::from_static(0.5),
        blend_mode: BlendMode::Normal,
        is_visible: true,
        is_locked: false,
        z_index: 0,
        kind: NodeKind::Group(GroupNode {
            children_ids: vec![NodeId::new("child-1")],
        }),
    };

    // Child node inside group at local position (20, 20) with size 40x40
    let mut child = SceneNode::new_shape(
        "child-1",
        "Grouped Rect",
        time_range,
        Transform2D::from_pos_size_top_left(Point2D::new(20.0, 20.0), Size2D::new(40.0, 40.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(200, 0, 0),
            },
            stroke: None,
        },
    );
    child.parent_id = Some(NodeId::new("group-1"));

    scene.nodes.push(group);
    scene.nodes.push(child);

    let result = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("render should succeed");

    // World position of child: 50 + 20 = 70. Center at (90, 90).
    // Child has 100% red, parent has 50% opacity, so red blends with white:
    let pixel = result.get_pixel(90, 90).expect("pixel exists");
    assert!(pixel.r > 200, "Red channel blended with white background");
    assert!(pixel.g > 100, "Green channel blended from white");
    assert!(pixel.b > 100, "Blue channel blended from white");

    // Outside world bounds (30, 30) should remain pure white
    assert_eq!(result.get_pixel(30, 30).unwrap(), ColorRgba::WHITE);
}

// 9. Hidden elements (is_visible, track visibility, time range)
#[test]
fn test_9_hidden_elements() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(200, 200, ColorRgba::WHITE);
    let mut scene = Scene::new(
        "scene-1",
        "Hidden Scene",
        TimeMicros::from_seconds_f64(10.0),
    );

    // Hidden track
    let mut track = Track::new("track-hidden", "Muted Track", TrackKind::VisualOverlay, 0);
    track.is_visible = false;
    scene.tracks.push(track);

    // 1. Node on hidden track
    let mut node_on_hidden_track = SceneNode::new_shape(
        "node-track",
        "Track Hidden",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(10.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(10.0, 10.0), Size2D::new(40.0, 40.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::BLACK,
            },
            stroke: None,
        },
    );
    node_on_hidden_track.track_id = Some(kadra_doc::TrackId::new("track-hidden"));

    // 2. Node with is_visible = false
    let mut invisible_node = SceneNode::new_shape(
        "node-invis",
        "Directly Invisible",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(10.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(60.0, 10.0), Size2D::new(40.0, 40.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::BLACK,
            },
            stroke: None,
        },
    );
    invisible_node.is_visible = false;

    // 3. Node active only in time [5.0s .. 10.0s]
    let future_node = SceneNode::new_shape(
        "node-future",
        "Future Node",
        TimeRange::new(
            TimeMicros::from_seconds_f64(5.0),
            TimeMicros::from_seconds_f64(5.0),
        ),
        Transform2D::from_pos_size_top_left(Point2D::new(110.0, 10.0), Size2D::new(40.0, 40.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::BLACK,
            },
            stroke: None,
        },
    );

    scene.nodes.push(node_on_hidden_track);
    scene.nodes.push(invisible_node);
    scene.nodes.push(future_node);

    // Render at t = 1.0s
    let result = renderer
        .render_scene(
            &scene,
            &spec,
            &RenderOptions::at_time(TimeMicros::from_seconds_f64(1.0)),
        )
        .expect("render succeeds");

    assert_eq!(result.rendered_nodes_count, 0);

    // Canvas must remain entirely white
    for y in (0..200).step_by(20) {
        for x in (0..200).step_by(20) {
            assert_eq!(result.get_pixel(x, y).unwrap(), ColorRgba::WHITE);
        }
    }
}

// 10. Determinism (multiple identical renders produce bitwise identical output)
#[test]
fn test_10_determinism() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(128, 128, ColorRgba::rgb(20, 20, 20));
    let mut scene = Scene::new(
        "scene-1",
        "Complex Scene",
        TimeMicros::from_seconds_f64(5.0),
    );

    for i in 0..10 {
        let node = SceneNode::new_shape(
            format!("node-{i}"),
            format!("Shape {i}"),
            TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
            Transform2D::from_pos_size(
                Point2D::new(20.0 + (i as f64) * 8.0, 20.0 + (i as f64) * 8.0),
                Size2D::new(30.0, 30.0),
            ),
            ShapeNode {
                shape_type: if i % 2 == 0 {
                    ShapeType::Rectangle
                } else {
                    ShapeType::Ellipse
                },
                fill: ShapeFill::Solid {
                    color: ColorRgba::rgb((i * 25) as u8, 120, (255 - i * 20) as u8),
                },
                stroke: Some(ShapeStroke {
                    color: ColorRgba::WHITE,
                    width: 1.5,
                }),
            },
        );
        scene.nodes.push(node);
    }

    let run_1 = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("render 1 succeeds");
    let run_2 = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("render 2 succeeds");

    assert_eq!(
        run_1.data, run_2.data,
        "Pixel buffers must be bit-for-bit identical"
    );
}

// 11. Invalid dimensions
#[test]
fn test_11_invalid_dimensions() {
    let mut renderer = SceneRenderer::new();
    let scene = Scene::new("scene-1", "Test", TimeMicros::from_seconds_f64(1.0));

    // Zero width
    let spec_zero_w = CanvasSpec {
        width: 0,
        height: 100,
        ..CanvasSpec::design_square_1080()
    };
    let err_w = renderer.render_scene(&scene, &spec_zero_w, &RenderOptions::default());
    assert!(matches!(
        err_w,
        Err(RenderError::InvalidDimensions {
            width: 0,
            height: 100
        })
    ));

    // Viewport override zero height
    let spec_valid = create_test_spec(100, 100, ColorRgba::WHITE);
    let options_zero = RenderOptions {
        viewport_size: Some(Size2D::new(100.0, 0.0)),
        ..Default::default()
    };
    let err_vp = renderer.render_scene(&scene, &spec_valid, &options_zero);
    assert!(matches!(err_vp, Err(RenderError::InvalidDimensions { .. })));
}

// 12. Invalid coordinates (NaN and Infinity protection)
#[test]
fn test_12_invalid_coordinates() {
    let mut renderer = SceneRenderer::new();
    let spec = create_test_spec(100, 100, ColorRgba::WHITE);
    let mut scene = Scene::new("scene-1", "Test", TimeMicros::from_seconds_f64(1.0));

    let mut nan_node = SceneNode::new_shape(
        "nan-node",
        "NaN Position",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(1.0)),
        Transform2D::from_pos_size(Point2D::new(f64::NAN, 50.0), Size2D::new(10.0, 10.0)),
        ShapeNode::default(),
    );
    nan_node.transform.position = Animatable::from_static(Point2D::new(f64::NAN, 50.0));
    scene.nodes.push(nan_node);

    let err = renderer.render_scene(&scene, &spec, &RenderOptions::default());
    assert!(matches!(err, Err(RenderError::NonFiniteTransform { .. })));
}

// 13. Multiple scenes in project
#[test]
fn test_13_multiple_scenes() {
    let mut renderer = SceneRenderer::new();
    let spec = CanvasSpec::design_square_1080();
    let mut project = Project::new_empty("proj-multi", "Multi Scene Project", spec);

    let mut scene_red = Scene::new("scene-red", "Red Page", TimeMicros::from_seconds_f64(5.0));
    scene_red.nodes.push(SceneNode::new_shape(
        "fill-red",
        "Red Fill",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::ZERO, Size2D::new(100.0, 100.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(255, 0, 0),
            },
            stroke: None,
        },
    ));

    let mut scene_blue = Scene::new("scene-blue", "Blue Page", TimeMicros::from_seconds_f64(5.0));
    scene_blue.nodes.push(SceneNode::new_shape(
        "fill-blue",
        "Blue Fill",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::ZERO, Size2D::new(100.0, 100.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(0, 0, 255),
            },
            stroke: None,
        },
    ));

    project.scenes.push(scene_red);
    project.scenes.push(scene_blue);

    let options = RenderOptions::thumbnail(100.0, 100.0);

    // Render Scene Red explicitly
    let res_red = renderer
        .render_project(
            &project,
            Some(&kadra_doc::SceneId::new("scene-red")),
            &options,
        )
        .expect("render red succeeds");
    assert_eq!(
        res_red.get_pixel(50, 50).unwrap(),
        ColorRgba::rgb(255, 0, 0)
    );

    // Render Scene Blue explicitly
    let res_blue = renderer
        .render_project(
            &project,
            Some(&kadra_doc::SceneId::new("scene-blue")),
            &options,
        )
        .expect("render blue succeeds");
    assert_eq!(
        res_blue.get_pixel(50, 50).unwrap(),
        ColorRgba::rgb(0, 0, 255)
    );
}

// 14. Project immutability
#[test]
fn test_14_project_immutability() {
    let mut renderer = SceneRenderer::new();
    let spec = CanvasSpec::design_square_1080();
    let mut project = Project::new_empty("proj-mut", "Immutability Test", spec);

    let scene = Scene::new("scene-1", "Page 1", TimeMicros::from_seconds_f64(5.0));
    project.scenes.push(scene);

    let before_json = serde_json::to_string(&project).expect("serialize before");

    // Perform multiple renders
    let _ = renderer.render_project(&project, None, &RenderOptions::default());
    let _ = renderer.render_project(&project, None, &RenderOptions::thumbnail(50.0, 50.0));

    let after_json = serde_json::to_string(&project).expect("serialize after");

    assert_eq!(
        before_json, after_json,
        "Project JSON must be identical before and after render"
    );
}

// 15. Correct error handling
#[test]
fn test_15_error_handling() {
    let mut renderer = SceneRenderer::new();
    let spec = CanvasSpec::design_square_1080();

    // 1. Empty project
    let empty_project = Project::new_empty("p-empty", "Empty", spec.clone());
    let res_empty = renderer.render_project(&empty_project, None, &RenderOptions::default());
    assert!(matches!(res_empty, Err(RenderError::ProjectEmpty)));

    // 2. Non-existent scene id
    let mut proj_with_scene = Project::new_empty("p-one", "One", spec);
    proj_with_scene.scenes.push(Scene::new(
        "scene-existing",
        "Existing",
        TimeMicros::from_seconds_f64(1.0),
    ));
    let res_not_found = renderer.render_project(
        &proj_with_scene,
        Some(&kadra_doc::SceneId::new("does-not-exist")),
        &RenderOptions::default(),
    );
    assert!(matches!(res_not_found, Err(RenderError::SceneNotFound(_))));
}

// Extra: GPU backend abstraction switching
#[test]
fn test_gpu_backend_abstraction() {
    let mut gpu_renderer = SceneRenderer::with_backend(Box::new(NullGpuBackend::new()));
    assert!(gpu_renderer.backend().is_gpu());
    assert_eq!(gpu_renderer.backend().name(), "headless-gpu-stub");

    let spec = create_test_spec(100, 100, ColorRgba::rgb(10, 20, 30));
    let scene = Scene::new("s-gpu", "GPU Test Scene", TimeMicros::from_seconds_f64(1.0));

    let result = gpu_renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("gpu render succeeds");

    assert_eq!(result.width, 100);
    assert_eq!(result.height, 100);
}

// ----------------------------------------------------------------------------
// Phase P4-03 Hit-Testing Test Suite
// ----------------------------------------------------------------------------

// 1. Hit-test прямоугольника
#[test]
fn test_hit_test_1_rectangle() {
    let mut scene = Scene::new("s1", "Scene 1", TimeMicros::from_seconds_f64(5.0));
    let time = TimeMicros::ZERO;

    let node = SceneNode::new_shape(
        "rect-1",
        "Target Box",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(100.0, 100.0), Size2D::new(200.0, 150.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(255, 0, 0),
            },
            stroke: None,
        },
    );
    scene.nodes.push(node);

    // Hit inside
    let hit = kadra_render::hit_test(&scene, Point2D::new(150.0, 150.0), time, false);
    assert!(hit.is_some());
    let res = hit.unwrap();
    assert_eq!(res.node_id.as_str(), "rect-1");
    assert_eq!(res.local_point, Point2D::new(50.0, 50.0));
    assert_eq!(res.world_bounds.x, 100.0);
    assert_eq!(res.world_bounds.y, 100.0);
    assert_eq!(res.world_bounds.width, 200.0);
    assert_eq!(res.world_bounds.height, 150.0);

    // Hit outside
    let miss1 = kadra_render::hit_test(&scene, Point2D::new(50.0, 50.0), time, false);
    assert!(miss1.is_none());

    let miss2 = kadra_render::hit_test(&scene, Point2D::new(350.0, 300.0), time, false);
    assert!(miss2.is_none());
}

// 2. Hit-test повёрнутого объекта
#[test]
fn test_hit_test_2_rotated_object() {
    let mut scene = Scene::new("s2", "Scene 2", TimeMicros::from_seconds_f64(5.0));
    let time = TimeMicros::ZERO;

    // Square 100x100 at center (200, 200), anchor (0.5, 0.5), rotated 45 degrees
    let transform = Transform2D {
        position: Animatable::Static {
            value: Point2D::new(200.0, 200.0),
        },
        size: Size2D::new(100.0, 100.0),
        anchor: Point2D::new(0.5, 0.5),
        rotation_deg: Animatable::Static { value: 45.0 },
        ..Default::default()
    };

    let node = SceneNode::new_shape(
        "rotated-box",
        "Rotated Box",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        transform,
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(0, 255, 0),
            },
            stroke: None,
        },
    );
    scene.nodes.push(node);

    // Center point should hit
    let hit_center = kadra_render::hit_test(&scene, Point2D::new(200.0, 200.0), time, false);
    assert!(hit_center.is_some());
    assert_eq!(hit_center.unwrap().node_id.as_str(), "rotated-box");

    // Diamond top tip (around y = 200 - 100 * sqrt(2)/2 ~= 129.3)
    let hit_tip = kadra_render::hit_test(&scene, Point2D::new(200.0, 135.0), time, false);
    assert!(hit_tip.is_some());

    // Corner of the axis-aligned bounding box (e.g. 140, 140) should MISS the diamond!
    // A naive AABB hit-test would incorrectly match this point.
    let miss_corner = kadra_render::hit_test(&scene, Point2D::new(140.0, 140.0), time, false);
    assert!(miss_corner.is_none());
}

// 3. Hit-test вложенной группы
#[test]
fn test_hit_test_3_nested_group() {
    let mut scene = Scene::new("s3", "Scene 3", TimeMicros::from_seconds_f64(5.0));
    let time = TimeMicros::ZERO;

    // Parent group at (100, 100) scaled 2x
    let group_transform = Transform2D {
        position: Animatable::Static {
            value: Point2D::new(100.0, 100.0),
        },
        scale: Animatable::Static {
            value: Scale2D::new(2.0, 2.0),
        },
        anchor: Point2D::ZERO,
        size: Size2D::ZERO,
        ..Default::default()
    };

    let group_node = SceneNode {
        id: NodeId::new("group-1"),
        name: "Group 1".to_string(),
        time_range: TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        transform: group_transform,
        kind: NodeKind::Group(GroupNode {
            children_ids: vec![kadra_doc::NodeId::new("child-rect")],
        }),
        is_visible: true,
        is_locked: false,
        opacity: Animatable::Static { value: 1.0 },
        blend_mode: BlendMode::Normal,
        parent_id: None,
        track_id: None,
        z_index: 0,
    };
    scene.nodes.push(group_node);

    // Child rectangle inside group at local (10, 10) with size 50x50
    let mut child = SceneNode::new_shape(
        "child-rect",
        "Child Box",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(10.0, 10.0), Size2D::new(50.0, 50.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(0, 0, 255),
            },
            stroke: None,
        },
    );
    child.parent_id = Some(kadra_doc::NodeId::new("group-1"));
    scene.nodes.push(child);

    // In world coordinates: group position (100, 100) + scale 2x * child (10, 10) = (120, 120).
    // Child size 50x50 * 2x = 100x100 -> extends to (220, 220).
    // Test inside world child at (150, 150):
    let hit = kadra_render::hit_test(&scene, Point2D::new(150.0, 150.0), time, false);
    assert!(hit.is_some());
    assert_eq!(hit.unwrap().node_id.as_str(), "child-rect");

    // Outside child (e.g. 110, 110 which is inside group origin but outside child):
    let miss = kadra_render::hit_test(&scene, Point2D::new(110.0, 110.0), time, false);
    assert!(miss.is_none());
}

// 4. Hit-test перекрывающихся слоёв
#[test]
fn test_hit_test_4_overlapping_layers() {
    let mut scene = Scene::new("s4", "Scene 4", TimeMicros::from_seconds_f64(5.0));
    let time = TimeMicros::ZERO;

    // Bottom node: z_index = 0 at (50, 50), 100x100
    let mut bottom = SceneNode::new_shape(
        "bottom-node",
        "Bottom",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(50.0, 50.0), Size2D::new(100.0, 100.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(100, 100, 100),
            },
            stroke: None,
        },
    );
    bottom.z_index = 0;
    scene.nodes.push(bottom);

    // Top node: z_index = 10 at (80, 80), 100x100
    let mut top = SceneNode::new_shape(
        "top-node",
        "Top",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(80.0, 80.0), Size2D::new(100.0, 100.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(200, 200, 200),
            },
            stroke: None,
        },
    );
    top.z_index = 10;
    scene.nodes.push(top);

    // Overlapping point (90, 90) should select TOP node
    let hit_overlap = kadra_render::hit_test(&scene, Point2D::new(90.0, 90.0), time, false);
    assert!(hit_overlap.is_some());
    assert_eq!(hit_overlap.unwrap().node_id.as_str(), "top-node");

    // Point (60, 60) is only on bottom node
    let hit_bottom_only = kadra_render::hit_test(&scene, Point2D::new(60.0, 60.0), time, false);
    assert!(hit_bottom_only.is_some());
    assert_eq!(hit_bottom_only.unwrap().node_id.as_str(), "bottom-node");
}

// 5. Hit-test скрытого объекта
#[test]
fn test_hit_test_5_hidden_object() {
    let mut scene = Scene::new("s5", "Scene 5", TimeMicros::from_seconds_f64(5.0));
    let time = TimeMicros::ZERO;

    let mut hidden = SceneNode::new_shape(
        "hidden-node",
        "Hidden",
        TimeRange::new(TimeMicros::ZERO, TimeMicros::from_seconds_f64(5.0)),
        Transform2D::from_pos_size_top_left(Point2D::new(50.0, 50.0), Size2D::new(100.0, 100.0)),
        ShapeNode {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::Solid {
                color: ColorRgba::rgb(255, 0, 0),
            },
            stroke: None,
        },
    );
    hidden.is_visible = false;
    scene.nodes.push(hidden);

    // Without include_invisible -> None
    let miss = kadra_render::hit_test(&scene, Point2D::new(75.0, 75.0), time, false);
    assert!(miss.is_none());

    // With include_invisible -> Some
    let hit = kadra_render::hit_test(&scene, Point2D::new(75.0, 75.0), time, true);
    assert!(hit.is_some());
    assert_eq!(hit.unwrap().node_id.as_str(), "hidden-node");
}
