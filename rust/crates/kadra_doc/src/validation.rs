//! Structural validation and integrity rules for the Kadra document model.

use crate::anim::{Animatable, Keyframe};
use crate::node::{NodeKind, SceneNode};
use crate::project::{Project, CURRENT_SCHEMA_VERSION};
use crate::scene::Scene;
use crate::spec::CanvasSpec;
use crate::time::TimeRange;
use crate::transform::Transform2D;
use std::collections::HashSet;
use std::fmt;

/// Errors emitted when a document or schema model fails integrity validation.
#[derive(Debug, Clone, PartialEq)]
pub enum ValidationError {
    /// Schema version is unsupported by this version of Kadra.
    UnsupportedSchemaVersion {
        /// Document's declared schema version.
        version: u32,
        /// Maximum version supported by this build.
        max_supported: u32,
    },
    /// Canvas has zero or invalid dimensions.
    InvalidCanvasDimensions {
        /// Width in pixels.
        width: u32,
        /// Height in pixels.
        height: u32,
    },
    /// Frame rate is invalid (zero numerator or denominator).
    InvalidFrameRate {
        /// Frame rate numerator.
        numerator: u32,
        /// Frame rate denominator.
        denominator: u32,
    },
    /// Time range has negative start or non-positive duration.
    InvalidTimeRange {
        /// Entity or context description.
        context: String,
        /// Reason for failure.
        reason: String,
    },
    /// Numerical property contains NaN or Infinity.
    NonFiniteNumber {
        /// Context or property path where the non-finite number occurred.
        field: String,
    },
    /// Two or more entities share the same identifier.
    DuplicateId {
        /// Colliding identifier.
        id: String,
        /// Category of entity.
        entity_type: &'static str,
    },
    /// An entity references a non-existent entity.
    DanglingReference {
        /// ID that was referenced but not found.
        reference_id: String,
        /// Category of target entity.
        entity_type: &'static str,
    },
    /// Cyclic parent-child relationship detected.
    CyclicHierarchy {
        /// Node ID where the cycle was detected.
        node_id: String,
    },
    /// Keyframe timing or ordering is invalid.
    InvalidKeyframes {
        /// Context or property path.
        field: String,
        /// Reason for failure.
        reason: String,
    },
    /// General structural constraint violation.
    ConstraintViolation {
        /// Description of the violation.
        description: String,
    },
}

impl fmt::Display for ValidationError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::UnsupportedSchemaVersion {
                version,
                max_supported,
            } => {
                write!(
                    f,
                    "Schema version {} is not supported (highest supported is {})",
                    version, max_supported
                )
            }
            Self::InvalidCanvasDimensions { width, height } => {
                write!(
                    f,
                    "Invalid canvas dimensions {}x{} (must be > 0)",
                    width, height
                )
            }
            Self::InvalidFrameRate {
                numerator,
                denominator,
            } => {
                write!(
                    f,
                    "Invalid frame rate {}/{} (must be > 0)",
                    numerator, denominator
                )
            }
            Self::InvalidTimeRange { context, reason } => {
                write!(f, "Invalid time range for {}: {}", context, reason)
            }
            Self::NonFiniteNumber { field } => {
                write!(
                    f,
                    "Non-finite number (NaN or Infinity) detected in '{}'",
                    field
                )
            }
            Self::DuplicateId { id, entity_type } => {
                write!(f, "Duplicate {} ID '{}'", entity_type, id)
            }
            Self::DanglingReference {
                reference_id,
                entity_type,
            } => {
                write!(
                    f,
                    "Dangling reference to {} '{}'",
                    entity_type, reference_id
                )
            }
            Self::CyclicHierarchy { node_id } => {
                write!(
                    f,
                    "Cyclic parent-child hierarchy detected at node '{}'",
                    node_id
                )
            }
            Self::InvalidKeyframes { field, reason } => {
                write!(f, "Invalid keyframes in '{}': {}", field, reason)
            }
            Self::ConstraintViolation { description } => {
                write!(f, "Constraint violation: {}", description)
            }
        }
    }
}

impl std::error::Error for ValidationError {}

/// Trait implemented by document types that can validate their internal consistency.
pub trait Validate {
    /// Validates internal consistency, returning `Ok(())` on success.
    fn validate(&self) -> Result<(), ValidationError>;
}

impl Validate for CanvasSpec {
    fn validate(&self) -> Result<(), ValidationError> {
        if self.width == 0 || self.height == 0 {
            return Err(ValidationError::InvalidCanvasDimensions {
                width: self.width,
                height: self.height,
            });
        }
        if self.frame_rate.numerator == 0 || self.frame_rate.denominator == 0 {
            return Err(ValidationError::InvalidFrameRate {
                numerator: self.frame_rate.numerator,
                denominator: self.frame_rate.denominator,
            });
        }
        Ok(())
    }
}

impl Validate for TimeRange {
    fn validate(&self) -> Result<(), ValidationError> {
        if self.start.0 < 0 {
            return Err(ValidationError::InvalidTimeRange {
                context: "TimeRange".to_string(),
                reason: format!("Start time {} cannot be negative", self.start),
            });
        }
        if self.duration.0 < 0 {
            return Err(ValidationError::InvalidTimeRange {
                context: "TimeRange".to_string(),
                reason: format!("Duration {} cannot be negative", self.duration),
            });
        }
        Ok(())
    }
}

fn check_finite_f64(val: f64, field_name: &str) -> Result<(), ValidationError> {
    if !val.is_finite() {
        Err(ValidationError::NonFiniteNumber {
            field: field_name.to_string(),
        })
    } else {
        Ok(())
    }
}

fn validate_animatable_f64(
    anim: &Animatable<f64>,
    field_name: &str,
) -> Result<(), ValidationError> {
    match anim {
        Animatable::Static { value } => check_finite_f64(*value, field_name),
        Animatable::Keyframed { keyframes } => {
            validate_keyframes_sequence(keyframes, field_name, |val, name| {
                check_finite_f64(*val, name)
            })
        }
    }
}

fn validate_keyframes_sequence<T>(
    keyframes: &[Keyframe<T>],
    field_name: &str,
    validate_val: impl Fn(&T, &str) -> Result<(), ValidationError>,
) -> Result<(), ValidationError> {
    let mut prev_time = None;
    for (idx, kf) in keyframes.iter().enumerate() {
        if kf.time.0 < 0 {
            return Err(ValidationError::InvalidKeyframes {
                field: field_name.to_string(),
                reason: format!("Keyframe {} has negative timestamp {}", idx, kf.time),
            });
        }
        if let Some(prev) = prev_time {
            if kf.time < prev {
                return Err(ValidationError::InvalidKeyframes {
                    field: field_name.to_string(),
                    reason: format!(
                        "Keyframe {} time {} is earlier than previous time {}",
                        idx, kf.time, prev
                    ),
                });
            }
        }
        if !kf.easing.is_finite() {
            return Err(ValidationError::NonFiniteNumber {
                field: format!("{}[{}].easing", field_name, idx),
            });
        }
        validate_val(&kf.value, &format!("{}[{}].value", field_name, idx))?;
        prev_time = Some(kf.time);
    }
    Ok(())
}

impl Validate for Transform2D {
    fn validate(&self) -> Result<(), ValidationError> {
        check_finite_f64(self.anchor.x, "anchor.x")?;
        check_finite_f64(self.anchor.y, "anchor.y")?;
        check_finite_f64(self.size.width, "size.width")?;
        check_finite_f64(self.size.height, "size.height")?;

        match &self.position {
            Animatable::Static { value } => {
                check_finite_f64(value.x, "position.x")?;
                check_finite_f64(value.y, "position.y")?;
            }
            Animatable::Keyframed { keyframes } => {
                validate_keyframes_sequence(keyframes, "position", |pt, name| {
                    check_finite_f64(pt.x, &format!("{}.x", name))?;
                    check_finite_f64(pt.y, &format!("{}.y", name))
                })?;
            }
        }

        match &self.scale {
            Animatable::Static { value } => {
                check_finite_f64(value.x, "scale.x")?;
                check_finite_f64(value.y, "scale.y")?;
            }
            Animatable::Keyframed { keyframes } => {
                validate_keyframes_sequence(keyframes, "scale", |scale, name| {
                    check_finite_f64(scale.x, &format!("{}.x", name))?;
                    check_finite_f64(scale.y, &format!("{}.y", name))
                })?;
            }
        }

        validate_animatable_f64(&self.rotation_deg, "rotation_deg")?;
        Ok(())
    }
}

impl Validate for SceneNode {
    fn validate(&self) -> Result<(), ValidationError> {
        self.time_range.validate()?;
        self.transform.validate()?;
        validate_animatable_f64(&self.opacity, "opacity")?;

        // Validate payload-specific fields
        match &self.kind {
            NodeKind::Text(t) => {
                check_finite_f64(t.font_size, "text.font_size")?;
                check_finite_f64(t.letter_spacing, "text.letter_spacing")?;
                check_finite_f64(t.line_height, "text.line_height")?;
            }
            NodeKind::Shape(s) => {
                if let Some(stroke) = &s.stroke {
                    check_finite_f64(stroke.width, "shape.stroke.width")?;
                }
                match &s.shape_type {
                    crate::node::ShapeType::RoundedRectangle { corner_radius } => {
                        check_finite_f64(*corner_radius, "shape.corner_radius")?;
                    }
                    crate::node::ShapeType::Polygon { sides } => {
                        if *sides < 3 {
                            return Err(ValidationError::ConstraintViolation {
                                description: format!("Polygon sides must be >= 3, found {}", sides),
                            });
                        }
                    }
                    crate::node::ShapeType::Star {
                        points,
                        inner_radius_ratio,
                    } => {
                        if *points < 3 {
                            return Err(ValidationError::ConstraintViolation {
                                description: format!("Star points must be >= 3, found {}", points),
                            });
                        }
                        check_finite_f64(*inner_radius_ratio, "shape.star.inner_radius_ratio")?;
                    }
                    _ => {}
                }
            }
            NodeKind::Video(v) => {
                check_finite_f64(v.speed, "video.speed")?;
                validate_animatable_f64(&v.volume, "video.volume")?;
                if v.source_in_us.0 < 0 {
                    return Err(ValidationError::InvalidTimeRange {
                        context: format!("video node '{}'", self.id),
                        reason: format!("source_in_us cannot be negative: {}", v.source_in_us),
                    });
                }
            }
            NodeKind::Audio(a) => {
                check_finite_f64(a.speed, "audio.speed")?;
                validate_animatable_f64(&a.volume, "audio.volume")?;
                if a.source_in_us.0 < 0 {
                    return Err(ValidationError::InvalidTimeRange {
                        context: format!("audio node '{}'", self.id),
                        reason: format!("source_in_us cannot be negative: {}", a.source_in_us),
                    });
                }
            }
            NodeKind::Image(_) | NodeKind::Group(_) => {}
        }

        Ok(())
    }
}

impl Validate for Scene {
    fn validate(&self) -> Result<(), ValidationError> {
        if self.duration.0 < 0 {
            return Err(ValidationError::InvalidTimeRange {
                context: format!("Scene '{}'", self.id),
                reason: format!("Scene duration {} cannot be negative", self.duration),
            });
        }

        // Check track ID uniqueness within scene
        let mut track_ids = HashSet::new();
        for track in &self.tracks {
            if !track_ids.insert(track.id.as_str()) {
                return Err(ValidationError::DuplicateId {
                    id: track.id.0.clone(),
                    entity_type: "Track",
                });
            }
            validate_animatable_f64(&track.volume, "track.volume")?;
        }

        // Check node ID uniqueness within scene
        let mut node_ids = HashSet::new();
        for node in &self.nodes {
            if !node_ids.insert(node.id.as_str()) {
                return Err(ValidationError::DuplicateId {
                    id: node.id.0.clone(),
                    entity_type: "SceneNode",
                });
            }
            node.validate()?;

            // Validate track reference if present
            if let Some(track_id) = &node.track_id {
                if !track_ids.contains(track_id.as_str()) {
                    return Err(ValidationError::DanglingReference {
                        reference_id: track_id.0.clone(),
                        entity_type: "Track",
                    });
                }
            }
        }

        // Validate hierarchy and cycle detection
        for node in &self.nodes {
            if let Some(parent_id) = &node.parent_id {
                if parent_id == &node.id {
                    return Err(ValidationError::CyclicHierarchy {
                        node_id: node.id.0.clone(),
                    });
                }
                if !node_ids.contains(parent_id.as_str()) {
                    return Err(ValidationError::DanglingReference {
                        reference_id: parent_id.0.clone(),
                        entity_type: "SceneNode (parent)",
                    });
                }

                // Detect cycles by traversing upwards
                let mut visited = HashSet::new();
                visited.insert(node.id.as_str());
                let mut current_parent = Some(parent_id);
                while let Some(pid) = current_parent {
                    if visited.contains(pid.as_str()) {
                        return Err(ValidationError::CyclicHierarchy {
                            node_id: pid.0.clone(),
                        });
                    }
                    visited.insert(pid.as_str());
                    current_parent = self
                        .nodes
                        .iter()
                        .find(|n| &n.id == pid)
                        .and_then(|n| n.parent_id.as_ref());
                }
            }
        }

        Ok(())
    }
}

impl Validate for Project {
    fn validate(&self) -> Result<(), ValidationError> {
        if self.schema_version == 0 || self.schema_version > CURRENT_SCHEMA_VERSION {
            return Err(ValidationError::UnsupportedSchemaVersion {
                version: self.schema_version,
                max_supported: CURRENT_SCHEMA_VERSION,
            });
        }

        self.settings.validate()?;

        // Check asset ID uniqueness
        let mut asset_ids = HashSet::new();
        for asset in &self.assets {
            if !asset_ids.insert(asset.id.as_str()) {
                return Err(ValidationError::DuplicateId {
                    id: asset.id.0.clone(),
                    entity_type: "AssetEntry",
                });
            }
        }

        // Check scene ID uniqueness and validate scenes
        let mut scene_ids = HashSet::new();
        for scene in &self.scenes {
            if !scene_ids.insert(scene.id.as_str()) {
                return Err(ValidationError::DuplicateId {
                    id: scene.id.0.clone(),
                    entity_type: "Scene",
                });
            }
            scene.validate()?;

            // Verify asset references in nodes
            for node in &scene.nodes {
                match &node.kind {
                    NodeKind::Image(img) if !asset_ids.contains(img.asset_id.as_str()) => {
                        return Err(ValidationError::DanglingReference {
                            reference_id: img.asset_id.0.clone(),
                            entity_type: "AssetEntry",
                        });
                    }
                    NodeKind::Video(vid) if !asset_ids.contains(vid.asset_id.as_str()) => {
                        return Err(ValidationError::DanglingReference {
                            reference_id: vid.asset_id.0.clone(),
                            entity_type: "AssetEntry",
                        });
                    }
                    NodeKind::Audio(aud) if !asset_ids.contains(aud.asset_id.as_str()) => {
                        return Err(ValidationError::DanglingReference {
                            reference_id: aud.asset_id.0.clone(),
                            entity_type: "AssetEntry",
                        });
                    }
                    _ => {}
                }
            }
        }

        Ok(())
    }
}
