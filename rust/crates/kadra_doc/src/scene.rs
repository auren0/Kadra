//! Scene and Page container representing a spatial canvas and temporal timeline slice.

use crate::id::{NodeId, SceneId, TrackId};
use crate::node::SceneNode;
use crate::time::TimeMicros;
use crate::track::Track;
use serde::{Deserialize, Serialize};

/// A Scene represents a single artboard page (in graphic design mode)
/// or a temporal scene/cut (in video editing mode).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Scene {
    /// Stable unique identifier for this scene.
    pub id: SceneId,
    /// Human-readable title (e.g. "Page 1", "Scene Intro").
    pub name: String,
    /// Scene duration in microseconds.
    pub duration: TimeMicros,
    /// Ordered collection of timeline tracks.
    pub tracks: Vec<Track>,
    /// Collection of spatial nodes residing on this scene's canvas or tracks.
    pub nodes: Vec<SceneNode>,
}

impl Scene {
    /// Creates a new scene with specified ID, name, and duration.
    pub fn new(id: impl Into<SceneId>, name: impl Into<String>, duration: TimeMicros) -> Self {
        Self {
            id: id.into(),
            name: name.into(),
            duration,
            tracks: Vec::new(),
            nodes: Vec::new(),
        }
    }

    /// Appends a node to the scene.
    pub fn add_node(&mut self, node: SceneNode) {
        self.nodes.push(node);
    }

    /// Finds a node by ID.
    pub fn find_node(&self, id: &NodeId) -> Option<&SceneNode> {
        self.nodes.iter().find(|n| &n.id == id)
    }

    /// Finds a mutable reference to a node by ID.
    pub fn find_node_mut(&mut self, id: &NodeId) -> Option<&mut SceneNode> {
        self.nodes.iter_mut().find(|n| &n.id == id)
    }

    /// Removes a node by ID, returning it if found.
    pub fn remove_node(&mut self, id: &NodeId) -> Option<SceneNode> {
        if let Some(pos) = self.nodes.iter().position(|n| &n.id == id) {
            Some(self.nodes.remove(pos))
        } else {
            None
        }
    }

    /// Appends a track to the scene.
    pub fn add_track(&mut self, track: Track) {
        self.tracks.push(track);
    }

    /// Finds a track by ID.
    pub fn find_track(&self, id: &TrackId) -> Option<&Track> {
        self.tracks.iter().find(|t| &t.id == id)
    }

    /// Finds a mutable reference to a track by ID.
    pub fn find_track_mut(&mut self, id: &TrackId) -> Option<&mut Track> {
        self.tracks.iter_mut().find(|t| &t.id == id)
    }

    /// Finds the index of a node by ID.
    pub fn find_node_index(&self, id: &NodeId) -> Option<usize> {
        self.nodes.iter().position(|n| &n.id == id)
    }

    /// Finds the index of a track by ID.
    pub fn find_track_index(&self, id: &TrackId) -> Option<usize> {
        self.tracks.iter().position(|t| &t.id == id)
    }
}
