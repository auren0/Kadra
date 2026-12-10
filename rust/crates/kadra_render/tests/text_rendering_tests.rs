//! Comprehensive integration and unit test suite for P4-04 Deterministic Text Shaping & Font Asset Sync.
#![allow(clippy::chunks_exact_to_as_chunks)]

use kadra_doc::anim::Animatable;
use kadra_doc::asset::AssetKind;
use kadra_doc::node::{SceneNode, TextAlignment, TextNode};
use kadra_doc::project::Project;
use kadra_doc::scene::Scene;
use kadra_doc::spec::{CanvasSpec, ColorRgba};
use kadra_doc::time::{TimeMicros, TimeRange};
use kadra_doc::transform::{Point2D, Size2D, Transform2D};
use kadra_render::hit_test::{compute_scene_node_bounds, hit_test};
use kadra_render::text::{FontManager, TextError, TextShaper, TextShapingParams};
use kadra_render::{RenderOptions, SceneRenderer};
use kadra_storage::ProjectStore;
use tempfile::tempdir;

static TEST_FONT_BYTES: &[u8] = include_bytes!("../assets/fonts/NotoSans.ttf");
static TEST_ARABIC_FONT_BYTES: &[u8] = include_bytes!("../assets/fonts/NotoSansArabic.ttf");

#[test]
fn test_1_latin_text_shaping() {
    let mut fm = FontManager::new();
    let params = TextShapingParams {
        text: "Hello World",
        font_family: "Noto Sans",
        font_size: 24.0,
        font_weight: 400,
        ..Default::default()
    };

    let shaped = TextShaper::shape(fm.font_system_mut(), &params).expect("Shaping failed");
    assert_eq!(shaped.lines.len(), 1);
    assert_eq!(shaped.glyph_count, 11);
    assert!(shaped.bounds.width > 50.0);
    assert!(shaped.bounds.height > 10.0);
    assert!(!shaped.has_missing_glyphs);
}

#[test]
fn test_2_cyrillic_text_shaping() {
    let mut fm = FontManager::new();
    let params = TextShapingParams {
        text: "Привет, мир!",
        font_family: "Noto Sans",
        font_size: 28.0,
        font_weight: 400,
        ..Default::default()
    };

    let shaped = TextShaper::shape(fm.font_system_mut(), &params).expect("Cyrillic shaping failed");
    assert_eq!(shaped.lines.len(), 1);
    assert_eq!(shaped.glyph_count, 12);
    assert!(shaped.bounds.width > 50.0);
    assert!(!shaped.has_missing_glyphs);
}

#[test]
fn test_3_mixed_unicode_shaping() {
    let mut fm = FontManager::new();
    let params = TextShapingParams {
        text: "Kadra Кадра 2026: Design!",
        font_family: "Noto Sans",
        font_size: 20.0,
        ..Default::default()
    };

    let shaped = TextShaper::shape(fm.font_system_mut(), &params).expect("Mixed unicode failed");
    assert_eq!(shaped.lines.len(), 1);
    assert!(shaped.glyph_count >= 20);
    assert!(shaped.bounds.width > 100.0);
    assert!(!shaped.has_missing_glyphs);
}

#[test]
fn test_4_diacritics_shaping() {
    let mut fm = FontManager::new();
    let params = TextShapingParams {
        text: "café voilà naïve façade español über",
        font_family: "Noto Sans",
        font_size: 22.0,
        ..Default::default()
    };

    let shaped =
        TextShaper::shape(fm.font_system_mut(), &params).expect("Diacritics shaping failed");
    assert_eq!(shaped.lines.len(), 1);
    assert!(shaped.glyph_count >= 25);
    assert!(shaped.bounds.width > 150.0);
    assert!(!shaped.has_missing_glyphs);
}

#[test]
fn test_5_ligatures_shaping() {
    let mut fm = FontManager::new();
    let params = TextShapingParams {
        text: "office offline difficult flat",
        font_family: "Noto Sans",
        font_size: 24.0,
        ..Default::default()
    };

    let shaped =
        TextShaper::shape(fm.font_system_mut(), &params).expect("Ligatures shaping failed");
    assert_eq!(shaped.lines.len(), 1);
    assert!(shaped.glyph_count > 0);
    assert!(shaped.bounds.width > 100.0);
}

#[test]
fn test_6_kerning_metrics() {
    let mut fm = FontManager::new();
    // AV has standard kerning reduction in Noto Sans compared to letters with space
    let params_kerned = TextShapingParams {
        text: "AV",
        font_family: "Noto Sans",
        font_size: 40.0,
        ..Default::default()
    };
    let shaped_kerned = TextShaper::shape(fm.font_system_mut(), &params_kerned).unwrap();

    let params_a = TextShapingParams {
        text: "A",
        font_family: "Noto Sans",
        font_size: 40.0,
        ..Default::default()
    };
    let shaped_a = TextShaper::shape(fm.font_system_mut(), &params_a).unwrap();

    let params_v = TextShapingParams {
        text: "V",
        font_family: "Noto Sans",
        font_size: 40.0,
        ..Default::default()
    };
    let shaped_v = TextShaper::shape(fm.font_system_mut(), &params_v).unwrap();

    // Sum of individual widths should be >= kerned combined width
    let unkerned_sum = shaped_a.bounds.width + shaped_v.bounds.width;
    assert!(
        shaped_kerned.bounds.width <= unkerned_sum + 2.0,
        "Kerned width {} should be <= unkerned sum {}",
        shaped_kerned.bounds.width,
        unkerned_sum
    );
}

#[test]
fn test_7_word_wrapping() {
    let mut fm = FontManager::new();
    let params = TextShapingParams {
        text: "The quick brown fox jumps over the lazy dog and runs away into the forest.",
        font_family: "Noto Sans",
        font_size: 20.0,
        box_width: Some(150.0), // Force multiple lines
        ..Default::default()
    };

    let shaped = TextShaper::shape(fm.font_system_mut(), &params).expect("Wrapping failed");
    assert!(
        shaped.lines.len() >= 3,
        "Expected at least 3 wrapped lines, got {}",
        shaped.lines.len()
    );
    for line in &shaped.lines {
        // Line width should not drastically exceed box width
        if let Some(last_glyph) = line.glyphs.last() {
            assert!(last_glyph.x + last_glyph.width <= 250.0);
        }
    }
}

#[test]
fn test_8_text_alignment() {
    let mut fm = FontManager::new();
    let text = "Line One\nCentered";
    let box_width = Some(300.0);

    let params_left = TextShapingParams {
        text,
        alignment: TextAlignment::Left,
        box_width,
        font_size: 20.0,
        ..Default::default()
    };
    let shaped_left = TextShaper::shape(fm.font_system_mut(), &params_left).unwrap();

    let params_center = TextShapingParams {
        text,
        alignment: TextAlignment::Center,
        box_width,
        font_size: 20.0,
        ..Default::default()
    };
    let shaped_center = TextShaper::shape(fm.font_system_mut(), &params_center).unwrap();

    let params_right = TextShapingParams {
        text,
        alignment: TextAlignment::Right,
        box_width,
        font_size: 20.0,
        ..Default::default()
    };
    let shaped_right = TextShaper::shape(fm.font_system_mut(), &params_right).unwrap();

    // The first glyph of line 2 in centered and right alignment should have x > left alignment
    let left_x = shaped_left.lines[1].glyphs[0].x;
    let center_x = shaped_center.lines[1].glyphs[0].x;
    let right_x = shaped_right.lines[1].glyphs[0].x;

    assert!(
        center_x > left_x,
        "Center x {center_x} should be > Left x {left_x}"
    );
    assert!(
        right_x > center_x,
        "Right x {right_x} should be > Center x {center_x}"
    );
}

#[test]
fn test_9_line_height() {
    let mut fm = FontManager::new();
    let text = "Line 1\nLine 2";

    let params_normal = TextShapingParams {
        text,
        font_size: 20.0,
        line_height: 1.0,
        ..Default::default()
    };
    let shaped_normal = TextShaper::shape(fm.font_system_mut(), &params_normal).unwrap();

    let params_double = TextShapingParams {
        text,
        font_size: 20.0,
        line_height: 2.5,
        ..Default::default()
    };
    let shaped_double = TextShaper::shape(fm.font_system_mut(), &params_double).unwrap();

    let dist_normal = shaped_normal.lines[1].line_y - shaped_normal.lines[0].line_y;
    let dist_double = shaped_double.lines[1].line_y - shaped_double.lines[0].line_y;

    assert!(
        dist_double > dist_normal * 1.8,
        "Double line height {dist_double} should be much greater than normal {dist_normal}"
    );
}

#[test]
fn test_10_bidi_text_shaping() {
    let mut fm = FontManager::new();
    let params = TextShapingParams {
        text: "مرحبا بك في Kadra 2026",
        font_family: "Noto Sans Arabic",
        font_size: 24.0,
        ..Default::default()
    };

    let shaped = TextShaper::shape(fm.font_system_mut(), &params).expect("Bidi shaping failed");
    assert!(
        shaped.is_rtl,
        "Expected RTL layout detection for Arabic text"
    );
    assert!(shaped.glyph_count > 0);
    assert!(shaped.bounds.width > 50.0);
}

#[test]
fn test_11_empty_string() {
    let mut fm = FontManager::new();
    let params = TextShapingParams {
        text: "",
        ..Default::default()
    };

    let shaped =
        TextShaper::shape(fm.font_system_mut(), &params).expect("Empty string should succeed");
    assert_eq!(shaped.glyph_count, 0);
    assert_eq!(shaped.lines.len(), 0);
    assert_eq!(shaped.bounds.width, 0.0);
    assert_eq!(shaped.bounds.height, 0.0);
}

#[test]
fn test_12_long_string_multiline() {
    let mut fm = FontManager::new();
    let long_text = "Kadra ".repeat(100);
    let params = TextShapingParams {
        text: &long_text,
        font_size: 16.0,
        box_width: Some(300.0),
        ..Default::default()
    };

    let shaped =
        TextShaper::shape(fm.font_system_mut(), &params).expect("Long string should shape");
    assert!(shaped.lines.len() >= 10);
    assert!(shaped.glyph_count >= 500);
    assert!(shaped.bounds.height > 100.0);
}

#[test]
fn test_13_missing_glyph_handling() {
    let mut fm = FontManager::new();
    // Private use area character which does not exist in Noto Sans
    let params = TextShapingParams {
        text: "\u{E000}",
        font_family: "Noto Sans",
        font_size: 20.0,
        ..Default::default()
    };

    let shaped =
        TextShaper::shape(fm.font_system_mut(), &params).expect("Shaping should not panic");
    assert!(
        shaped.has_missing_glyphs || shaped.glyph_count > 0,
        "Missing glyph handled cleanly without crashing"
    );
}

#[test]
fn test_14_missing_font_fallback() {
    let mut fm = FontManager::new();
    let params = TextShapingParams {
        text: "Testing Fallback",
        font_family: "NonExistentFontFamilyXYZ123",
        font_size: 24.0,
        ..Default::default()
    };

    let shaped = TextShaper::shape(fm.font_system_mut(), &params).expect("Should fallback cleanly");
    assert_eq!(shaped.glyph_count, 16);
    assert!(shaped.bounds.width > 50.0);
}

#[test]
fn test_15_corrupt_font_rejected() {
    let mut fm = FontManager::new();
    let corrupt_bytes = vec![0x12, 0x34, 0x56, 0x78, 0x9A, 0xBC, 0xDE, 0xF0];
    let result = fm.load_font_data(Some("corrupt-font"), corrupt_bytes);

    assert!(result.is_err());
    match result.unwrap_err() {
        TextError::CorruptFont(_) => {}
        other => panic!("Expected CorruptFont error, got {other:?}"),
    }
}

#[test]
fn test_16_import_font_to_asset_store() {
    let dir = tempdir().unwrap();
    let pstore = ProjectStore::open(dir.path()).unwrap();

    let font_file = dir.path().join("TestFont.ttf");
    std::fs::write(&font_file, TEST_FONT_BYTES).unwrap();

    let imported = pstore
        .import_media_file(&font_file, Some("TestFont.ttf"), None)
        .unwrap();

    assert_eq!(imported.entry.kind, AssetKind::Font);
    assert_eq!(imported.entry.file_extension, "ttf");
    assert!(!imported.entry.hash.is_empty());
    assert!(!imported.is_deduplicated);
}

#[test]
fn test_17_font_deduplication() {
    let dir = tempdir().unwrap();
    let pstore = ProjectStore::open(dir.path()).unwrap();

    let font_file = dir.path().join("Font1.ttf");
    std::fs::write(&font_file, TEST_FONT_BYTES).unwrap();

    let import1 = pstore
        .import_media_file(&font_file, Some("Font1.ttf"), None)
        .unwrap();
    assert!(!import1.is_deduplicated);

    let import2 = pstore
        .import_media_file(&font_file, Some("Font2.ttf"), None)
        .unwrap();
    assert!(import2.is_deduplicated);
    assert_eq!(import1.entry.hash, import2.entry.hash);
}

#[test]
fn test_18_reopen_document_font_sync() {
    let dir = tempdir().unwrap();
    let pstore = ProjectStore::open(dir.path()).unwrap();

    let font_file = dir.path().join("CustomFont.ttf");
    std::fs::write(&font_file, TEST_FONT_BYTES).unwrap();

    let imported = pstore
        .import_media_file(&font_file, Some("CustomFont.ttf"), None)
        .unwrap();

    // Create project referencing imported font asset
    let mut project = Project::new_empty(
        "proj-1",
        "Typography Project",
        CanvasSpec::design_square_1080(),
    );
    project.assets.push(imported.entry.clone());

    let mut scene = Scene::new("scene-1", "Page 1", TimeMicros(5_000_000));
    let text_node = SceneNode::new_text(
        "node-text-1",
        "Styled Text",
        TimeRange::new(TimeMicros::ZERO, TimeMicros(5_000_000)),
        Transform2D::from_pos_size(Point2D::new(540.0, 540.0), Size2D::new(400.0, 100.0)),
        TextNode {
            text: "Hello Font Sync".to_string(),
            font_family: "Noto Sans".to_string(),
            font_size: 32.0,
            font_weight: 400,
            color: ColorRgba::BLACK,
            alignment: TextAlignment::Left,
            letter_spacing: 0.0,
            line_height: 1.2,
            font_asset_id: Some(imported.entry.id.clone()),
        },
    );
    scene.add_node(text_node);
    project.scenes.push(scene);

    // Sync fonts into a fresh renderer
    let mut renderer = SceneRenderer::new();
    let synced = renderer
        .sync_fonts(pstore.assets(), &project)
        .expect("Font sync failed");

    assert_eq!(synced, 1);
    assert!(renderer
        .font_manager()
        .lock()
        .unwrap()
        .has_font(&imported.entry.hash));
}

#[test]
fn test_19_render_text_to_rgba8() {
    let mut renderer = SceneRenderer::new();
    let spec = CanvasSpec::design_square_1080();
    let mut scene = Scene::new("scene-1", "Page 1", TimeMicros(5_000_000));

    let text_node = SceneNode::new_text(
        "node-title",
        "Title",
        TimeRange::new(TimeMicros::ZERO, TimeMicros(5_000_000)),
        Transform2D::from_pos_size(Point2D::new(540.0, 540.0), Size2D::new(500.0, 100.0)),
        TextNode {
            text: "Kadra Design Engine".to_string(),
            font_family: "Noto Sans".to_string(),
            font_size: 40.0,
            font_weight: 700,
            color: ColorRgba::rgb(255, 0, 0), // Red
            alignment: TextAlignment::Center,
            letter_spacing: 0.0,
            line_height: 1.2,
            font_asset_id: None,
        },
    );
    scene.add_node(text_node);

    let res = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("Rendering failed");

    assert_eq!(res.width, 1080);
    assert_eq!(res.height, 1080);
    assert_eq!(res.rendered_nodes_count, 1);
    assert_eq!(res.data.len(), 1080 * 1080 * 4);

    // Verify that some non-white pixels were drawn for the red text
    let non_white_count = res
        .data
        .chunks_exact(4)
        .filter(|px| px[0] > 100 && (px[1] < 200 || px[2] < 200))
        .count();

    assert!(
        non_white_count > 100,
        "Expected red text pixels, found {non_white_count}"
    );
}

#[test]
fn test_20_text_opacity() {
    let mut renderer = SceneRenderer::new();
    let spec = CanvasSpec {
        width: 200,
        height: 100,
        background_color: ColorRgba::TRANSPARENT,
        ..CanvasSpec::design_square_1080()
    };

    let mut scene_opaque = Scene::new("scene-1", "Page 1", TimeMicros(5_000_000));
    let mut node_opaque = SceneNode::new_text(
        "node-1",
        "Text",
        TimeRange::new(TimeMicros::ZERO, TimeMicros(5_000_000)),
        Transform2D::from_pos_size(Point2D::new(100.0, 50.0), Size2D::new(180.0, 40.0)),
        TextNode {
            text: "OPAQUE".to_string(),
            font_family: "Noto Sans".to_string(),
            font_size: 24.0,
            font_weight: 700,
            color: ColorRgba::rgb(0, 0, 0),
            alignment: TextAlignment::Center,
            letter_spacing: 0.0,
            line_height: 1.0,
            font_asset_id: None,
        },
    );
    node_opaque.opacity = kadra_doc::anim::Animatable::from_static(1.0);
    scene_opaque.add_node(node_opaque);

    let res_opaque = renderer
        .render_scene(&scene_opaque, &spec, &RenderOptions::default())
        .unwrap();

    let mut scene_translucent = Scene::new("scene-2", "Page 1", TimeMicros(5_000_000));
    let mut node_translucent = SceneNode::new_text(
        "node-1",
        "Text",
        TimeRange::new(TimeMicros::ZERO, TimeMicros(5_000_000)),
        Transform2D::from_pos_size(Point2D::new(100.0, 50.0), Size2D::new(180.0, 40.0)),
        TextNode {
            text: "OPAQUE".to_string(),
            font_family: "Noto Sans".to_string(),
            font_size: 24.0,
            font_weight: 700,
            color: ColorRgba::rgb(0, 0, 0),
            alignment: TextAlignment::Center,
            letter_spacing: 0.0,
            line_height: 1.0,
            font_asset_id: None,
        },
    );
    node_translucent.opacity = kadra_doc::anim::Animatable::from_static(0.5);
    scene_translucent.add_node(node_translucent);

    let res_translucent = renderer
        .render_scene(&scene_translucent, &spec, &RenderOptions::default())
        .unwrap();

    let max_alpha_opaque = res_opaque
        .data
        .chunks_exact(4)
        .map(|px| px[3])
        .max()
        .unwrap_or(0);
    let max_alpha_translucent = res_translucent
        .data
        .chunks_exact(4)
        .map(|px| px[3])
        .max()
        .unwrap_or(0);

    assert_eq!(max_alpha_opaque, 255);
    assert!(
        (115..=135).contains(&max_alpha_translucent),
        "Expected translucent max alpha ~128, got {max_alpha_translucent}"
    );
}

#[test]
fn test_21_rotated_text_block() {
    let mut renderer = SceneRenderer::new();
    let spec = CanvasSpec {
        width: 300,
        height: 300,
        background_color: ColorRgba::WHITE,
        ..CanvasSpec::design_square_1080()
    };

    let mut scene = Scene::new("scene-1", "Page 1", TimeMicros(5_000_000));
    let mut transform =
        Transform2D::from_pos_size(Point2D::new(150.0, 150.0), Size2D::new(150.0, 50.0));
    transform.rotation_deg = Animatable::Static { value: 45.0 }; // 45-degree rotation

    let text_node = SceneNode::new_text(
        "node-rot",
        "Rotated",
        TimeRange::new(TimeMicros::ZERO, TimeMicros(5_000_000)),
        transform,
        TextNode {
            text: "ROTATED".to_string(),
            font_family: "Noto Sans".to_string(),
            font_size: 24.0,
            font_weight: 700,
            color: ColorRgba::rgb(0, 0, 255), // Blue
            alignment: TextAlignment::Center,
            letter_spacing: 0.0,
            line_height: 1.0,
            font_asset_id: None,
        },
    );
    scene.add_node(text_node);

    let res = renderer
        .render_scene(&scene, &spec, &RenderOptions::default())
        .expect("Rendering rotated text failed");

    let blue_pixels = res
        .data
        .chunks_exact(4)
        .filter(|px| px[2] > 150 && px[0] < 100 && px[1] < 100)
        .count();

    assert!(
        blue_pixels > 50,
        "Expected rotated blue pixels, found {blue_pixels}"
    );
}

#[test]
fn test_22_hit_test_text_node() {
    let duration = TimeMicros(5_000_000);
    let mut scene = Scene::new("scene-1", "Page 1", duration);

    // TextNode placed at (300, 300), size (200, 80), anchor (0.5, 0.5) -> left = 200, top = 260
    let text_node = SceneNode::new_text(
        "text-target",
        "Clickable Text",
        TimeRange::new(TimeMicros::ZERO, duration),
        Transform2D::from_pos_size(Point2D::new(300.0, 300.0), Size2D::new(200.0, 80.0)),
        TextNode {
            text: "Click Me".to_string(),
            font_family: "Noto Sans".to_string(),
            font_size: 24.0,
            ..Default::default()
        },
    );
    scene.add_node(text_node);

    // Hit test inside node bounds (center: 300, 300)
    let hit_inside = hit_test(&scene, Point2D::new(300.0, 300.0), TimeMicros::ZERO, false);
    assert!(hit_inside.is_some());
    assert_eq!(hit_inside.unwrap().node_id.as_str(), "text-target");

    // Hit test outside node bounds (at 50, 50)
    let hit_outside = hit_test(&scene, Point2D::new(50.0, 50.0), TimeMicros::ZERO, false);
    assert!(hit_outside.is_none());

    // Spatial bounds computation
    let bounds = compute_scene_node_bounds(&scene, TimeMicros::ZERO, false);
    assert_eq!(bounds.len(), 1);
    assert_eq!(bounds[0].node_id.as_str(), "text-target");
    assert_eq!(bounds[0].center.x, 300.0);
    assert_eq!(bounds[0].center.y, 300.0);
}

#[test]
fn test_23_render_determinism() {
    let mut renderer1 = SceneRenderer::new();
    let mut renderer2 = SceneRenderer::new();
    let _spec = CanvasSpec::design_square_1080();
    let project = Project::create_sample_design("proj-det", "Sample");

    let res1 = renderer1
        .render_project(&project, None, &RenderOptions::default())
        .unwrap();
    let res2 = renderer2
        .render_project(&project, None, &RenderOptions::default())
        .unwrap();

    assert_eq!(res1.data.len(), res2.data.len());
    assert_eq!(
        res1.data, res2.data,
        "Render results must be byte-for-byte identical"
    );
}

#[test]
fn test_24_document_immutability() {
    let mut renderer = SceneRenderer::new();
    let project = Project::create_sample_design("proj-immut", "Immutable Project");
    let json_before = project.to_json().unwrap();

    let _ = renderer
        .render_project(&project, None, &RenderOptions::default())
        .unwrap();

    let json_after = project.to_json().unwrap();
    assert_eq!(
        json_before, json_after,
        "Project JSON must be unmodified by rendering"
    );
}

#[test]
fn test_25_resource_cleanup() {
    {
        let mut fm = FontManager::new();
        let _ = fm.load_font_data(Some("font1"), TEST_FONT_BYTES.to_vec());
        let _ = fm.load_font_data(Some("font2"), TEST_ARABIC_FONT_BYTES.to_vec());
        assert_eq!(fm.list_loaded_fonts().len(), 2);
    } // fm dropped cleanly

    {
        let mut renderer = SceneRenderer::new();
        let project = Project::create_sample_design("p", "T");
        let _ = renderer.render_project(&project, None, &RenderOptions::default());
    } // renderer dropped cleanly
}
