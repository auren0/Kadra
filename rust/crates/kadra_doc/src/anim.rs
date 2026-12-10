//! Animatable property representations and keyframing primitives.

use crate::time::TimeMicros;
use serde::{Deserialize, Serialize};

/// Easing functions for keyframe property interpolation.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, Default)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum EasingKind {
    /// Constant rate linear interpolation.
    #[default]
    Linear,
    /// Smooth acceleration from rest.
    EaseIn,
    /// Smooth deceleration to rest.
    EaseOut,
    /// Smooth acceleration and deceleration.
    EaseInOut,
    /// Step function (holds value until the next keyframe).
    Step,
    /// Custom cubic-bezier timing curve with two control points (x1, y1, x2, y2).
    CubicBezier { x1: f64, y1: f64, x2: f64, y2: f64 },
    /// Damped harmonic spring physics.
    Spring { stiffness: f64, damping: f64 },
}

impl EasingKind {
    /// Returns true if all numerical parameters in the easing curve are finite.
    pub fn is_finite(&self) -> bool {
        match self {
            Self::Linear | Self::EaseIn | Self::EaseOut | Self::EaseInOut | Self::Step => true,
            Self::CubicBezier { x1, y1, x2, y2 } => {
                x1.is_finite() && y1.is_finite() && x2.is_finite() && y2.is_finite()
            }
            Self::Spring { stiffness, damping } => stiffness.is_finite() && damping.is_finite(),
        }
    }
}

/// A single animated keyframe defining a value at a specific timestamp.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Keyframe<T> {
    /// Timestamp of this keyframe in microseconds.
    pub time: TimeMicros,
    /// Value at this keyframe.
    pub value: T,
    /// Easing curve leading into the next keyframe.
    pub easing: EasingKind,
}

impl<T> Keyframe<T> {
    /// Creates a keyframe with linear easing.
    pub fn linear(time: TimeMicros, value: T) -> Self {
        Self {
            time,
            value,
            easing: EasingKind::Linear,
        }
    }

    /// Creates a keyframe with specified easing.
    pub fn new(time: TimeMicros, value: T, easing: EasingKind) -> Self {
        Self {
            time,
            value,
            easing,
        }
    }
}

/// A property that can either hold a static value or an animated sequence of keyframes.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum Animatable<T> {
    /// Static, unvarying property value.
    Static {
        /// Static value.
        value: T,
    },
    /// Animated property driven by time-ordered keyframes.
    Keyframed {
        /// Ordered keyframes.
        keyframes: Vec<Keyframe<T>>,
    },
}

impl<T> Animatable<T> {
    /// Creates an animatable property with a static value.
    pub fn from_static(value: T) -> Self {
        Self::Static { value }
    }

    /// Creates an animatable property with keyframes.
    pub fn from_keyframes(keyframes: Vec<Keyframe<T>>) -> Self {
        Self::Keyframed { keyframes }
    }

    /// Returns true if this property is static.
    pub fn is_static(&self) -> bool {
        matches!(self, Self::Static { .. })
    }

    /// Returns true if this property is driven by keyframes.
    pub fn is_keyframed(&self) -> bool {
        matches!(self, Self::Keyframed { .. })
    }

    /// Returns a reference to the static value, if static.
    pub fn static_value(&self) -> Option<&T> {
        match self {
            Self::Static { value } => Some(value),
            Self::Keyframed { .. } => None,
        }
    }

    /// Returns a mutable reference to the static value, if static.
    pub fn static_value_mut(&mut self) -> Option<&mut T> {
        match self {
            Self::Static { value } => Some(value),
            Self::Keyframed { .. } => None,
        }
    }

    /// Returns a slice of keyframes, if keyframed.
    pub fn keyframes(&self) -> Option<&[Keyframe<T>]> {
        match self {
            Self::Static { .. } => None,
            Self::Keyframed { keyframes } => Some(keyframes.as_slice()),
        }
    }
}

impl<T: Default> Default for Animatable<T> {
    fn default() -> Self {
        Self::Static {
            value: T::default(),
        }
    }
}

impl<T> From<T> for Animatable<T> {
    fn from(value: T) -> Self {
        Self::Static { value }
    }
}
