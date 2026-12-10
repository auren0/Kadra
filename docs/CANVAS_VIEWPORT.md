# External Texture Bridge & Interactive Canvas Viewport (`docs/CANVAS_VIEWPORT.md`)

## 1. Overview & Architecture

The **Kadra Canvas Viewport** bridges the high-performance Rust 2D scene renderer (`kadra_render` via `tiny-skia`) to the Flutter user interface. It provides an interactive, hardware-accelerated canvas supporting smooth pan, cursor-centric zooming, fit-to-screen navigation, and a subpixel-stable background pixel grid.

```
┌────────────────────────────────────────────────────────┐
│                      Flutter UI                        │
│   CanvasViewportScreen  <──>  CanvasViewportController │
│          │                              │              │
│   CanvasViewport (Texture / RawImage fallback)         │
│   PixelGridPainter (snapped grid, outline, shadow)     │
└──────────────────────────┬─────────────────────────────┘
                           │ (Dart)
┌──────────────────────────▼─────────────────────────────┐
│                 packages/kadra_engine                  │
│   RenderGateway (NativeRenderGateway / Fake / Web)     │
│   EngineRenderSession (renderFrame, resize, close)     │
└──────────────────────────┬─────────────────────────────┘
                           │ (flutter_rust_bridge 2.13.0)
┌──────────────────────────▼─────────────────────────────┐
│               rust/crates/kadra_core                   │
│   RenderSession (Mutex<Option<InnerRenderSession>>)    │
│   FfiRenderFrame (width, height, rgba_data, time)      │
└──────────────────────────┬─────────────────────────────┘
                           │
┌──────────────────────────▼─────────────────────────────┐
│              rust/crates/kadra_render                  │
│   SceneRenderer -> CpuBackend (tiny-skia 0.12.0)       │
└────────────────────────────────────────────────────────┘
```

---

## 2. RenderGateway Contract & Session Isolation

The rendering subsystem is exposed to Flutter through a dedicated, modular contract in `packages/kadra_engine`:

```dart
abstract interface class RenderGateway {
  Future<EngineRenderSession> openSessionFromJson({
    required String projectJson,
    int width = 0,
    int height = 0,
  });

  Future<EngineRenderSession> openEmptySession({
    required String title,
    int width = 1080,
    int height = 1080,
  });

  Future<void> dispose();
}
```

### Implementations:
1. **`NativeRenderGateway`**:
   Connects to Rust `kadra_core` via `flutter_rust_bridge`. Each `NativeRenderSession` holds a thread-safe `Arc<Mutex<Option<InnerRenderSession>>>` wrapping `kadra_render::SceneRenderer`.
2. **`FakeRenderGateway`**:
   Pure-Dart stand-in generating deterministic RGBA buffers for unit tests, widget tests, and offline development without native binaries.
3. **`WebRenderGateway`**:
   Strictly adheres to platform capabilities. Throws `RenderUnsupportedException` until WebAssembly compilation and WebGPU/Canvas adapters land in Phase P8.
4. **`DegradedEngineGateway`**:
   Signals missing native runtime libraries gracefully without crashing the UI isolate.

---

## 3. External Texture Bridge (Linux & Desktop)

Rendering full-resolution 4K or 1080p frames through standard Flutter image widgets or method channel byte buffers creates heavy garbage collection churn and memory duplication. To achieve zero-overhead presentation, Kadra implements a native external texture bridge.

### Linux Native Implementation (`app/linux/runner/`):
- `KadraPixelBufferTexture` derives from Flutter's native `FlPixelBufferTexture`.
- Implements `copy_pixels(texture, out_buffer, width, height, error)` called directly by Flutter's render thread.
- Employs a **mutex-protected double-buffer strategy**:
  - `buffer_front`: Holds the active frame consumed by OpenGL/Vulkan compositing.
  - `buffer_back`: Staging area where `kadra_texture_bridge_update_pixels` copies new RGBA frame bytes.
  - On the render thread tick, buffers are swapped in $O(1)$ time (`buffer_front.swap(buffer_back)`) under `g_mutex_lock`.
- Prevents use-after-free, data races, and UI stutter.

### Lifecycle:
1. `kadra_texture_bridge_init(FlTextureRegistrar* registrar)`: Stored on application startup in `my_application.cc`.
2. `kadra_texture_bridge_create_texture()`: Registers texture and returns a 64-bit `textureId`.
3. `kadra_texture_bridge_update_pixels(id, pixels, width, height)`: Copies pixel data to back buffer and signals Flutter via `fl_texture_registrar_mark_texture_frame_available`.
4. `kadra_texture_bridge_destroy_texture(id)`: Unregisters texture from registrar and deletes pixel buffers.
5. In Flutter: Rendered directly via standard `Texture(textureId: id, filterQuality: FilterQuality.none)`.

---

## 4. Camera Matrices & Coordinate Spaces

The canvas viewport decouples document coordinates from screen presentation using a 4×4 affine transform matrix in `CanvasViewportController`.

### Coordinate Spaces:
1. **Document / Canvas Space**:
   Origin `(0, 0)` is at the top-left of the artboard. Coordinates range from `(0, 0)` to `(canvasWidth, canvasHeight)`. Objects and vector shapes live strictly in this space.
2. **Screen / Viewport Space**:
   Physical pixel space of the Flutter widget. Origin `(0, 0)` is at the top-left of the viewport container.

### Transformation Equations:
Given translation vector $T = (T_x, T_y)$ and uniform scale $S$:

$$\text{Screen Point } P_s = T + S \cdot P_c$$
$$\text{Canvas Point } P_c = \frac{P_s - T}{S}$$

### Invariant Focal Point Zoom (Zoom around Cursor):
When zooming by factor $f$ with the cursor at screen position $P_s$, the canvas point $P_c$ under the cursor must remain invariant:

$$T' = P_s - (P_s - T) \cdot f_{\text{effective}}$$

Where $f_{\text{effective}} = \frac{S_{\text{new}}}{S_{\text{old}}}$ accounts for clamping to $[S_{\min}, S_{\max}]$.

---

## 5. Subpixel-Stable Pixel Grid

`PixelGridPainter` renders a background grid behind the canvas:
- **No Line Jitter / Floating Errors**: Grid lines calculate screen positions directly from integer canvas coordinates using linear interpolation, preventing subpixel rounding jitter.
- **Adaptive LOD / Fade**:
  - $S < 4.0$: 1-pixel grid is completely hidden to prevent moiré patterns and visual clutter.
  - $4.0 \le S < 8.0$: Grid opacity interpolates linearly from 0.0 to 1.0.
  - $S \ge 8.0$: Grid lines are fully visible, with major lines every 10 pixels.
- **Clipped Viewport Optimization**: Only iterates over integer coordinates $[X_{\text{start}}, X_{\text{end}}]$ and $[Y_{\text{start}}, Y_{\text{end}}]$ currently visible on screen.

---

## 6. Multiplatform Support Matrix

| Platform | Primary Presentation Path | Fallback Path | Status in P4-02 |
| :--- | :--- | :--- | :--- |
| **Linux (Desktop)** | `FlPixelBufferTexture` (C FFI) | `RawImage` / `ui.decodeImageFromPixels` | Fully Implemented & Verified |
| **macOS (Desktop)** | Planned (`IOSurface` via `irondash_texture` P6-04) | `RawImage` / In-Memory Bitmaps | In-Memory Fallback Active |
| **Windows (Desktop)** | Planned (`D3D11Texture2D` P6-04) | `RawImage` / In-Memory Bitmaps | In-Memory Fallback Active |
| **Android / iOS** | Touch gestures (`onScaleUpdate`) | `RawImage` / In-Memory Bitmaps | In-Memory Fallback Active |
| **Web** | Scheduled for Phase P8 (WASM / WebCodecs) | `RenderUnsupportedException` | Explicit Unsupported Error |

---

## 7. Known Limitations & Roadmap Progression

1. **CPU Pixel Buffer Copying**:
   While double-buffered and asynchronous, frames are still transferred from CPU memory into GPU textures. Zero-copy GPU texture binding (`wgpu` surface / `irondash_texture`) is scheduled for Phase P6-04.
2. **Text Shaping**:
   Text nodes are drawn with placeholder layout until deterministic multi-line shaping (`cosmic-text`) is integrated in Phase P4-04.
3. **Selection Handles & Gizmos**:
   Hit-testing, transform handles, bounding boxes, continuous gestures (Undo/Redo integration), and smart alignment snapping guides are fully implemented in Phase P4-03. See [`docs/CANVAS_INTERACTION.md`](file:///home/auren/Projects/kadra/docs/CANVAS_INTERACTION.md) for architecture, gesture lifecycle, and coordinate spaces.
