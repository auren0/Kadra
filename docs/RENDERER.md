# 2D Scene Renderer Architecture (`docs/RENDERER.md`)

This document defines the architecture, coordinate system, layer compositing pipeline, and backend abstractions of the **Kadra 2D Scene Renderer** (`rust/crates/kadra_render`), introduced in Phase **P4-01**.

---

## 1. Architectural Overview & Design Invariants

1. **Strict Decoupling from Flutter UI:**
   `kadra_render` is a pure Rust library (`#![deny(unsafe_code)]`). It has no direct dependencies on Flutter widgets, Dart runtime, or OS windowing systems.
2. **Immutable Scene Evaluation:**
   Rendering functions take immutable references (`&Project`, `&Scene`, `&CanvasSpec`). No document mutation occurs during render passes.
3. **Deterministic Painter's Algorithm:**
   Visual elements are sorted and composited using a strictly deterministic priority order:
   $$\text{Sort Key} = (\text{track\_z\_index}, \; \text{track\_order}, \; \text{node\_z\_index}, \; \text{node\_order})$$
4. **Intermediate Draw Command Stream:**
   Scene graph evaluation (active time filtering, group hierarchy resolution, opacity compounding) produces an intermediate list of `DrawCommand`s, fully isolating scene logic from rasterization backends.
5. **Pluggable Backend Abstraction (`RenderBackend`):**
   Drawing commands are executed by a pluggable backend:
   - **`CpuBackend`**: High-performance, deterministic software rasterizer using `tiny-skia` (pure Rust, BSD-3-Clause).
   - **`NullGpuBackend`**: Headless target interface prepared for hardware `wgpu` Metal/Vulkan/Direct3D integration.

```mermaid
graph TD
    Project["Project / Scene (kadra_doc)"] --> Context["RenderContext (CanvasSpec, RenderOptions)"]
    Context --> Prep["prepare_scene()"]
    Prep --> Graph["Scene Graph Evaluator"]
    Graph -->|Filter time & visibility| Filter["Active Nodes"]
    Filter -->|Climb parent hierarchy| Hierarchy["Transform & Opacity Compounder"]
    Hierarchy -->|Sort| Sorter["Painter's Algorithm Sorter"]
    Sorter --> Commands["Vec&lt;DrawCommand&gt;"]
    Commands --> Backend["RenderBackend (trait)"]
    Backend -->|Active in P4-01| CPU["CpuBackend (tiny-skia)"]
    Backend -.->|Prepared for P4/P6| GPU["WgpuBackend (Metal/Vulkan/DX12)"]
    CPU --> Result["RenderResult (RGBA8 Buffer)"]
```

---

## 2. 2D Coordinate System & Transformation Pipeline

### 2.1 Standard 2D Affine Representation (`Affine2D`)
Transformations are expressed as standard $3 \times 3$ affine matrices:
$$\begin{pmatrix} a & c & tx \\ b & d & ty \\ 0 & 0 & 1 \end{pmatrix}$$

For any local coordinate $(x, y)$, the mapped point $(x', y')$ is computed as:
$$x' = a \cdot x + c \cdot y + tx$$
$$y' = b \cdot x + d \cdot y + ty$$

### 2.2 Node-Local to World Canvas Mapping
Each `SceneNode` defines a `Transform2D`:
- `position`: Anchor point position on the canvas.
- `size`: Unscaled width and height in pixels.
- `scale`: Scaling factors $(sx, sy)$.
- `rotation_deg`: Rotation in degrees around the anchor.
- `anchor`: Normalized anchor coordinates within the node $(0.0 .. 1.0)$, defaulting to center $(0.5, 0.5)$.

The local anchor point in pixels is:
$$\text{anchor\_px} = (\text{anchor}.x \times \text{size}.\text{width}, \; \text{anchor}.y \times \text{size}.\text{height})$$

The transformation pipeline applies:
1. Translate local coordinates so the anchor is at the origin: $T(-\text{anchor\_px}.x, -\text{anchor\_px}.y)$.
2. Scale relative to the anchor: $S(sx, sy)$.
3. Rotate around the anchor: $R(\theta_{\text{rad}})$.
4. Translate to world canvas position: $T(\text{position}.x, \text{position}.y)$.
5. Multiply by parent group world matrix (if nested): $M_{\text{world}} = M_{\text{parent}} \times M_{\text{local}}$.

$$M_{\text{local}} = T(\text{pos}) \times R(\theta) \times S(\text{scale}) \times T(-\text{anchor\_px})$$

### 2.3 Numerical Robustness & Error Handling
- **NaN / $\pm\infty$ Rejection:** If any position, scale, rotation, or anchor value contains non-finite numbers, rendering fails cleanly with `RenderError::NonFiniteTransform { node_id, field }`.
- **Negative Scale:** Fully supported for horizontal/vertical flipping (mirroring) across the anchor point.
- **Zero Dimensions:** Nodes with zero or negative width/height are safely skipped during rasterization without crashes.

---

## 3. Scene Graph Evaluation & Hierarchy Resolution

### 3.1 Temporal & Visibility Filtering
At render timestamp $t$:
1. **Time Range:** Nodes are active if and only if $t_{\text{start}} \le t < t_{\text{start}} + \text{duration}$.
2. **Node Visibility:** Nodes with `is_visible == false` are omitted (unless `RenderOptions.draw_invisible_nodes == true`).
3. **Track Visibility:** If a node belongs to a timeline `Track` with `is_visible == false`, it is omitted.
4. **Audio Exclusion:** `AudioNode`s do not produce visual canvas pixels and are excluded from the draw list.

### 3.2 Hierarchical Grouping & Opacity Compounding
- When a node has a `parent_id`, the renderer walks up the ancestor tree to the root.
- **Net Transform:** $M_{\text{world}} = M_{\text{root}} \times \dots \times M_{\text{parent}} \times M_{\text{node}}$.
- **Net Opacity:** $\text{opacity}_{\text{world}} = \text{opacity}_{\text{root}} \times \dots \times \text{opacity}_{\text{parent}} \times \text{opacity}_{\text{node}}$.
- **Cycle Guard:** Cycle detection with a visited set prevents infinite loops in malformed graphs.

### 3.3 Dynamic Keyframe Evaluation (`eval.rs`)
Animatable properties (`Animatable<T>`) are evaluated at timestamp $t$:
- Static values return immediately.
- Keyframed sequences interpolate between surrounding keyframes $k_0$ and $k_1$ using normalized progress $\alpha = (t - t_0) / (t_1 - t_0)$ with support for `Linear`, `EaseIn`, `EaseOut`, `EaseInOut`, `Step`, `CubicBezier`, and `Spring` easing curves.

---

## 4. Supported Node Kinds in P4-01

| NodeKind | Shape / Subtype | Implementation Status |
| :--- | :--- | :--- |
| `ShapeNode` | `Rectangle` | ✅ Antialiased solid fill and stroke via `tiny-skia` |
| `ShapeNode` | `RoundedRectangle` | ✅ Smooth 90° circular arcs via cubic-bezier kappa approximation |
| `ShapeNode` | `Ellipse` | ✅ Smooth oval / circle path |
| `ShapeNode` | `Polygon` | ✅ Regular $N$-gons ($N \ge 3$) inscribed in bounding rect |
| `ShapeNode` | `Star` | ✅ $P$-pointed star ($P \ge 3$) with inner radius ratio |
| `TextNode` | Styled Text | ⚠️ Frame placeholder rendered in P4-01; full glyph shaping (`cosmic-text`) scoped to P4-04 |
| `ImageNode` | Bitmap Image | ⚠️ Frame placeholder rendered in P4-01; asset decoding scoped to P4-02 |
| `VideoNode` | Video Frame | ⚠️ Frame placeholder rendered in P4-01; decoder bridge scoped to P5-01 |
| `GroupNode` | Composite Group | ✅ Transform and opacity inheritance across child nodes |

---

## 5. Blend Modes & Compositing

`kadra_render` maps all 12 `kadra_doc::BlendMode` variants directly to Porter-Duff and advanced blend modes in `tiny-skia`:
- `Normal` $\to$ `SourceOver`
- `Multiply` $\to$ `Multiply`
- `Screen` $\to$ `Screen`
- `Overlay` $\to$ `Overlay`
- `Darken` $\to$ `Darken`
- `Lighten` $\to$ `Lighten`
- `ColorDodge` $\to$ `ColorDodge`
- `ColorBurn` $\to$ `ColorBurn`
- `HardLight` $\to$ `HardLight`
- `SoftLight` $\to$ `SoftLight`
- `Difference` $\to$ `Difference`
- `Exclusion` $\to$ `Exclusion`

---

## 6. CPU vs. GPU Backend Status

### 6.1 `CpuBackend` (Fully Functional in P4-01)
- Built on `tiny-skia` v0.12.0.
- Pure Rust, zero C dependencies, works across Linux, macOS, Windows, Android, iOS, and WebAssembly (`wasm32-unknown-unknown`).
- Produces tightly packed 8-bit RGBA pixel buffers (`take_demultiplied()`).
- Deterministic across test suites and headless CI runners.

### 6.2 `NullGpuBackend` (Structural Target Abstraction)
- Implements `RenderBackend` with `is_gpu() -> true`.
- Prepared for hardware `wgpu` integration.
- Allows testing backend selection and switching logic in environments without hardware GPU drivers.

### 6.3 Typography & Deterministic Text Shaping (P4-04)
- **`cosmic-text` v0.19.0 + `swash` + `fontdb`**: Deterministic text shaping, line breaking, word wrapping, alignment, and glyph rasterization.
- **Embedded Fallback Fonts**: Bundled `Noto Sans` and `Noto Sans Arabic` guarantee deterministic typography across all target platforms without querying host font configurations.
- **`FontManager`**: Thread-safe font registry (`Arc<Mutex<FontManager>>`) managing embedded and dynamic content-addressed font assets with SHA-256 deduplication.
- **`DrawCommand::DrawText`**: Composites rasterized glyphs into transformed `tiny-skia` patterns with arbitrary affine transformations, subpixel accuracy, opacity compounding, and blend modes.
- See detailed architecture in [`docs/TEXT_RENDERING.md`](file:///home/auren/Projects/kadra/docs/TEXT_RENDERING.md).

---

## 7. Viewport & Text Integration Status (Phases P4-02 — P4-04)

1. **P4-02 (External Texture Bridge & Interactive Canvas Viewport)**: Flutter renders pixel buffers via `TextureBridge` with smooth pan/zoom, interactive viewport controller, and background pixel grid.
2. **P4-03 (Selection Box, Transform Gizmos & Smart Snapping Guides)**: Multi-selection, 8-handle gizmos, live rotation, non-destructive drag gestures, smart snapping guides.
3. **P4-04 (Deterministic Text Shaping & Font Asset Sync)**: Full typography support, BiDi/ligatures/kerning, font asset store sync, and hit-testing for text nodes.
