# Interactive Canvas Selection, Transform Gizmos & Smart Snapping (`docs/CANVAS_INTERACTION.md`)

## 1. Overview & Architectural Principles

Phase **P4-03** introduces the interactive manipulation layer directly on top of the Kadra 2D canvas viewport. It connects pointer interactions on Flutter with the deterministic Rust spatio-temporal document model (`kadra_doc`) and scene renderer (`kadra_render`).

All mutations adhere to strict architectural invariants:
1. **Mathematical Coordinate Fidelity**: Transformations, bounding boxes, and hit-testing use true 2D affine matrix math ($3 \times 3$ matrices with inverse mapping), rather than naive axis-aligned bounding box approximations.
2. **Deterministic Gestures & Single-Entry Undo**: Continuous pointer actions (moving, resizing, rotating) stream in-place updates via `update_gesture` without polluting the Undo stack; upon release, exactly ONE atomic undo record is committed via `commit_gesture`.
3. **Lossless Gesture Cancellation**: Pressing `Escape` or losing focus triggers `cancel_gesture`, immediately restoring the exact pre-gesture geometry with zero residual Undo entries.
4. **Transient UI State Isolation**: Selection sets, marquee rectangles, and alignment guides exist solely in Flutter client state (`CanvasSelectionModel`, `CanvasInteractionController`) and are never written to the serialized project document JSON.

---

## 2. Hit-Testing in Rust (`kadra_render::hit_test`)

Hit-testing is implemented natively in `rust/crates/kadra_render/src/hit_test.rs` and exposed to Flutter via `kadra_core` FFI.

### 2.1 Algorithm
For a query point $P_{\text{canvas}} = (x, y)$ in canvas space:
1. **Active Filter**: Collects non-group, non-audio visual nodes active at time $t$ whose `is_visible == true` and `!node.is_locked`.
2. **Deterministic Layer Sorting**: Nodes are sorted by painter's order key:
   $$\text{sort\_key} = (\text{track\_z\_index}, \text{track\_index}, \text{node\_z\_index}, \text{node\_index})$$
   Candidate traversal iterates in reverse order (top-most visual elements evaluated first).
3. **Hierarchical Transform Resolution**: Computes the compounded world transform $M_{\text{world}}$ and compounded opacity $\alpha_{\text{world}}$ by climbing parent group chains via `resolve_hierarchy`.
4. **Inversion & Local Hit-Check**:
   Computes $M_{\text{inv}} = M_{\text{world}}^{-1}$. If singular ($\det \approx 0$), the node is skipped.
   Maps query point to local coordinate space:
   $$P_{\text{local}} = M_{\text{inv}} \times P_{\text{canvas}}$$
5. **Shape Geometry Evaluation**:
   - **Rectangle / Rounded Rectangle**: Evaluates $0 \le P_{\text{local}}.x \le w$ and $0 \le P_{\text{local}}.y \le h$.
   - **Ellipse**: Evaluates normalized radius distance:
     $$\left(\frac{P_{\text{local}}.x - r_x}{r_x}\right)^2 + \left(\frac{P_{\text{local}}.y - r_y}{r_y}\right)^2 \le 1.0$$
   - **Text / Image / Video**: Evaluates local bounding dimensions $[0, 0, w, h]$.
   - **Polygon / Star**: Evaluates local bounds.
6. Returns the first matching `HitTestResult { node_id, local_point, world_bounds }`.

---

## 3. Coordinate Spaces & Transformations

The interactive canvas operates across three coordinate systems:

```
Screen Pixels (LocalPosition)
   ↕  CanvasViewportController: screenToCanvas(P) = (P - translation) / scale
World Canvas Coordinates (Pixels)
   ↕  Affine2D: P_local = M_world^-1 * P_canvas
Node Local Coordinates ([0, 0, width, height])
```

- **Screen Space**: Device pixels within the Flutter viewport widget.
- **Canvas Space**: Absolute design document pixels (e.g. $1080 \times 1080$). Zoom and camera pan operate between screen and canvas space.
- **Node Local Space**: Local coordinates relative to a node's top-left origin $[0, 0]$ up to its natural unscaled dimensions $[w, h]$.

---

## 4. Selection State (`CanvasSelectionModel`)

The selection state is decoupled from rendering and persistent document models:
- **`selectedNodeIds`**: `Set<String>` of unique node IDs selected on the active page.
- **`primarySelection`**: ID of the primary or most recently selected object.
- **Methods**:
  - `selectSingle(nodeId)`: Replaces selection with a single node.
  - `toggleSelection(nodeId)`: Shift+Click toggle support.
  - `selectMultiple(nodeIds, {bool additive})`: Marquee selection support.
  - `clearSelection()`: Deselects all nodes when clicking empty canvas space.

---

## 5. Marquee Selection

- Dragging across empty canvas space initiates rectangular marquee selection.
- Active marquee box is drawn in real-time via `CanvasOverlayPainter` using a translucent accent fill and crisp 1px border.
- **Selection Rule**: A node is included if its canvas-space axis-aligned bounding box (`aabb`) intersects or is enclosed by the marquee rectangle:
  ```dart
  bool intersects = aabbX <= marquee.right &&
      aabbRight >= marquee.left &&
      aabbY <= marquee.bottom &&
      aabbBottom >= marquee.top;
  ```
- Holding `Shift` performs additive selection preserving previously selected nodes.

---

## 6. Transform Gizmos

When one or more nodes are selected, `CanvasOverlayPainter` renders interactive gizmos:
1. **Selection Bounding Box**: Outline enclosing single or multi-selected items in canvas space.
2. **8 Resize Handles**:
   - Placed at corners (`TL`, `TR`, `BR`, `BL`) and edge centers (`TC`, `CR`, `BC`, `CL`).
   - Sized at a **constant screen dimension** ($8 \times 8$ dp) irrespective of camera zoom factor.
   - Distinct system resize cursors mapped to each handle (`resizeUpLeftDownRight`, `resizeUpDown`, etc.).
   - Minimum dimensions clamped to $10 \times 10$ px to prevent matrix degeneracy.
   - Holding `Shift` enforces aspect-ratio preservation.
3. **Rotation Handle**:
   - Extended 24 screen pixels above the top-center handle via a connecting stem line.
   - Circular handle with `SystemMouseCursors.click`.
   - Computes dynamic angle relative to selection center:
     $$\Delta \theta = \text{atan2}(P_{\text{current}} - C) - \text{atan2}(P_{\text{start}} - C)$$
   - Holding `Shift` snaps rotation to $15^\circ$ increments.

---

## 7. Smart Snapping Alignment Guides

`SmartSnappingComputer` computes alignment guides in real-time without modifying document state:
- **Snap Targets**:
  - Canvas boundaries: Left ($0$), Right ($W$), Top ($0$), Bottom ($H$), Center ($W/2, H/2$).
  - Other visible scene nodes: Left, Right, Top, Bottom, Center X, Center Y.
- **Threshold**: Standard $7.0$ screen pixels converted to canvas coordinates:
  $$\text{threshold}_{\text{canvas}} = \frac{7.0}{\text{scale}}$$
- **Visual Guides**: When snapping triggers, `CanvasOverlayPainter` draws high-contrast alignment lines (magenta `#FF2A8D`) spanning the matching edges.
- **Modifier Suppression**: Holding `Alt` temporarily disables snapping.

---

## 8. Document Operations & Gesture Coalescing

All geometric mutations flow through `EngineDocumentSession`:
1. Pointer Down: `documentSession.beginGesture("Move Node(s)")` / `beginGesture("Resize")` / `beginGesture("Rotate")`.
2. Pointer Move: Dispatches incremental typed `UpdateTransformOp` mutations via `documentSession.updateGestureOp(op)`.
3. Frame Rendering: `renderSession.updateDocument(json)` coalesces frame updates using an asynchronous lock to prevent frame queuing races and stale frames.
4. Pointer Up: `documentSession.commitGesture()`. If no net movement occurred, the gesture is suppressed without creating an Undo entry. If net movement occurred, exactly ONE Undo record is recorded.
5. Escape Key: `documentSession.cancelGesture()` reverts touched nodes to their captured initial transforms with zero Undo history impact.

---

## 9. Verification & Test Coverage

All 26 test scenarios are verified across automated test suites:
- Rust tests (`kadra_render`):
  - `test_hit_test_1_rectangle`
  - `test_hit_test_2_rotated_object`
  - `test_hit_test_3_nested_group`
  - `test_hit_test_4_overlapping_layers`
  - `test_hit_test_5_hidden_object`
- Flutter tests (`app/test/canvas_interaction_test.dart`):
  - Click & Shift+Click selection (Scenarios 6–8)
  - Marquee selection under zoom/pan (Scenarios 9–10)
  - Move, Resize, Rotate, and Multi-selection transform (Scenarios 11–14)
  - Smart snapping to edges, centers, and canvas boundaries (Scenarios 15–18)
  - Single-entry Undo & Escape gesture cancellation (Scenarios 19–21)
  - Re-rendering and race condition prevention (Scenarios 22–23)
  - Clean disposal and compact screen responsiveness (Scenarios 24–25)
  - Real native Rust FFI integration via `NativeEngineGateway` (Scenario 26)

---

## 10. P4-05 Stabilization Updates (Hierarchical Lock & Async Consistency)

- **Effective Lock Propagation:** `NodeBoundsInfo` / `SceneNodeBounds` / `EngineNodeBounds` expose both own `isLocked` and computed `effectiveLocked` (`node.isLocked || anyAncestor.isLocked`, cycle-safe, never serialized). Hit-testing, marquee selection, `hitTestHandle`, move/resize/rotate, and `CanvasOverlayPainter` (hides interactive handles when `isSelectionLocked`) all honor `effectiveLocked`.
- **Safe Mid-Drag Lock Cancellation:** Locking an already-selected or currently dragged object cancels any active transform gesture safely via `CanvasEditorController.toggleNodeLock` and `CanvasInteractionController.refreshBounds()`, restoring clean non-interactive gizmo state.
- **Serialized Gesture Queue & Stale-Frame Protection:** `CanvasInteractionController` serializes `beginGesture -> updateGestureOp -> commitGesture` / `cancelGesture` on a zone-safe FIFO queue with generation counters, latest-pointer coalescing, and monotonic frame sequencing (`_renderSeq` / `_renderFrameSeq`) so cancelled drags cannot re-apply stale updates and outdated frames never overwrite newer renders.
- **Canonical Composition Hit-Testing:** `hit_test` iterates `Scene::composition_order_indices().rev()` in lockstep with `CpuBackend` and `LayerTreePanel`.
