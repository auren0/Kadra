//! Timeline track definitions for video, audio, and visual overlays.

use crate::anim::Animatable;
use crate::id::TrackId;
use serde::{Deserialize, Serialize};

/// Semantic kind of timeline track.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TrackKind {
    /// Primary video track (the baseline video spine in timeline editing).
    VideoPrimary,
    /// Visual overlay track (B-roll, text titles, shapes, stickers, picture-in-picture).
    VisualOverlay,
    /// Audio track (background music, sound effects, voiceover, extracted audio).
    Audio,
    /// Subtitles and caption track.
    Caption,
}

impl TrackKind {
    /// Returns true if this track hosts visual elements.
    pub fn is_visual(&self) -> bool {
        matches!(
            self,
            Self::VideoPrimary | Self::VisualOverlay | Self::Caption
        )
    }

    /// Returns true if this track hosts audio.
    pub fn is_audio(&self) -> bool {
        matches!(self, Self::Audio)
    }
}

/// A timeline track that groups and layers visual or audio nodes.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Track {
    /// Unique identifier for this track.
    pub id: TrackId,
    /// Human-readable label (e.g. "Main Video", "Music", "Overlay 1").
    pub name: String,
    /// Functional type of track.
    pub kind: TrackKind,
    /// Whether audio from this track is muted.
    pub is_muted: bool,
    /// Whether this track is locked against accidental user edits.
    pub is_locked: bool,
    /// Whether visual elements on this track are visible.
    pub is_visible: bool,
    /// Master track volume level (1.0 = 100%, animatable).
    pub volume: Animatable<f64>,
    /// Visual stacking layer order (higher z-index renders on top).
    pub z_index: i32,
}

impl Track {
    /// Creates a new track with default settings.
    pub fn new(
        id: impl Into<TrackId>,
        name: impl Into<String>,
        kind: TrackKind,
        z_index: i32,
    ) -> Self {
        Self {
            id: id.into(),
            name: name.into(),
            kind,
            is_muted: false,
            is_locked: false,
            is_visible: true,
            volume: Animatable::from_static(1.0),
            z_index,
        }
    }
}
