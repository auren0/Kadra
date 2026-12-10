//! Hit-testing and spatial bounds computation for 2D scenes.

use crate::geometry::Rect;
use crate::scene_graph::resolve_hierarchy;
use crate::text::FontManager;
use kadra_doc::{
    NodeId, NodeKind, Point2D, Scene, SceneNode, ShapeType, TimeMicros, Track, TrackId,
};
use std::collections::HashMap;

/// Result of a hit-test query targeting a scene node.
#[derive(Debug, Clone, PartialEq)]
pub struct HitTestResult {
    /// Identifier of the struck node.
    pub node_id: NodeId,
    /// Hit location in the node's local coordinate space.
    pub local_point: Point2D,
    /// Axis-aligned bounding box of the node in canvas space.
    pub world_bounds: Rect,
}

/// Resolved spatial bounds and geometry metadata of a scene node in world canvas coordinates.
#[derive(Debug, Clone, PartialEq)]
pub struct NodeBoundsInfo {
    /// Identifier of the node.
    pub node_id: NodeId,
    /// Parent node identifier if nested within a group.
    pub parent_id: Option<NodeId>,
    /// Whether the node is visible at the queried timestamp.
    pub is_visible: bool,
    /// Whether the node itself has `is_locked = true`.
    pub is_locked: bool,
    /// Computed effective lock state accounting for the node and all ancestor groups.
    pub effective_locked: bool,
    /// Layer sorting z-index.
    pub z_index: i32,
    /// Axis-aligned bounding box in canvas coordinates.
    pub aabb: Rect,
    /// Four transformed corner points: [Top-Left, Top-Right, Bottom-Right, Bottom-Left].
    pub corners: [Point2D; 4],
    /// Geometric center point in canvas space.
    pub center: Point2D,
    /// Net rotation in degrees.
    pub rotation_deg: f64,
}

/// Hit-tests a point in canvas space against the scene graph, returning the topmost visual node struck.
///
/// Accounts for:
/// - Nested group transforms (translation, scale, rotation, anchor).
/// - Layer ordering and track/node z-index (evaluates top-most elements first).
/// - Visibility filtering (hidden nodes or transparent parents are skipped unless `include_invisible` is true).
/// - Locked state (locked nodes cannot be struck).
/// - Exact geometry shapes (axis-aligned/rotated rectangles, ellipses).
pub fn hit_test(
    scene: &Scene,
    point: Point2D,
    time: TimeMicros,
    include_invisible: bool,
) -> Option<HitTestResult> {
    hit_test_with_fonts(scene, point, time, include_invisible, None)
}

/// Hit-tests a point in canvas space using an optional [`FontManager`] so text nodes
/// resolve their `font_asset_id` and exact glyph metrics deterministically.
pub fn hit_test_with_fonts(
    scene: &Scene,
    point: Point2D,
    time: TimeMicros,
    include_invisible: bool,
    mut font_manager: Option<&mut FontManager>,
) -> Option<HitTestResult> {
    let track_map: HashMap<&TrackId, &Track> =
        scene.tracks.iter().map(|trk| (&trk.id, trk)).collect();

    let node_map: HashMap<&NodeId, (&kadra_doc::SceneNode, usize)> = scene
        .nodes
        .iter()
        .enumerate()
        .map(|(idx, n)| (&n.id, (n, idx)))
        .collect();

    // Evaluate front-to-back in exact reverse of canonical bottom-to-top composition order
    for node_idx in scene.composition_order_indices().into_iter().rev() {
        let node = &scene.nodes[node_idx];

        if matches!(node.kind, NodeKind::Audio(_) | NodeKind::Group(_)) {
            continue;
        }

        if !node.time_range.contains(time) {
            continue;
        }

        if !node.is_visible && !include_invisible {
            continue;
        }

        if node.is_locked {
            continue;
        }

        if let Some(ref trk_id) = node.track_id {
            if let Some(trk) = track_map.get(trk_id) {
                if !trk.is_visible && !include_invisible {
                    continue;
                }
            }
        }

        let Ok(resolved) = resolve_hierarchy(node, &node_map, time, include_invisible) else {
            continue;
        };

        if resolved.effective_locked {
            continue;
        }

        if (!resolved.effective_visible || resolved.world_opacity <= 0.0) && !include_invisible {
            continue;
        }

        let world_transform = resolved.world_transform;
        let Some(inv_transform) = world_transform.inverse() else {
            continue;
        };

        let local_pt = inv_transform.transform_point(point);
        let (w, h) = resolve_node_dimensions(node, font_manager.as_deref_mut());

        let is_hit = match &node.kind {
            NodeKind::Shape(shape) => match shape.shape_type {
                ShapeType::Rectangle | ShapeType::RoundedRectangle { .. } => {
                    local_pt.x >= 0.0 && local_pt.x <= w && local_pt.y >= 0.0 && local_pt.y <= h
                }
                ShapeType::Ellipse => {
                    let rx = w / 2.0;
                    let ry = h / 2.0;
                    if rx > 0.0 && ry > 0.0 {
                        let dx = (local_pt.x - rx) / rx;
                        let dy = (local_pt.y - ry) / ry;
                        dx * dx + dy * dy <= 1.0
                    } else {
                        false
                    }
                }
                ShapeType::Polygon { .. } | ShapeType::Star { .. } => {
                    // Fast bounding box test for polygon and star shapes
                    local_pt.x >= 0.0 && local_pt.x <= w && local_pt.y >= 0.0 && local_pt.y <= h
                }
            },
            NodeKind::Text(_) | NodeKind::Image(_) | NodeKind::Video(_) => {
                local_pt.x >= 0.0 && local_pt.x <= w && local_pt.y >= 0.0 && local_pt.y <= h
            }
            NodeKind::Group(_) | NodeKind::Audio(_) => false,
            _ => false,
        };

        if is_hit {
            let corners = [
                world_transform.transform_point(Point2D::new(0.0, 0.0)),
                world_transform.transform_point(Point2D::new(w, 0.0)),
                world_transform.transform_point(Point2D::new(w, h)),
                world_transform.transform_point(Point2D::new(0.0, h)),
            ];
            let world_bounds = Rect::from_points(&corners);

            return Some(HitTestResult {
                node_id: node.id.clone(),
                local_point: local_pt,
                world_bounds,
            });
        }
    }

    None
}

/// Computes transformed canvas-space bounding boxes and geometry metadata for all visual nodes in a scene.
pub fn compute_scene_node_bounds(
    scene: &Scene,
    time: TimeMicros,
    include_invisible: bool,
) -> Vec<NodeBoundsInfo> {
    compute_scene_node_bounds_with_fonts(scene, time, include_invisible, None)
}

/// Computes transformed canvas-space bounding boxes using an optional [`FontManager`]
/// so styled text nodes accurately resolve their `font_asset_id` and layout dimensions.
pub fn compute_scene_node_bounds_with_fonts(
    scene: &Scene,
    time: TimeMicros,
    include_invisible: bool,
    mut font_manager: Option<&mut FontManager>,
) -> Vec<NodeBoundsInfo> {
    let node_map: HashMap<&NodeId, (&kadra_doc::SceneNode, usize)> = scene
        .nodes
        .iter()
        .enumerate()
        .map(|(idx, n)| (&n.id, (n, idx)))
        .collect();

    let mut result = Vec::new();

    for node_idx in scene.composition_order_indices() {
        let node = &scene.nodes[node_idx];
        if matches!(node.kind, NodeKind::Audio(_) | NodeKind::Group(_)) {
            continue;
        }

        if !node.time_range.contains(time) {
            continue;
        }

        if !node.is_visible && !include_invisible {
            continue;
        }

        let Ok(resolved) = resolve_hierarchy(node, &node_map, time, include_invisible) else {
            continue;
        };

        if (!resolved.effective_visible || resolved.world_opacity <= 0.0) && !include_invisible {
            continue;
        }

        let world_transform = resolved.world_transform;
        let (w, h) = resolve_node_dimensions(node, font_manager.as_deref_mut());

        let corners = [
            world_transform.transform_point(Point2D::new(0.0, 0.0)),
            world_transform.transform_point(Point2D::new(w, 0.0)),
            world_transform.transform_point(Point2D::new(w, h)),
            world_transform.transform_point(Point2D::new(0.0, h)),
        ];
        let aabb = Rect::from_points(&corners);
        let center = world_transform.transform_point(Point2D::new(w / 2.0, h / 2.0));
        let rotation_deg = world_transform.b.atan2(world_transform.a).to_degrees();

        result.push(NodeBoundsInfo {
            node_id: node.id.clone(),
            parent_id: node.parent_id.clone(),
            is_visible: resolved.effective_visible,
            is_locked: node.is_locked,
            effective_locked: resolved.effective_locked,
            z_index: node.z_index,
            aabb,
            corners,
            center,
            rotation_deg,
        });
    }

    result
}

/// Computes the effective width and height of a node, automatically measuring
/// styled text blocks using [`FontManager`] and `font_asset_id` when dimensions are
/// unconstrained or when shaped text overflows explicit height.
fn resolve_node_dimensions(node: &SceneNode, font_manager: Option<&mut FontManager>) -> (f64, f64) {
    let raw_w = node.transform.size.width;
    let raw_h = node.transform.size.height;

    if let NodeKind::Text(ref text_node) = node.kind {
        let mut fallback_fm;
        let fm: &mut FontManager = match font_manager {
            Some(existing) => existing,
            None => {
                fallback_fm = FontManager::new();
                &mut fallback_fm
            }
        };

        let resolved_font = fm.resolve_font(
            text_node.font_asset_id.as_ref(),
            &text_node.font_family,
            text_node.font_weight,
        );

        let params = crate::text::TextShapingParams {
            text: &text_node.text,
            font_family: &resolved_font.family,
            font_size: text_node.font_size,
            font_weight: resolved_font.weight,
            alignment: text_node.alignment,
            letter_spacing: text_node.letter_spacing,
            line_height: text_node.line_height,
            box_width: if raw_w > 0.0 { Some(raw_w) } else { None },
            box_height: if raw_h > 0.0 { Some(raw_h) } else { None },
        };

        if let Ok(shaped) = crate::text::TextShaper::shape(fm.font_system_mut(), &params) {
            let eff_w = if raw_w > 0.0 {
                raw_w.max(shaped.layout_width)
            } else {
                shaped.layout_width.max(10.0)
            };
            let eff_h = if raw_h > 0.0 {
                raw_h.max(shaped.layout_height)
            } else {
                shaped.layout_height.max(10.0)
            };
            return (eff_w, eff_h);
        }
    }

    (raw_w, raw_h)
}
