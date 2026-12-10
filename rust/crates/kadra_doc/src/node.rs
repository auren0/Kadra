//! Scene nodes: the visual and media elements that compose canvas artboards and video scenes.

use crate::anim::Animatable;
use crate::id::{AssetId, NodeId, TrackId};
use crate::spec::ColorRgba;
use crate::time::{TimeMicros, TimeRange};
use crate::transform::Transform2D;
use serde::{Deserialize, Serialize};

/// Blend modes for layer compositing.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum BlendMode {
    /// Standard alpha blending.
    #[default]
    Normal,
    /// Multiply blending.
    Multiply,
    /// Screen blending.
    Screen,
    /// Overlay blending.
    Overlay,
    /// Darken blending.
    Darken,
    /// Lighten blending.
    Lighten,
    /// Color dodge blending.
    ColorDodge,
    /// Color burn blending.
    ColorBurn,
    /// Hard light blending.
    HardLight,
    /// Soft light blending.
    SoftLight,
    /// Difference blending.
    Difference,
    /// Exclusion blending.
    Exclusion,
}

/// Text alignment options.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum TextAlignment {
    /// Align left edge.
    #[default]
    Left,
    /// Center horizontally.
    Center,
    /// Align right edge.
    Right,
    /// Justify across available width.
    Justify,
}

/// Node representing styled typography and multi-line text.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TextNode {
    /// Text content.
    pub text: String,
    /// Typography font family name.
    pub font_family: String,
    /// Font size in pixels.
    pub font_size: f64,
    /// Font weight (e.g. 400 = regular, 700 = bold).
    pub font_weight: u16,
    /// Text fill color.
    pub color: ColorRgba,
    /// Text alignment within the bounding box.
    pub alignment: TextAlignment,
    /// Letter spacing / tracking in pixels.
    pub letter_spacing: f64,
    /// Line height multiplier (e.g. 1.2).
    pub line_height: f64,
    /// Optional reference to a registered font asset in the project.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub font_asset_id: Option<AssetId>,
}

impl Default for TextNode {
    fn default() -> Self {
        Self {
            text: "Heading".to_string(),
            font_family: "Inter".to_string(),
            font_size: 48.0,
            font_weight: 700,
            color: ColorRgba::BLACK,
            alignment: TextAlignment::Left,
            letter_spacing: 0.0,
            line_height: 1.2,
            font_asset_id: None,
        }
    }
}

/// Basic 2D geometric shape categories.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum ShapeType {
    /// Sharp-corner rectangle.
    Rectangle,
    /// Rectangle with rounded corners.
    RoundedRectangle {
        /// Radius in pixels.
        corner_radius: f64,
    },
    /// Ellipse / circle.
    Ellipse,
    /// Regular polygon (triangle, pentagon, hexagon, etc.).
    Polygon {
        /// Number of sides (minimum 3).
        sides: u32,
    },
    /// Star shape.
    Star {
        /// Number of points (minimum 3).
        points: u32,
        /// Ratio of inner radius to outer radius (0.0 .. 1.0).
        inner_radius_ratio: f64,
    },
}

/// Fill style for geometric shapes.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum ShapeFill {
    /// Solid color fill.
    Solid {
        /// Color of the fill.
        color: ColorRgba,
    },
    /// No fill (transparent interior).
    None,
}

impl Default for ShapeFill {
    fn default() -> Self {
        Self::Solid {
            color: ColorRgba::rgb(79, 70, 229), // Indigo accent
        }
    }
}

/// Stroke / outline style for geometric shapes.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ShapeStroke {
    /// Stroke color.
    pub color: ColorRgba,
    /// Stroke width in pixels.
    pub width: f64,
}

/// Node representing vector shapes (rectangles, circles, stars, polygons).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ShapeNode {
    /// Geometry type.
    pub shape_type: ShapeType,
    /// Interior fill style.
    pub fill: ShapeFill,
    /// Optional boundary outline.
    pub stroke: Option<ShapeStroke>,
}

impl Default for ShapeNode {
    fn default() -> Self {
        Self {
            shape_type: ShapeType::Rectangle,
            fill: ShapeFill::default(),
            stroke: None,
        }
    }
}

/// Media scaling behavior within the node's bounding frame.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum MediaFit {
    /// Scale to maintain aspect ratio, fully contained within the frame.
    #[default]
    Contain,
    /// Scale to maintain aspect ratio, filling and cropping beyond the frame.
    Cover,
    /// Stretch to fill width and height independently.
    Fill,
    /// Maintain natural source pixel dimensions without scaling.
    None,
}

/// Node representing a static bitmap image.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ImageNode {
    /// Reference to the registered image asset.
    pub asset_id: AssetId,
    /// Aspect ratio fitting mode.
    pub fit: MediaFit,
}

/// Node representing a video clip placed on the canvas or timeline.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct VideoNode {
    /// Reference to the registered video asset.
    pub asset_id: AssetId,
    /// Aspect ratio fitting mode.
    pub fit: MediaFit,
    /// In-point trim offset within the source video in microseconds.
    pub source_in_us: TimeMicros,
    /// Playback speed multiplier (1.0 = normal speed).
    pub speed: f64,
    /// Audio volume level for the video's embedded audio (1.0 = 100%, animatable).
    pub volume: Animatable<f64>,
    /// Whether the video's embedded audio track is muted.
    pub is_muted: bool,
}

/// Node representing an independent audio clip.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AudioNode {
    /// Reference to the registered audio asset.
    pub asset_id: AssetId,
    /// In-point trim offset within the source audio in microseconds.
    pub source_in_us: TimeMicros,
    /// Playback speed multiplier (1.0 = normal speed).
    pub speed: f64,
    /// Volume level (1.0 = 100%, animatable).
    pub volume: Animatable<f64>,
    /// Whether the audio clip is muted.
    pub is_muted: bool,
}

/// Node representing a group of child nodes.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, Default)]
pub struct GroupNode {
    /// Ordered identifiers of child nodes belonging to this group.
    pub children_ids: Vec<NodeId>,
}

/// Specific type and payload of a scene element.
///
/// Marked `#[non_exhaustive]` to allow future extensions (e.g. Stickers, VectorPaths,
/// Adjustment Layers, Particles) without breaking downstream compatibility.
#[non_exhaustive]
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "kind", content = "data", rename_all = "snake_case")]
pub enum NodeKind {
    /// Text element.
    Text(TextNode),
    /// Vector shape element.
    Shape(ShapeNode),
    /// Bitmap image element.
    Image(ImageNode),
    /// Video clip element.
    Video(VideoNode),
    /// Audio element.
    Audio(AudioNode),
    /// Composite group element.
    Group(GroupNode),
}

impl NodeKind {
    /// Returns the human-readable type name of the node kind.
    pub fn type_name(&self) -> &'static str {
        match self {
            Self::Text(_) => "Text",
            Self::Shape(_) => "Shape",
            Self::Image(_) => "Image",
            Self::Video(_) => "Video",
            Self::Audio(_) => "Audio",
            Self::Group(_) => "Group",
        }
    }
}

/// Universal scene node representing any element placed on the canvas or timeline.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SceneNode {
    /// Stable unique identifier for this node.
    pub id: NodeId,
    /// Human-readable label (e.g. "Main Title", "Background Shape").
    pub name: String,
    /// Time interval in microseconds during which this node is active within the scene.
    pub time_range: TimeRange,
    /// Optional track identifier if this node is placed on a timeline track.
    pub track_id: Option<TrackId>,
    /// Optional parent group node identifier.
    pub parent_id: Option<NodeId>,
    /// Spatial 2D transformation (position, size, scale, rotation, anchor).
    pub transform: Transform2D,
    /// Opacity / transparency (0.0 = transparent, 1.0 = opaque, animatable).
    pub opacity: Animatable<f64>,
    /// Layer blend mode.
    pub blend_mode: BlendMode,
    /// Whether the node is visible on the canvas.
    pub is_visible: bool,
    /// Whether the node is locked against interactive pointer modifications.
    pub is_locked: bool,
    /// Vertical stacking order within the scene or track.
    pub z_index: i32,
    /// Specific node payload (text, shape, media, group).
    pub kind: NodeKind,
}

impl SceneNode {
    /// Creates a new text node.
    pub fn new_text(
        id: impl Into<NodeId>,
        name: impl Into<String>,
        time_range: TimeRange,
        transform: Transform2D,
        text_data: TextNode,
    ) -> Self {
        Self {
            id: id.into(),
            name: name.into(),
            time_range,
            track_id: None,
            parent_id: None,
            transform,
            opacity: Animatable::from_static(1.0),
            blend_mode: BlendMode::Normal,
            is_visible: true,
            is_locked: false,
            z_index: 0,
            kind: NodeKind::Text(text_data),
        }
    }

    /// Creates a new shape node.
    pub fn new_shape(
        id: impl Into<NodeId>,
        name: impl Into<String>,
        time_range: TimeRange,
        transform: Transform2D,
        shape_data: ShapeNode,
    ) -> Self {
        Self {
            id: id.into(),
            name: name.into(),
            time_range,
            track_id: None,
            parent_id: None,
            transform,
            opacity: Animatable::from_static(1.0),
            blend_mode: BlendMode::Normal,
            is_visible: true,
            is_locked: false,
            z_index: 0,
            kind: NodeKind::Shape(shape_data),
        }
    }

    /// Creates a new image node.
    pub fn new_image(
        id: impl Into<NodeId>,
        name: impl Into<String>,
        time_range: TimeRange,
        transform: Transform2D,
        image_data: ImageNode,
    ) -> Self {
        Self {
            id: id.into(),
            name: name.into(),
            time_range,
            track_id: None,
            parent_id: None,
            transform,
            opacity: Animatable::from_static(1.0),
            blend_mode: BlendMode::Normal,
            is_visible: true,
            is_locked: false,
            z_index: 0,
            kind: NodeKind::Image(image_data),
        }
    }
}
