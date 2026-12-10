//! Scene graph preparation, visibility filtering, hierarchical transform resolution, and layer sorting.

use crate::command::DrawCommand;
use crate::error::RenderError;
use crate::eval::evaluate_animatable;
use crate::geometry::{Affine2D, Rect};
use crate::types::RenderContext;
use kadra_doc::{NodeId, NodeKind, Point2D, Scale2D, Scene, SceneNode, ShapeType, Track, TrackId};
use std::collections::{HashMap, HashSet};

/// Prepared node holding its resolved world transform and compounded opacity,
/// already ordered in canonical bottom-to-top composition order.
struct PreparedNode<'a> {
    node: &'a SceneNode,
    transform: Affine2D,
    opacity: f32,
}

/// Prepares and orders all active visual drawing commands from a `Scene`.
///
/// Resolves:
/// - Active time ranges at `context.options.time`.
/// - Track and node visibility settings.
/// - Hierarchical parent-group transforms (scale, rotation, translation, anchor).
/// - Hierarchical opacity compounding.
/// - Canonical deterministic hierarchical painter's order via [`Scene::composition_order_indices`].
pub fn prepare_scene(
    scene: &Scene,
    context: &RenderContext,
) -> Result<Vec<DrawCommand>, RenderError> {
    let mut commands = Vec::new();

    // 1. Initial background clear command
    commands.push(DrawCommand::Clear {
        color: context.background_color,
    });

    let time = context.options.time;
    let draw_invisible = context.options.draw_invisible_nodes;

    // Index tracks for quick visibility lookup
    let track_map: HashMap<&TrackId, &Track> =
        scene.tracks.iter().map(|trk| (&trk.id, trk)).collect();

    // Index nodes for hierarchical parent lookup: node_id -> (&SceneNode, node_index)
    let node_map: HashMap<&NodeId, (&SceneNode, usize)> = scene
        .nodes
        .iter()
        .enumerate()
        .map(|(idx, n)| (&n.id, (n, idx)))
        .collect();

    // Global scale factor from render options (e.g. 2.0 for HiDPI/Retina or thumbnail)
    let global_scale = if (context.options.scale_factor - 1.0).abs() > f64::EPSILON {
        Affine2D::from_scale(context.options.scale_factor, context.options.scale_factor)
    } else {
        Affine2D::IDENTITY
    };

    let mut prepared_nodes = Vec::new();

    // Traverse in canonical deterministic hierarchical composition order (bottom-to-top)
    for node_idx in scene.composition_order_indices() {
        let node = &scene.nodes[node_idx];

        // Audio nodes do not draw visual canvas pixels
        if matches!(node.kind, NodeKind::Audio(_)) {
            continue;
        }

        // Group nodes themselves do not draw pixels; their children inherit group transforms
        if matches!(node.kind, NodeKind::Group(_)) {
            continue;
        }

        // Filter by time range
        if !node.time_range.contains(time) {
            continue;
        }

        // Filter by node visibility
        if !node.is_visible && !draw_invisible {
            continue;
        }

        // Filter by track visibility
        if let Some(ref trk_id) = node.track_id {
            if let Some(trk) = track_map.get(trk_id) {
                if !trk.is_visible && !draw_invisible {
                    continue;
                }
            }
        }

        // Resolve hierarchical transformations, opacity, visibility, and lock by climbing parent chain
        let resolved = resolve_hierarchy(node, &node_map, time, draw_invisible)?;

        // If parent chain rendered this node invisible, skip.
        // Note: effective_locked intentionally does NOT affect visual rendering.
        if (!resolved.effective_visible || resolved.world_opacity <= 0.0) && !draw_invisible {
            continue;
        }

        // Combine with global scale
        let final_transform = global_scale.multiply(&resolved.world_transform);

        prepared_nodes.push(PreparedNode {
            node,
            transform: final_transform,
            opacity: resolved.world_opacity as f32,
        });
    }

    // Convert prepared nodes into low-level draw commands
    for prep in prepared_nodes {
        let node = prep.node;
        let transform = prep.transform;
        let opacity = prep.opacity;
        let blend_mode = node.blend_mode;
        let rect = Rect::from_size(node.transform.size);

        match &node.kind {
            NodeKind::Shape(shape_node) => {
                let cmd = match shape_node.shape_type {
                    ShapeType::Rectangle => DrawCommand::DrawRect {
                        rect,
                        fill: shape_node.fill.clone(),
                        stroke: shape_node.stroke.clone(),
                        transform,
                        opacity,
                        blend_mode,
                    },
                    ShapeType::RoundedRectangle { corner_radius } => DrawCommand::DrawRoundedRect {
                        rect,
                        corner_radius,
                        fill: shape_node.fill.clone(),
                        stroke: shape_node.stroke.clone(),
                        transform,
                        opacity,
                        blend_mode,
                    },
                    ShapeType::Ellipse => DrawCommand::DrawEllipse {
                        rect,
                        fill: shape_node.fill.clone(),
                        stroke: shape_node.stroke.clone(),
                        transform,
                        opacity,
                        blend_mode,
                    },
                    ShapeType::Polygon { sides } => DrawCommand::DrawPolygon {
                        rect,
                        sides,
                        fill: shape_node.fill.clone(),
                        stroke: shape_node.stroke.clone(),
                        transform,
                        opacity,
                        blend_mode,
                    },
                    ShapeType::Star {
                        points,
                        inner_radius_ratio,
                    } => DrawCommand::DrawStar {
                        rect,
                        points,
                        inner_radius_ratio,
                        fill: shape_node.fill.clone(),
                        stroke: shape_node.stroke.clone(),
                        transform,
                        opacity,
                        blend_mode,
                    },
                };
                commands.push(cmd);
            }
            NodeKind::Text(text_node) => {
                commands.push(DrawCommand::DrawText {
                    rect,
                    text: text_node.text.clone(),
                    font_size: text_node.font_size,
                    font_family: text_node.font_family.clone(),
                    font_weight: text_node.font_weight,
                    color: text_node.color,
                    alignment: text_node.alignment,
                    letter_spacing: text_node.letter_spacing,
                    line_height: text_node.line_height,
                    font_asset_id: text_node.font_asset_id.clone(),
                    transform,
                    opacity,
                    blend_mode,
                });
            }
            NodeKind::Image(image_node) => {
                commands.push(DrawCommand::DrawImage {
                    rect,
                    asset_id: image_node.asset_id.clone(),
                    fit: image_node.fit,
                    transform,
                    opacity,
                    blend_mode,
                });
            }
            NodeKind::Video(video_node) => {
                commands.push(DrawCommand::DrawImage {
                    rect,
                    asset_id: video_node.asset_id.clone(),
                    fit: video_node.fit,
                    transform,
                    opacity,
                    blend_mode,
                });
            }
            NodeKind::Group(_) | NodeKind::Audio(_) => {}
            _ => {}
        }
    }

    Ok(commands)
}

/// Resolved hierarchical state of a node after climbing all ancestors up to the root.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct ResolvedHierarchy {
    /// Compounded world affine transformation (`root * ... * parent * node`).
    pub world_transform: Affine2D,
    /// Compounded effective opacity (`root * ... * parent * node`).
    pub world_opacity: f64,
    /// Effective visibility (`node.is_visible` and every ancestor `is_visible`).
    pub effective_visible: bool,
    /// Effective lock state (`node.is_locked` or any ancestor `is_locked`).
    pub effective_locked: bool,
}

/// Computes whether a node is effectively locked by checking itself and every ancestor
/// along its `parent_id` chain, with cycle protection against malformed hierarchies.
pub fn is_node_effectively_locked(
    node: &SceneNode,
    node_map: &HashMap<&NodeId, (&SceneNode, usize)>,
) -> bool {
    if node.is_locked {
        return true;
    }

    let mut visited = HashSet::new();
    visited.insert(&node.id);
    let mut current = node;

    while let Some(ref parent_id) = current.parent_id {
        if !visited.insert(parent_id) {
            // Cycle detected; stop traversal safely
            break;
        }
        if let Some((parent, _)) = node_map.get(parent_id) {
            if parent.is_locked {
                return true;
            }
            current = parent;
        } else {
            break;
        }
    }

    false
}

/// Climbs up the parent hierarchy to compute the net world transform, opacity,
/// effective visibility, and effective lock state for a node.
///
/// Uses a visited set to guarantee termination even on malformed cyclic hierarchies.
pub(crate) fn resolve_hierarchy(
    node: &SceneNode,
    node_map: &HashMap<&NodeId, (&SceneNode, usize)>,
    time: kadra_doc::TimeMicros,
    draw_invisible: bool,
) -> Result<ResolvedHierarchy, RenderError> {
    let mut chain = Vec::new();
    let mut visited = HashSet::new();
    visited.insert(&node.id);
    let mut current = node;

    // Collect chain from current node to root parent
    while let Some(ref parent_id) = current.parent_id {
        if !visited.insert(parent_id) {
            // Cycle detected, break to prevent infinite loop
            break;
        }
        if let Some((parent, _)) = node_map.get(parent_id) {
            chain.push(*parent);
            current = parent;
        } else {
            break;
        }
    }

    // Evaluate root-to-leaf:
    // Net transform = Parent_root * ... * Parent_1 * Node
    // Net opacity = Opacity_root * ... * Opacity_node
    // Effective lock = any ancestor locked || node.is_locked
    let mut net_transform = Affine2D::IDENTITY;
    let mut net_opacity = 1.0;
    let mut effective_visible = node.is_visible;
    let mut effective_locked = node.is_locked;

    for ancestor in chain.into_iter().rev() {
        if !ancestor.is_visible {
            effective_visible = false;
            if !draw_invisible {
                net_opacity = 0.0;
            }
        }
        if ancestor.is_locked {
            effective_locked = true;
        }
        let t_ancestor = evaluate_local_transform(ancestor, time)?;
        let op_ancestor = evaluate_animatable(&ancestor.opacity, time, 1.0).clamp(0.0, 1.0);

        net_transform = net_transform.multiply(&t_ancestor);
        net_opacity *= op_ancestor;
    }

    let t_node = evaluate_local_transform(node, time)?;
    let op_node = evaluate_animatable(&node.opacity, time, 1.0).clamp(0.0, 1.0);

    let final_transform = net_transform.multiply(&t_node);
    let final_opacity = (net_opacity * op_node).clamp(0.0, 1.0);

    Ok(ResolvedHierarchy {
        world_transform: final_transform,
        world_opacity: final_opacity,
        effective_visible,
        effective_locked,
    })
}

/// Evaluates a node's local transform matrix at a given timestamp.
pub(crate) fn evaluate_local_transform(
    node: &SceneNode,
    time: kadra_doc::TimeMicros,
) -> Result<Affine2D, RenderError> {
    let position = evaluate_animatable(&node.transform.position, time, Point2D::ZERO);
    let scale = evaluate_animatable(&node.transform.scale, time, Scale2D::ONE);
    let rotation_deg = evaluate_animatable(&node.transform.rotation_deg, time, 0.0);

    Affine2D::from_node_transform(
        position,
        node.transform.size,
        scale,
        rotation_deg,
        node.transform.anchor,
        Some(&node.id),
    )
}
