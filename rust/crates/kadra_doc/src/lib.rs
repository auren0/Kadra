//! # Kadra Unified Document Model (`kadra_doc`)
//!
//! Canonical spatio-temporal document schema for Kadra.
//!
//! Blends Canva-style multi-page graphic design with InShot-style multi-track
//! timeline video editing in a single deterministic data structure.
//!
//! ## Core Invariants
//! - **Time Representation**: All timestamps and durations use integer microseconds
//!   ([`TimeMicros`]) to avoid floating-point drift across varying timeline frame rates.
//! - **Spatial Hierarchy**: Layout, anchoring, scaling, and rotation use 2D affine
//!   transformations ([`Transform2D`]) with normalized center anchors.
//! - **Keyframing**: Any animatable property is represented as [`Animatable<T>`]
//!   supporting either static values or monotonically sorted [`Keyframe<T>`] sequences.
//! - **Purity & Safety**: Pure Rust (`#![deny(unsafe_code)]`), zero Flutter or FFmpeg
//!   dependencies, and deterministic JSON serialization with [`serde`].

#![deny(unsafe_code)]

pub mod anim;
pub mod asset;
pub mod id;
pub mod node;
pub mod op;
pub mod processor;
pub mod project;
pub mod scene;
pub mod spec;
pub mod time;
pub mod track;
pub mod transform;
pub mod validation;

// Re-exports of foundational types
pub use anim::{Animatable, EasingKind, Keyframe};
pub use asset::{AssetEntry, AssetKind, AssetMetadata};
pub use id::{AssetId, NodeId, ProjectId, SceneId, TrackId, TransactionId};
pub use node::{
    AudioNode, BlendMode, GroupNode, ImageNode, MediaFit, NodeKind, SceneNode, ShapeFill,
    ShapeNode, ShapeStroke, ShapeType, TextAlignment, TextNode, VideoNode,
};
pub use op::{DocumentOp, OpError};
pub use processor::{ActiveGesture, CommandProcessor, DEFAULT_MAX_HISTORY_ENTRIES};
pub use project::{Project, CURRENT_SCHEMA_VERSION};
pub use scene::Scene;
pub use spec::{CanvasSpec, ColorRgba, ColorSpace, ProjectMode};
pub use time::{FrameRate, TimeMicros, TimeRange};
pub use track::{Track, TrackKind};
pub use transform::{Point2D, Scale2D, Size2D, Transform2D};
pub use validation::{Validate, ValidationError};

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_1_create_empty_project() {
        let spec = CanvasSpec::design_square_1080();
        let project = Project::new_empty("proj-1", "My First Project", spec.clone());

        assert_eq!(project.id.as_str(), "proj-1");
        assert_eq!(project.title, "My First Project");
        assert_eq!(project.schema_version, CURRENT_SCHEMA_VERSION);
        assert_eq!(project.settings.width, 1080);
        assert_eq!(project.settings.height, 1080);
        assert!(project.scenes.is_empty());
        assert!(project.assets.is_empty());
        assert!(project.validate().is_ok());
    }

    #[test]
    fn test_2_create_scene() {
        let duration = TimeMicros::from_seconds_f64(10.0);
        let scene = Scene::new("scene-intro", "Intro Scene", duration);

        assert_eq!(scene.id.as_str(), "scene-intro");
        assert_eq!(scene.name, "Intro Scene");
        assert_eq!(scene.duration.as_micros(), 10_000_000);
        assert!(scene.tracks.is_empty());
        assert!(scene.nodes.is_empty());
        assert!(scene.validate().is_ok());
    }

    #[test]
    fn test_3_add_nodes_to_scene() {
        let duration = TimeMicros::from_seconds_f64(5.0);
        let mut scene = Scene::new("scene-1", "Design Page", duration);
        let time_range = TimeRange::new(TimeMicros::ZERO, duration);

        // Add text node
        let text_node = SceneNode::new_text(
            "node-heading",
            "Title Text",
            time_range,
            Transform2D::from_pos_size(Point2D::new(540.0, 200.0), Size2D::new(600.0, 100.0)),
            TextNode {
                text: "Hello World".to_string(),
                font_family: "Inter".to_string(),
                font_size: 48.0,
                font_weight: 700,
                color: ColorRgba::BLACK,
                alignment: TextAlignment::Center,
                letter_spacing: 0.0,
                line_height: 1.2,
                font_asset_id: None,
            },
        );
        scene.add_node(text_node);

        // Add shape node
        let shape_node = SceneNode::new_shape(
            "node-rect",
            "Background Box",
            time_range,
            Transform2D::from_pos_size(Point2D::new(540.0, 540.0), Size2D::new(800.0, 400.0)),
            ShapeNode {
                shape_type: ShapeType::RoundedRectangle {
                    corner_radius: 16.0,
                },
                fill: ShapeFill::Solid {
                    color: ColorRgba::rgb(240, 240, 240),
                },
                stroke: Some(ShapeStroke {
                    color: ColorRgba::BLACK,
                    width: 2.0,
                }),
            },
        );
        scene.add_node(shape_node);

        assert_eq!(scene.nodes.len(), 2);
        assert!(scene.find_node(&NodeId::new("node-heading")).is_some());
        assert!(scene.find_node(&NodeId::new("node-rect")).is_some());
        assert!(scene.validate().is_ok());
    }

    #[test]
    fn test_4_json_serialization() {
        let project = Project::create_sample_design("proj-sample", "Sample Design Project");
        let json_result = project.to_json();
        assert!(json_result.is_ok());

        let json_str = json_result.unwrap();
        assert!(json_str.contains("\"id\":\"proj-sample\""));
        assert!(json_str.contains("\"schema_version\":1"));
        assert!(json_str.contains("\"Design with Kadra\""));
    }

    #[test]
    fn test_5_json_deserialization() {
        let sample = Project::create_sample_design("proj-sample", "Sample Project");
        let json_str = sample.to_json().unwrap();

        let parsed: Result<Project, _> = Project::from_json(&json_str);
        assert!(parsed.is_ok());

        let deserialized = parsed.unwrap();
        assert_eq!(deserialized.id.as_str(), "proj-sample");
        assert_eq!(deserialized.title, "Sample Project");
        assert_eq!(deserialized.scenes.len(), 1);
        assert_eq!(deserialized.scenes[0].nodes.len(), 4);
    }

    #[test]
    fn test_6_round_trip_serialization_without_data_loss() {
        let original = Project::create_sample_design("proj-roundtrip", "Lossless Roundtrip");
        assert!(original.validate().is_ok());

        let json = original.to_json_pretty().unwrap();
        let decoded: Project = Project::from_json(&json).unwrap();

        assert_eq!(original, decoded);
        assert!(decoded.validate().is_ok());
    }

    #[test]
    fn test_7_id_uniqueness_validation() {
        // Test duplicate node IDs within a scene
        let duration = TimeMicros::from_seconds_f64(5.0);
        let mut scene = Scene::new("scene-1", "Page 1", duration);
        let tr = TimeRange::new(TimeMicros::ZERO, duration);

        let n1 = SceneNode::new_shape(
            "dup-node",
            "Shape 1",
            tr,
            Transform2D::default(),
            ShapeNode::default(),
        );
        let n2 = SceneNode::new_shape(
            "dup-node",
            "Shape 2",
            tr,
            Transform2D::default(),
            ShapeNode::default(),
        );

        scene.add_node(n1);
        scene.add_node(n2);

        let result = scene.validate();
        assert!(matches!(
            result,
            Err(ValidationError::DuplicateId {
                ref id,
                entity_type: "SceneNode"
            }) if id == "dup-node"
        ));

        // Test duplicate scene IDs in project
        let mut project = Project::new_empty("proj-1", "Test", CanvasSpec::design_square_1080());
        project
            .scenes
            .push(Scene::new("dup-scene", "Scene 1", duration));
        project
            .scenes
            .push(Scene::new("dup-scene", "Scene 2", duration));

        let proj_res = project.validate();
        assert!(matches!(
            proj_res,
            Err(ValidationError::DuplicateId {
                ref id,
                entity_type: "Scene"
            }) if id == "dup-scene"
        ));
    }

    #[test]
    fn test_8_invalid_canvas_dimensions_validation() {
        let mut invalid_spec = CanvasSpec::design_square_1080();
        invalid_spec.width = 0;

        let project = Project::new_empty("proj-bad-w", "Bad Width", invalid_spec);
        let res = project.validate();
        assert!(matches!(
            res,
            Err(ValidationError::InvalidCanvasDimensions {
                width: 0,
                height: 1080
            })
        ));

        let mut invalid_spec_h = CanvasSpec::design_square_1080();
        invalid_spec_h.height = 0;
        let project_h = Project::new_empty("proj-bad-h", "Bad Height", invalid_spec_h);
        assert!(matches!(
            project_h.validate(),
            Err(ValidationError::InvalidCanvasDimensions {
                width: 1080,
                height: 0
            })
        ));
    }

    #[test]
    fn test_9_negative_duration_validation() {
        // Negative scene duration
        let bad_scene = Scene::new(
            "scene-neg",
            "Negative Scene",
            TimeMicros::from_micros(-1000),
        );
        assert!(matches!(
            bad_scene.validate(),
            Err(ValidationError::InvalidTimeRange { .. })
        ));

        // Negative time range in node
        let bad_range = TimeRange::new(TimeMicros::from_micros(-50), TimeMicros::from_micros(100));
        assert!(bad_range.validate().is_err());

        let bad_duration_range = TimeRange::new(TimeMicros::ZERO, TimeMicros::from_micros(-500));
        assert!(bad_duration_range.validate().is_err());
    }

    #[test]
    fn test_10_keyframes_validation() {
        // Keyframes not in chronological order
        let bad_keyframes = vec![
            Keyframe::linear(TimeMicros::from_seconds_f64(2.0), 100.0),
            Keyframe::linear(TimeMicros::from_seconds_f64(1.0), 200.0),
        ];
        let anim_bad_order = Animatable::from_keyframes(bad_keyframes);

        let transform = Transform2D {
            rotation_deg: anim_bad_order,
            ..Default::default()
        };
        assert!(matches!(
            transform.validate(),
            Err(ValidationError::InvalidKeyframes { .. })
        ));

        // Keyframe with negative time
        let neg_keyframe = vec![Keyframe::linear(TimeMicros::from_micros(-10), 50.0)];
        let transform_neg = Transform2D {
            rotation_deg: Animatable::from_keyframes(neg_keyframe),
            ..Default::default()
        };
        assert!(matches!(
            transform_neg.validate(),
            Err(ValidationError::InvalidKeyframes { .. })
        ));

        // Valid keyframes
        let valid_keyframes = vec![
            Keyframe::linear(TimeMicros::ZERO, 0.0),
            Keyframe::new(
                TimeMicros::from_seconds_f64(1.0),
                180.0,
                EasingKind::EaseInOut,
            ),
            Keyframe::linear(TimeMicros::from_seconds_f64(2.0), 360.0),
        ];
        let transform_valid = Transform2D {
            rotation_deg: Animatable::from_keyframes(valid_keyframes),
            ..Default::default()
        };
        assert!(transform_valid.validate().is_ok());
    }

    #[test]
    fn test_11_nan_and_infinity_validation() {
        // NaN in transform position
        let t_nan_pos = Transform2D {
            position: Animatable::from_static(Point2D::new(f64::NAN, 100.0)),
            ..Default::default()
        };
        assert!(matches!(
            t_nan_pos.validate(),
            Err(ValidationError::NonFiniteNumber { .. })
        ));

        // Infinity in size
        let t_inf_size = Transform2D {
            size: Size2D::new(f64::INFINITY, 100.0),
            ..Default::default()
        };
        assert!(matches!(
            t_inf_size.validate(),
            Err(ValidationError::NonFiniteNumber { .. })
        ));

        // NaN in scale
        let t_nan_scale = Transform2D {
            scale: Animatable::from_static(Scale2D::new(1.0, f64::NAN)),
            ..Default::default()
        };
        assert!(matches!(
            t_nan_scale.validate(),
            Err(ValidationError::NonFiniteNumber { .. })
        ));

        // Infinity in rotation
        let t_inf_rot = Transform2D {
            rotation_deg: Animatable::from_static(f64::NEG_INFINITY),
            ..Default::default()
        };
        assert!(matches!(
            t_inf_rot.validate(),
            Err(ValidationError::NonFiniteNumber { .. })
        ));
    }

    #[test]
    fn test_12_sample_project_roundtrip_and_validation() {
        let sample = Project::create_sample_design("sample-001", "Social Media Promo");
        assert_eq!(sample.scenes.len(), 1);

        let scene = &sample.scenes[0];
        assert_eq!(scene.nodes.len(), 4);

        // Validate the entire project
        assert!(sample.validate().is_ok());

        // Verify JSON round-trip
        let serialized = sample.to_json_pretty().unwrap();
        let deserialized: Project = Project::from_json(&serialized).unwrap();
        assert_eq!(sample, deserialized);
        assert!(deserialized.validate().is_ok());

        // Verify finding nodes
        let found = sample.find_node(&NodeId::new("node-title"));
        assert!(found.is_some());
        let (found_scene, found_node) = found.unwrap();
        assert_eq!(found_scene.id.as_str(), "scene-page-1");
        assert_eq!(found_node.name, "Hero Heading");
        if let NodeKind::Text(text) = &found_node.kind {
            assert_eq!(text.text, "Design with Kadra");
            assert_eq!(text.font_family, "Inter");
            assert_eq!(text.font_weight, 800);
        } else {
            panic!("Expected Text node");
        }
    }

    #[test]
    fn test_13_dangling_and_cyclic_reference_validation() {
        let duration = TimeMicros::from_seconds_f64(5.0);
        let mut scene = Scene::new("scene-ref", "Ref Scene", duration);
        let tr = TimeRange::new(TimeMicros::ZERO, duration);

        // Node with dangling track_id
        let mut bad_track_node = SceneNode::new_shape(
            "node-1",
            "Shape",
            tr,
            Transform2D::default(),
            ShapeNode::default(),
        );
        bad_track_node.track_id = Some(TrackId::new("non-existent-track"));
        scene.add_node(bad_track_node);

        assert!(matches!(
            scene.validate(),
            Err(ValidationError::DanglingReference {
                entity_type: "Track",
                ..
            })
        ));

        // Fix track reference
        scene.nodes.clear();
        scene.add_track(Track::new(
            "track-1",
            "Visual Track",
            TrackKind::VisualOverlay,
            0,
        ));
        let mut good_track_node = SceneNode::new_shape(
            "node-1",
            "Shape",
            tr,
            Transform2D::default(),
            ShapeNode::default(),
        );
        good_track_node.track_id = Some(TrackId::new("track-1"));
        scene.add_node(good_track_node);
        assert!(scene.validate().is_ok());

        // Cyclic parent hierarchy (node-1 -> node-2 -> node-1)
        let mut node2 = SceneNode::new_shape(
            "node-2",
            "Shape 2",
            tr,
            Transform2D::default(),
            ShapeNode::default(),
        );
        node2.parent_id = Some(NodeId::new("node-1"));
        scene.add_node(node2);

        // Make node-1's parent node-2 (creates cycle)
        scene
            .find_node_mut(&NodeId::new("node-1"))
            .unwrap()
            .parent_id = Some(NodeId::new("node-2"));

        assert!(matches!(
            scene.validate(),
            Err(ValidationError::CyclicHierarchy { .. })
        ));
    }
}
