use image::{ImageFormat, Rgba, RgbaImage};
use kadra_doc::{
    AssetEntry, AssetId, AssetKind, BlendMode, CanvasSpec, ColorRgba, ImageNode, MediaFit, Point2D,
    Project, Scene, SceneNode, Size2D, TimeMicros, TimeRange, Transform2D,
};
use kadra_render::{CachedImageState, RenderOptions, SceneRenderer};
use kadra_storage::AssetStore;
use std::io::Cursor;
use tempfile::TempDir;

fn encode_solid_image(width: u32, height: u32, rgba: [u8; 4], format: ImageFormat) -> Vec<u8> {
    let img = RgbaImage::from_pixel(width, height, Rgba(rgba));
    let mut buf = Cursor::new(Vec::new());
    match format {
        ImageFormat::Png => img.write_to(&mut buf, ImageFormat::Png).unwrap(),
        ImageFormat::Jpeg => {
            let rgb = image::DynamicImage::ImageRgba8(img).to_rgb8();
            rgb.write_to(&mut buf, ImageFormat::Jpeg).unwrap();
        }
        _ => unreachable!(),
    }
    buf.into_inner()
}

fn pixel_at(rgba: &[u8], width: u32, x: u32, y: u32) -> [u8; 4] {
    let idx = ((y * width + x) * 4) as usize;
    [rgba[idx], rgba[idx + 1], rgba[idx + 2], rgba[idx + 3]]
}

#[test]
fn test_png_renders_real_pixels_with_opacity_and_blend_mode() {
    let dir = TempDir::new().unwrap();
    let store = AssetStore::new(dir.path()).unwrap();

    // Solid bright green 40x40 PNG
    let png_bytes = encode_solid_image(40, 40, [0, 240, 0, 255], ImageFormat::Png);
    let hash = "a1b2c3d4e5f60718293a4b5c6d7e8f90";
    let sub_dir = dir.path().join("a1");
    std::fs::create_dir_all(&sub_dir).unwrap();
    std::fs::write(sub_dir.join(format!("{hash}.png")), &png_bytes).unwrap();

    let asset = AssetEntry::new(
        "asset-green",
        "green.png",
        hash,
        AssetKind::Image,
        "png",
        png_bytes.len() as u64,
    );

    let mut spec = CanvasSpec::design_square_1080();
    spec.width = 100;
    spec.height = 100;
    spec.background_color = ColorRgba::rgb(200, 0, 0); // Solid red background

    let mut project = Project::new_empty("proj-img-png", "PNG Test", spec.clone());
    project.assets.push(asset);

    let dur = TimeMicros::from_seconds_f64(5.0);
    let mut scene = Scene::new("s1", "Page 1", dur);
    let mut node = SceneNode::new_image(
        "img-1",
        "Green PNG",
        TimeRange::new(TimeMicros::ZERO, dur),
        Transform2D::from_pos_size(Point2D::new(50.0, 50.0), Size2D::new(40.0, 40.0)),
        ImageNode {
            asset_id: AssetId::new("asset-green"),
            fit: MediaFit::Fill,
        },
    );
    node.opacity = kadra_doc::Animatable::Static { value: 0.5 };
    node.blend_mode = BlendMode::Normal;
    scene.add_node(node);
    project.scenes.push(scene);

    let mut renderer = SceneRenderer::new();
    let report = renderer.sync_images(&store, &project).unwrap();
    assert_eq!(report.loaded, 1);
    assert_eq!(report.failed, 0);

    let result = renderer
        .render_project(&project, None, &RenderOptions::default())
        .unwrap();

    // Outside image bounds: pure red background
    let bg = pixel_at(&result.data, 100, 5, 5);
    assert_eq!(bg, [200, 0, 0, 255]);

    // Center of image: 50% green over red => R ~ 100, G ~ 120, B ~ 0
    let center = pixel_at(&result.data, 100, 50, 50);
    assert!((center[0] as i32 - 100).abs() <= 4, "center={center:?}");
    assert!((center[1] as i32 - 120).abs() <= 4, "center={center:?}");
    assert!(center[2] <= 2, "center={center:?}");
    assert_eq!(center[3], 255);

    // Verify BlendMode::Multiply changes compositing output (red * green => near black)
    project.scenes[0].nodes[0].opacity = kadra_doc::Animatable::Static { value: 1.0 };
    project.scenes[0].nodes[0].blend_mode = BlendMode::Multiply;
    let mul_result = renderer
        .render_project(&project, None, &RenderOptions::default())
        .unwrap();
    let mul_center = pixel_at(&mul_result.data, 100, 50, 50);
    assert!(mul_center[0] <= 2 && mul_center[1] <= 2 && mul_center[2] <= 2);
}

#[test]
fn test_jpeg_renders_real_pixels_with_contain_and_cover_clipping() {
    let dir = TempDir::new().unwrap();
    let store = AssetStore::new(dir.path()).unwrap();

    // 2:1 aspect ratio solid blue JPEG (60x30)
    let jpg_bytes = encode_solid_image(60, 30, [0, 0, 240, 255], ImageFormat::Jpeg);
    let hash = "b2c3d4e5f60718293a4b5c6d7e8f9011";
    let sub_dir = dir.path().join("b2");
    std::fs::create_dir_all(&sub_dir).unwrap();
    std::fs::write(sub_dir.join(format!("{hash}.jpg")), &jpg_bytes).unwrap();

    let asset = AssetEntry::new(
        "asset-blue-jpg",
        "blue.jpg",
        hash,
        AssetKind::Image,
        "jpg",
        jpg_bytes.len() as u64,
    );

    let mut spec = CanvasSpec::design_square_1080();
    spec.width = 100;
    spec.height = 100;
    spec.background_color = ColorRgba::WHITE;

    let mut project = Project::new_empty("proj-img-jpg", "JPEG Test", spec);
    project.assets.push(asset);

    let dur = TimeMicros::from_seconds_f64(5.0);
    let mut scene = Scene::new("s1", "Page 1", dur);
    scene.add_node(SceneNode::new_image(
        "img-jpg",
        "Blue JPEG",
        TimeRange::new(TimeMicros::ZERO, dur),
        Transform2D::from_pos_size(Point2D::new(50.0, 50.0), Size2D::new(40.0, 40.0)),
        ImageNode {
            asset_id: AssetId::new("asset-blue-jpg"),
            fit: MediaFit::Contain,
        },
    ));
    project.scenes.push(scene);

    let mut renderer = SceneRenderer::new();
    assert_eq!(renderer.sync_images(&store, &project).unwrap().loaded, 1);

    // MediaFit::Contain: 60x30 inside 40x40 => drawn at 40x20 centered at y=[40..60]
    let contain_res = renderer
        .render_project(&project, None, &RenderOptions::default())
        .unwrap();
    let center = pixel_at(&contain_res.data, 100, 50, 50);
    assert!(
        center[2] > 210 && center[0] < 30 && center[1] < 30,
        "center={center:?}"
    );
    // Inside 40x40 box at y=33 (letterbox strip) must stay white!
    let letterbox = pixel_at(&contain_res.data, 100, 50, 33);
    assert_eq!(letterbox, [255, 255, 255, 255]);

    // MediaFit::Cover: fills entire 40x40 box [30..70] and clips outside!
    if let kadra_doc::NodeKind::Image(ref mut img) = project.scenes[0].nodes[0].kind {
        img.fit = MediaFit::Cover;
    }
    let cover_res = renderer
        .render_project(&project, None, &RenderOptions::default())
        .unwrap();
    let top_inside = pixel_at(&cover_res.data, 100, 50, 33);
    assert!(
        top_inside[2] > 210 && top_inside[0] < 30,
        "top_inside={top_inside:?}"
    );
    // Just outside horizontal clip boundary (x=25, y=50) must stay white!
    let clipped_outside = pixel_at(&cover_res.data, 100, 25, 50);
    assert_eq!(clipped_outside, [255, 255, 255, 255]);
}

#[test]
fn test_missing_and_corrupt_images_render_placeholder_without_crashing() {
    let dir = TempDir::new().unwrap();
    let store = AssetStore::new(dir.path()).unwrap();

    // Write corrupt bytes as a fake PNG
    let corrupt_hash = "c3d4e5f60718293a4b5c6d7e8f901122";
    let sub_dir = dir.path().join("c3");
    std::fs::create_dir_all(&sub_dir).unwrap();
    std::fs::write(
        sub_dir.join(format!("{corrupt_hash}.png")),
        b"not a real png",
    )
    .unwrap();

    let mut spec = CanvasSpec::design_square_1080();
    spec.width = 100;
    spec.height = 100;
    spec.background_color = ColorRgba::WHITE;

    let mut project = Project::new_empty("proj-broken", "Broken Images", spec);
    project.assets.push(AssetEntry::new(
        "asset-missing",
        "missing.png",
        "deadbeef000000000000000000000000",
        AssetKind::Image,
        "png",
        10,
    ));
    project.assets.push(AssetEntry::new(
        "asset-corrupt",
        "corrupt.png",
        corrupt_hash,
        AssetKind::Image,
        "png",
        14,
    ));

    let dur = TimeMicros::from_seconds_f64(5.0);
    let mut scene = Scene::new("s1", "Page 1", dur);
    scene.add_node(SceneNode::new_image(
        "img-missing",
        "Missing",
        TimeRange::new(TimeMicros::ZERO, dur),
        Transform2D::from_pos_size(Point2D::new(25.0, 50.0), Size2D::new(40.0, 40.0)),
        ImageNode {
            asset_id: AssetId::new("asset-missing"),
            fit: MediaFit::Contain,
        },
    ));
    scene.add_node(SceneNode::new_image(
        "img-corrupt",
        "Corrupt",
        TimeRange::new(TimeMicros::ZERO, dur),
        Transform2D::from_pos_size(Point2D::new(75.0, 50.0), Size2D::new(40.0, 40.0)),
        ImageNode {
            asset_id: AssetId::new("asset-corrupt"),
            fit: MediaFit::Contain,
        },
    ));
    project.scenes.push(scene);

    let mut renderer = SceneRenderer::new();
    let report = renderer.sync_images(&store, &project).unwrap();
    assert_eq!(report.loaded, 0);
    assert_eq!(report.failed, 2);

    // Error states are cached so subsequent frames don't re-read disk
    {
        let cache = renderer.image_cache();
        let guard = cache.lock().unwrap();
        assert!(matches!(
            guard.get("asset-missing"),
            Some(CachedImageState::Error(_))
        ));
        assert!(matches!(
            guard.get("asset-corrupt"),
            Some(CachedImageState::Error(_))
        ));
    }

    // Rendering succeeds and draws visible non-white placeholder over white background
    let result = renderer
        .render_project(&project, None, &RenderOptions::default())
        .unwrap();
    assert_ne!(pixel_at(&result.data, 100, 25, 50), [255, 255, 255, 255]);
    assert_ne!(pixel_at(&result.data, 100, 75, 50), [255, 255, 255, 255]);
}
