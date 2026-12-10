# Layer Tree Panel & Context-Sensitive Property Inspector (`docs/LAYER_TREE_AND_INSPECTOR.md`)

## 1. Architectural Overview

The Layer Tree Panel and Context-Sensitive Property Inspector form the control spine of Kadra's 2D canvas editing workspace (task **P4-05**).

```
                      ┌───────────────────────────────┐
                      │    EngineDocumentSession      │
                      │  (Canonical Rust Document Op) │
                      └───────▲───────────────▲───────┘
                              │               │
                              │ applyOp()     │ applyOp()
                              │ undo() / redo()
                              │               │
                ┌─────────────┴───────────────┴───────────────┐
                │           CanvasEditorController             │
                │     ChangeNotifier Coordinating Hub         │
                └───▲───────────────────▲───────────────────▲─┘
                    │                   │                   │
                    │ listens           │ listens           │ listens
                    │                   │                   │
    ┌───────────────┴────────┐ ┌────────┴────────┐ ┌────────┴─────────────┐
    │     LayerTreePanel     │ │  CanvasViewport │ │   ContextInspector    │
    │  (Reorderable Stack)   │ │ (Gizmo / Bounds)│ │ (Dynamic Properties)  │
    └────────────────────────┘ └─────────────────┘ └───────────────────────┘
```

### Invariants & Principles
1. **Single Source of Truth**:
   - `EngineDocumentSession` owns the document state and the linear reversible command history.
   - `CanvasSelectionModel` owns active selection state (`selectedNodeIds`, `primarySelection`).
   - Neither the layer panel nor the inspector maintains an independent copy of project state; all views reactively read the parsed immutable snapshot (`CanvasEditorController.document`) and selection model.
2. **Deterministic Hierarchical Canvas Stacking Order**:
   - `Scene::composition_order_indices()` in `kadra_doc` defines the single canonical bottom-to-top painter's order (root nodes sorted by `(track_z_index, track_idx, z_index, node_idx)`, children within a group sorted by `(z_index, position_in_children_ids, node_idx)` with cycle protection).
   - `CpuBackend`, `hit_test`, `compute_scene_node_bounds`, and `LayerTreePanel` (`SceneSnapshot.buildLayerTreeEntries()`, reversed top-to-bottom with group indentation `depth`) all follow this identical order.
3. **Coalesced Continuous Gestures & Serialized Transactions**:
   - All 9 document-mutating `AppSlider` controls across `LayerTreePanel`, `TransformSection`, `ShapeInspectorSection`, and `TypographyInspectorSection` use `onChangeStart` / `onChanged` / `onChangeEnd` / `onChangeCancel` wired to `CanvasEditorController`'s serialized FIFO queue (`beginPropertyGesture` -> `update*Gesture` -> `commitGesture` / `cancelGesture`).
   - Exactly **one** Undo entry is committed per completed drag (zero on cancel or no-op); conflicting concurrent panel gestures are rejected; closing panels, changing selection, or disposing cancels active transactions cleanly.
4. **Strict Design System Fidelity**:
   - Zero Material 3 or Cupertino imports (`package:flutter/widgets.dart` and `package:kadra_design/kadra_design.dart` exclusively).
   - Icons sourced exclusively from Microsoft Fluent UI System Icons (`AppIcons`).
   - Tabular numeric figures for dimensions, positions, and percentages.

---

## 2. Document Operations Reference (Rust & Dart)

Task P4-05 introduced seven new granular reversible operations to `kadra_doc` and `packages/kadra_engine`:

| Operation | Rust Variant | Payload | Undo Semantics |
|---|---|---|---|
| Visibility Toggle | `UpdateVisibility` | `scene_id, node_id, is_visible, old_is_visible` | Inverts boolean |
| Lock Toggle | `UpdateLock` | `scene_id, node_id, is_locked, old_is_locked` | Inverts boolean |
| Blend Mode | `UpdateBlendMode` | `scene_id, node_id, blend_mode, old_blend_mode` | Restores previous `BlendMode` |
| Layer Name | `UpdateNodeName` | `scene_id, node_id, new_name, old_name` | Restores previous name |
| Shape Styling | `UpdateShapeStyle` | `scene_id, node_id, new_shape, old_shape` | Restores shape geometry, fill, and stroke |
| Typography | `UpdateTextStyle` | `scene_id, node_id, new_style, old_style` | Restores font, size, weight, align, spacing |
| Media Fit | `UpdateMediaFit` | `scene_id, node_id, new_fit, old_fit` | Restores previous `MediaFit` |
| Layer Reorder | `ReorderNode` | `scene_id, node_id, from_index, to_index` | Inverts indices (`to_index -> from_index`) |

All operations support atomic execution inside `DocumentOp::Batch` and validate that scene and node IDs exist prior to mutating state.

---

## 3. Layer Tree Panel (`LayerTreePanel`)

File: `app/lib/src/canvas/panels/layer_tree_panel.dart`

### Capabilities
- **Layer Rows**:
  - Displays type icon (Text, Shape, Image, Video, Group), node name, lock toggle, and visibility toggle.
  - Highlights row when selected on canvas or via panel click.
  - Multi-selection support: standard click sets primary selection; `Shift` / `Ctrl` + click toggles selection membership.
- **Locking & Visibility**:
  - Toggling visibility immediately updates Rust rasterizer (`EngineRenderSession.updateDocument`) and scene snapshot.
  - Effective lock (`effectiveLocked = node.isLocked || anyAncestor.isLocked`, computed without mutating descendants' own `isLocked` and never serialized) prevents pointer move/resize/rotate, marquee selection, alignment, and inspector geometry editing while leaving rendered pixels unchanged.
  - Rows locked solely by an ancestor group display a dedicated inherited lock indicator (`layer-inherited-lock-<id>`) while keeping the node's own lock toggle independent.
- **Reordering (Drag-and-Drop)**:
  - Global-coordinate hit-testing against row `GlobalKey`s (4 px drag threshold) provides insertion preview line across sibling rows.
  - Cross-group and cross-track drops are rejected without modifying the document or history.
  - Dispatches scoped `ReorderNodeOp` updating sibling `z_index` and `GroupNode.children_ids` in exactly **one** reversible Undo entry (zero entries on no-op or rejected drops).
- **Quick Controls**:
  - Active selection displays quick opacity slider (`0–100%`) and compositing blend mode flyout (`AppPopover`).

---

## 4. Context-Sensitive Property Inspector (`ContextInspector`)

File: `app/lib/src/canvas/inspector/context_inspector.dart`

The property inspector dynamically evaluates `CanvasEditorController.selectionModel` and renders relevant sections:

### 1. Empty Selection (Canvas / Scene Properties)
Mounted via `CanvasPropertiesSection`:
- Global canvas dimensions (width $\times$ height px) and aspect ratio.
- Background color preview swatch and hex code.
- Active scene/page name, duration in seconds, and total layer count.

### 2. Single ShapeNode Selected
- **TransformSection**: $X$, $Y$, Width, Height, Rotation ($^\circ$), Opacity slider ($0–100\%$), Blend Mode popover.
- **AlignmentSection**: 6 alignment actions (Left, Center H, Right, Top, Center V, Bottom) relative to canvas.
- **ShapeInspectorSection**:
  - Shape kind switcher (Rectangle, Rounded Rectangle, Ellipse, Polygon, Star).
  - Corner radius slider ($0–100$ px) for rectangles.
  - Polygon sides ($3–12$) and Star points ($3–16$).
  - Fill switcher: Solid (curated hex swatch palette) or None (transparent).
  - Stroke toggle: width slider ($0.5–32$ px) and stroke color swatch palette.

### 3. Single TextNode Selected
- **TransformSection** & **AlignmentSection**.
- **TypographyInspectorSection**:
  - Font selector backed strictly by loaded `EngineLoadedFont` records (project assets and builtin fonts); atomically updates `(fontFamily, fontWeight, fontAssetId)` in one Undo step (setting `fontAssetId` for project fonts and explicitly clearing `fontAssetId: null` via sentinel `TextNodeSnapshot.copyWith` for builtin fonts).
  - Weight picker displays only weights actually available for the selected font.
  - Font size ($8–144$ px), line height ($0.8–3.0$), and letter spacing ($-2.0$ to $+10.0$ px) sliders run inside coalesced `ActiveGesture` transactions.
  - Text alignment segmented button row (`textAlignLeft`, `textAlignCenter`, `textAlignRight`, `textAlignJustify`) and text color swatch palette.

### 4. Single MediaNode (Image / Video) Selected
- **TransformSection** & **AlignmentSection**.
- **MediaInspectorSection**:
  - Asset ID badge.
  - Content fit mode picker: `Contain`, `Cover`, `Fill`, `None`.

### 5. Single GroupNode Selected
- **TransformSection** & **AlignmentSection**.
- Group summary showing child element count.

### 6. Multiple Nodes Selected
- **AlignmentSection**: Toggle between "Canvas" and "Selection" reference frames.
  - When aligning to Selection: computes union bounding box of selected elements and aligns items relative to bounding edges.
  - Dispatches atomic `DocumentOp.batch` committing exactly **one** Undo entry.
- Selection summary with object count badge.

---

## 5. Responsive Workspace Layout

File: `app/lib/src/canvas/canvas_viewport_screen.dart`

- **Wide Screens ($\ge 960$ px)**:
  - 3-pane layout with docked sidebars and 1px separator borders.
  - Left: `LayerTreePanel` ($260$ px).
  - Center: `CanvasViewport` (flex area with zoom/pan controls).
  - Right: `ContextInspector` ($290$ px).
- **Compact Screens ($< 960$ px)**:
  - `CanvasViewport` occupies entire screen area.
  - Header toolbar provides dedicated buttons to toggle Layer Panel and Inspector.
  - When opened on compact screens, panels appear as slide-out drawers with soft drop-shadow elevation without layout overflow.
