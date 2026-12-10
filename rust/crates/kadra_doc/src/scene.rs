//! Scene and Page container representing a spatial canvas and temporal timeline slice.

use crate::id::{NodeId, SceneId, TrackId};
use crate::node::{NodeKind, SceneNode};
use crate::time::TimeMicros;
use crate::track::Track;
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, HashSet};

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

    /// Returns the deterministic `(track_z_index, track_idx)` sort key for an optional track ID.
    ///
    /// Nodes without a track (or referencing an unknown track) receive `(0, usize::MAX)`.
    pub fn track_sort_key(&self, track_id: Option<&TrackId>) -> (i32, usize) {
        if let Some(tid) = track_id {
            if let Some((idx, trk)) = self.tracks.iter().enumerate().find(|(_, t)| &t.id == tid) {
                return (trk.z_index, idx);
            }
        }
        (0, usize::MAX)
    }

    /// Returns indices of root-level nodes in deterministic ascending composition order
    /// `(track_z_index, track_idx, node.z_index, node_idx)`.
    ///
    /// Nodes with a dangling `parent_id` (parent missing from `self.nodes`) are safely
    /// treated as root nodes so they are never silently dropped.
    pub fn ordered_root_indices(&self) -> Vec<usize> {
        let existing_ids: HashSet<&NodeId> = self.nodes.iter().map(|n| &n.id).collect();
        let mut roots: Vec<usize> = self
            .nodes
            .iter()
            .enumerate()
            .filter(|(_, n)| match &n.parent_id {
                None => true,
                Some(pid) => !existing_ids.contains(pid),
            })
            .map(|(idx, _)| idx)
            .collect();

        roots.sort_by_key(|&idx| {
            let node = &self.nodes[idx];
            let (tz, tidx) = self.track_sort_key(node.track_id.as_ref());
            (tz, tidx, node.z_index, idx)
        });
        roots
    }

    /// Returns indices of root-level nodes belonging to a specific `track_id` scope,
    /// sorted ascending by `(node.z_index, node_idx)`.
    pub fn ordered_root_indices_for_track(&self, track_id: Option<&TrackId>) -> Vec<usize> {
        let existing_ids: HashSet<&NodeId> = self.nodes.iter().map(|n| &n.id).collect();
        let mut siblings: Vec<usize> = self
            .nodes
            .iter()
            .enumerate()
            .filter(|(_, n)| {
                let is_root = match &n.parent_id {
                    None => true,
                    Some(pid) => !existing_ids.contains(pid),
                };
                is_root && n.track_id.as_ref() == track_id
            })
            .map(|(idx, _)| idx)
            .collect();

        siblings.sort_by_key(|&idx| (self.nodes[idx].z_index, idx));
        siblings
    }

    /// Returns indices of direct children of `parent_id` in deterministic ascending
    /// composition order `(child.z_index, position_in_group_children_ids, node_idx)`.
    pub fn ordered_children_indices(&self, parent_id: &NodeId) -> Vec<usize> {
        let mut child_pos: HashMap<&NodeId, usize> = HashMap::new();
        if let Some(parent) = self.find_node(parent_id) {
            if let NodeKind::Group(ref grp) = parent.kind {
                for (pos, cid) in grp.children_ids.iter().enumerate() {
                    child_pos.entry(cid).or_insert(pos);
                }
            }
        }

        let mut children: Vec<usize> = self
            .nodes
            .iter()
            .enumerate()
            .filter(|(_, n)| n.parent_id.as_ref() == Some(parent_id))
            .map(|(idx, _)| idx)
            .collect();

        children.sort_by_key(|&idx| {
            let node = &self.nodes[idx];
            let pos = child_pos.get(&node.id).copied().unwrap_or(usize::MAX);
            (node.z_index, pos, idx)
        });
        children
    }

    /// Returns all node indices in `self.nodes` ordered bottom-to-top according to
    /// Kadra's canonical deterministic hierarchical composition order.
    ///
    /// - Root nodes are ordered by `(track_z_index, track_idx, node.z_index, node_idx)`.
    /// - Group nodes emit their descendants recursively at the group's slot, ordered by
    ///   `(child.z_index, group_children_ids_pos, child_node_idx)`.
    /// - Guarded with a `visited` set so malformed cyclic hierarchies terminate safely.
    pub fn composition_order_indices(&self) -> Vec<usize> {
        let mut result = Vec::with_capacity(self.nodes.len());
        let mut visited: HashSet<&NodeId> = HashSet::with_capacity(self.nodes.len());

        let roots = self.ordered_root_indices();
        for root_idx in roots {
            self.visit_composition_node(root_idx, &mut visited, &mut result);
        }

        // Safety fallback: include any unreachable cyclic nodes deterministically
        if result.len() < self.nodes.len() {
            let mut remaining: Vec<usize> = self
                .nodes
                .iter()
                .enumerate()
                .filter(|(_, n)| !visited.contains(&n.id))
                .map(|(idx, _)| idx)
                .collect();
            remaining.sort_by_key(|&idx| {
                let node = &self.nodes[idx];
                let (tz, tidx) = self.track_sort_key(node.track_id.as_ref());
                (tz, tidx, node.z_index, idx)
            });
            for idx in remaining {
                if visited.insert(&self.nodes[idx].id) {
                    result.push(idx);
                }
            }
        }

        result
    }

    fn visit_composition_node<'a>(
        &'a self,
        node_idx: usize,
        visited: &mut HashSet<&'a NodeId>,
        out: &mut Vec<usize>,
    ) {
        let node = &self.nodes[node_idx];
        if !visited.insert(&node.id) {
            return;
        }
        out.push(node_idx);

        let children = self.ordered_children_indices(&node.id);
        for child_idx in children {
            self.visit_composition_node(child_idx, visited, out);
        }
    }
}
