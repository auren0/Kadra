//! Canonical Project root document model and JSON serialization.

use crate::asset::AssetEntry;
use crate::id::{NodeId, ProjectId, SceneId};
use crate::node::{
    SceneNode, ShapeFill, ShapeNode, ShapeStroke, ShapeType, TextAlignment, TextNode,
};
use crate::scene::Scene;
use crate::spec::{CanvasSpec, ColorRgba};
use crate::time::{TimeMicros, TimeRange};
use crate::transform::{Point2D, Size2D, Transform2D};
use serde::{Deserialize, Serialize};

/// Current schema version of the Kadra document format.
pub const CURRENT_SCHEMA_VERSION: u32 = 1;

/// Canonical top-level document model representing a complete Kadra project.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Project {
    /// Stable unique project identifier.
    pub id: ProjectId,
    /// Document schema version for forward/backward compatibility.
    pub schema_version: u32,
    /// Project title.
    pub title: String,
    /// Canvas dimensions, frame rate, audio sample rate, and mode settings.
    pub settings: CanvasSpec,
    /// Creation timestamp in milliseconds since Unix epoch.
    pub created_at_ms: i64,
    /// Last modification timestamp in milliseconds since Unix epoch.
    pub updated_at_ms: i64,
    /// Content-addressed registry of imported assets.
    pub assets: Vec<AssetEntry>,
    /// Ordered list of scenes or artboard pages.
    pub scenes: Vec<Scene>,
}

impl Project {
    /// Creates a new empty project with the specified title and canvas specification.
    pub fn new_empty(
        id: impl Into<ProjectId>,
        title: impl Into<String>,
        settings: CanvasSpec,
    ) -> Self {
        let now_ms = 0; // Deterministic default; applications provide wall-clock if needed
        Self {
            id: id.into(),
            schema_version: CURRENT_SCHEMA_VERSION,
            title: title.into(),
            settings,
            created_at_ms: now_ms,
            updated_at_ms: now_ms,
            assets: Vec::new(),
            scenes: Vec::new(),
        }
    }

    /// Creates a sample project containing an artboard page with a stylized shape and typography.
    ///
    /// Demonstrates graphic design layout with vector shapes and text objects.
    pub fn create_sample_design(id: impl Into<ProjectId>, title: impl Into<String>) -> Self {
        let spec = CanvasSpec::design_square_1080();
        let mut project = Self::new_empty(id, title, spec);

        let scene_duration = TimeMicros::from_seconds_f64(5.0);
        let mut scene = Scene::new("scene-page-1", "Page 1", scene_duration);
        let full_time = TimeRange::new(TimeMicros::ZERO, scene_duration);

        // Graphic Card Background: Rounded Rectangle
        let card_bg = SceneNode::new_shape(
            "node-card-bg",
            "Background Card",
            full_time,
            Transform2D::from_pos_size(Point2D::new(540.0, 540.0), Size2D::new(880.0, 880.0)),
            ShapeNode {
                shape_type: ShapeType::RoundedRectangle {
                    corner_radius: 32.0,
                },
                fill: ShapeFill::Solid {
                    color: ColorRgba::rgb(243, 244, 246), // Gray 100
                },
                stroke: Some(ShapeStroke {
                    color: ColorRgba::rgb(209, 213, 219), // Gray 300
                    width: 2.0,
                }),
            },
        );
        scene.add_node(card_bg);

        // Graphic Accent Badge: Indigo Circle / Ellipse
        let accent_badge = SceneNode::new_shape(
            "node-accent-badge",
            "Accent Badge",
            full_time,
            Transform2D::from_pos_size(Point2D::new(540.0, 360.0), Size2D::new(120.0, 120.0)),
            ShapeNode {
                shape_type: ShapeType::Ellipse,
                fill: ShapeFill::Solid {
                    color: ColorRgba::rgb(79, 70, 229), // Indigo 600
                },
                stroke: None,
            },
        );
        scene.add_node(accent_badge);

        // Text Heading
        let heading_node = SceneNode::new_text(
            "node-title",
            "Hero Heading",
            full_time,
            Transform2D::from_pos_size(Point2D::new(540.0, 520.0), Size2D::new(760.0, 80.0)),
            TextNode {
                text: "Design with Kadra".to_string(),
                font_family: "Inter".to_string(),
                font_size: 56.0,
                font_weight: 800,
                color: ColorRgba::rgb(17, 24, 39), // Gray 900
                alignment: TextAlignment::Center,
                letter_spacing: -0.5,
                line_height: 1.15,
                font_asset_id: None,
            },
        );
        scene.add_node(heading_node);

        // Text Subheading
        let subhead_node = SceneNode::new_text(
            "node-subtitle",
            "Hero Subtitle",
            full_time,
            Transform2D::from_pos_size(Point2D::new(540.0, 620.0), Size2D::new(720.0, 60.0)),
            TextNode {
                text: "Free, cross-platform graphic design and video editing.".to_string(),
                font_family: "Inter".to_string(),
                font_size: 24.0,
                font_weight: 400,
                color: ColorRgba::rgb(75, 85, 99), // Gray 600
                alignment: TextAlignment::Center,
                letter_spacing: 0.0,
                line_height: 1.3,
                font_asset_id: None,
            },
        );
        scene.add_node(subhead_node);

        project.scenes.push(scene);
        project
    }

    /// Serializes the project to formatted JSON string.
    pub fn to_json_pretty(&self) -> Result<String, serde_json::Error> {
        serde_json::to_string_pretty(self)
    }

    /// Serializes the project to compact JSON string.
    pub fn to_json(&self) -> Result<String, serde_json::Error> {
        serde_json::to_string(self)
    }

    /// Deserializes a project from a JSON string.
    pub fn from_json(json: &str) -> Result<Self, serde_json::Error> {
        serde_json::from_str(json)
    }

    /// Finds a node by ID across all scenes in the project.
    pub fn find_node(&self, id: &NodeId) -> Option<(&Scene, &SceneNode)> {
        for scene in &self.scenes {
            if let Some(node) = scene.find_node(id) {
                return Some((scene, node));
            }
        }
        None
    }

    /// Finds a scene by ID.
    pub fn find_scene(&self, id: &SceneId) -> Option<&Scene> {
        self.scenes.iter().find(|s| &s.id == id)
    }

    /// Finds a mutable reference to a scene by ID.
    pub fn find_scene_mut(&mut self, id: &SceneId) -> Option<&mut Scene> {
        self.scenes.iter_mut().find(|s| &s.id == id)
    }
}
