# Kadra — Architecture Specification (`ARCHITECTURE.md`)

**Kadra** is a free, local-first, cross-platform graphic design and video editing application combining the template/canvas workflow of **Canva** with the timeline video/audio editing workflow of **InShot**.

- **Target Platforms:** Windows, macOS, Linux, Android, iOS, Web.
- **Core Stack:** Flutter/Dart (`WidgetsApp`, zero Material 3 dependency) + Rust core via `flutter_rust_bridge` (v2.13+) + GPU compositing (`wgpu`) + FFmpeg (LGPL) / platform hardware codecs / WebCodecs.

---

## 1. Requirement Analysis & Technical Risk Matrix

| # | Technical Risk | Severity | Impacted Platforms | Mitigation Strategy in Architecture |
| :- | :--- | :--- | :--- | :--- |
| **R1** | **Web platform parity**: Native Rust threads, raw OS sockets, C-compiled FFmpeg dynamic libraries, and native GPU texture handles (`IOSurface`/`D3D11`/`VkImage`) do not work identically in browsers. | **Critical** | Web | Strict `EngineGateway` + capability detection (`EngineCapability`). Pure-Rust crates (`kadra_doc`, `kadra_core`) compile to `wasm32-unknown-unknown` via `flutter_rust_bridge`. Media I/O on Web uses a dedicated **Web Media Adapter** built on **WebCodecs API** + **Mediabunny** (MPL-2.0 muxer/demuxer) with `ffmpeg.wasm` (LGPL) only as an optional software fallback. Storage on Web uses **OPFS (Origin Private File System) / IndexedDB** instead of native SQLite files. |
| **R2** | **Accidental Material 3 / Cupertino coupling**: Notice that in Flutter 3.47+, `package:flutter/material.dart` is deprecated in favor of `package:material_ui/material_ui.dart`, and `flutter create` adds `material_ui` by default. Third-party widgets often pull in Material themes. | **High** | All | `material_ui` and `cupertino_ui` are completely excluded from `pubspec.yaml`; `uses-material-design: false` is set in `app/pubspec.yaml`. The app boots directly with `WidgetsApp` and `packages/kadra_design`. |
| **R3** | **60–120 FPS interactive preview vs. high-resolution video decoding**: Decoding 4K H.264/HEVC streams on the CPU and copying RGBA buffers across FFI every frame will saturate memory bandwidth and drop frames. | **Critical** | All | **Tiered Preview Pipeline**: (1) Automatic background generation of low-res scrub-friendly **Proxy Media** (720p/540p short-GOP) on import; (2) Hardware-accelerated decoding (`VideoToolbox`, `MediaCodec`, `D3D11VA`, `VAAPI`, `WebCodecs`); (3) External texture bridge (`irondash_texture` / Flutter `Texture` widget) so frames stay on the GPU or use pinned pixel buffers without FFI JSON/vec copies. |
| **R4** | **Visual mismatch between interactive preview and final exported file** (especially text shaping, custom fonts, and blend modes). | **High** | All | **Unified Scene & Render Graph in Rust**: Both the interactive preview renderer and the offline frame-stepped exporter evaluate the exact same Rust scene graph (`kadra_doc` → `kadra_render`). Fonts loaded in Flutter via `FontRegistry` also store their raw `.ttf`/`.otf` bytes in the project asset store so Rust (`cosmic-text`/`parley`) shapes identical glyphs during export. |
| **R5** | **FFmpeg & Codec Patent / GPL Licensing traps**: Legacy `ffmpeg_kit_flutter` was retired in 2025; bundling `--enable-gpl` (`libx264`, `libx265`) enforces GPLv2/v3 on the entire distributed binary. | **High** | Desktop, Mobile | Do **not** depend on retired `ffmpeg_kit_flutter`. Use an **LGPL-2.1** FFmpeg build (without `--enable-gpl`/`--enable-nonfree`) dynamically linked on Desktop/Android, plus OS hardware encoders (`VideoToolbox` on iOS/macOS, `MediaCodec` on Android, `MediaFoundation` on Windows) and BSD-licensed software codecs (Cisco `OpenH264`, `libvpx`, `rav1e`/`dav1d`, `opus`). |
| **R6** | **UI thread stalls during heavy operations** (waveform extraction, thumbnails, proxy transcoding, export, AI inference, large undo snapshots). | **High** | All | Every engine operation is non-blocking and returns a `CancellableJob<T>` with a progress `Stream<JobProgress>` and cooperative `CancellationToken`. Rust executes compute on background thread pools (`tokio` / `rayon`) and checks cancellation tokens at frame/tile boundaries. |
| **R7** | **Local AI model size & hardware fragmentation**: Bundling 500 MB+ models inflates the installer and crashes low-RAM mobile/web devices. | **Medium** | Mobile, Web | Zero AI models bundled in the base installer. Models are optional, downloaded on demand from open repositories (HuggingFace / GitHub Releases) with SHA-256 verification, and executed through a pluggable `AiProvider` trait (ONNX Runtime `ort` / `tract`). |

---

## 2. High-Level Layered Architecture

The system follows a strict **5-layer unidirectional architecture** with explicit boundaries enforced by separate Dart packages and Rust crates:

```mermaid
flowchart TD
    subgraph L1["1. Presentation & Design System Layer (Flutter)"]
        DS["packages/kadra_design<br/>Tokens, AppTheme, AppIcon (Fluent), AppTypography, FontRegistry, Adaptive Primitives"]
        UI["app/lib/src/shell & features<br/>WidgetsApp, Adaptive Shell, Canvas Viewport, Timeline UI, Inspector"]
    end

    subgraph L2["2. Editor State & Command Layer (Dart)"]
        CMD["Command & Shortcut Registry<br/>Intents, Actions, SingleActivator (Ctrl/Cmd)"]
        STATE["Riverpod 3.5 Notifiers + High-Frequency Tickers<br/>Session State, Selection, Tool Mode, Playhead Ticker"]
    end

    subgraph L3["3. Engine Contract Layer (Pure Dart)"]
        GW["packages/kadra_engine<br/>EngineGateway, EngineInfo, EngineCapability, CancellableJob, CancellationToken"]
    end

    subgraph L4["4. Platform & Transport Adapters"]
        FAKE["FakeEngineGateway<br/>(Tests & UI Prototyping)"]
        FRB_NAT["Native FRB Adapter<br/>flutter_rust_bridge FFI + Texture Registry"]
        FRB_WEB["Web Adapter<br/>Rust WASM + WebCodecs / Mediabunny + OPFS"]
    end

    subgraph L5["5. Rust Core Workspace (rust/crates/*)"]
        RCORE["kadra_core (FRB API Facade & Job Scheduler)"]
        RDOC["kadra_doc (Unified Document Model, Command Log, Undo/Redo)"]
        RRENDER["kadra_render (wgpu Compositor, Text Shaping, Shaders)"]
        RMEDIA["kadra_media (FFmpeg LGPL / Hardware Decode & Encode, Audio Mixer)"]
        RSTORE["kadra_storage (SQLite WAL Project DB, Content-Addressed Assets)"]
        RAI["kadra_ai (Optional Local ONNX Inference)"]
    end

    DS --> UI
    UI --> CMD
    CMD --> STATE
    STATE --> GW
    GW --> FAKE
    GW --> FRB_NAT
    GW --> FRB_WEB
    FRB_NAT --> RCORE
    FRB_WEB --> RCORE
    RCORE --> RDOC
    RCORE --> RRENDER
    RCORE --> RMEDIA
    RCORE --> RSTORE
    RCORE --> RAI
```

### Layer Responsibilities

1. **Presentation & Design System (`packages/kadra_design`, `app/lib/src/shell`)**:
   - Renders exclusively with `package:flutter/widgets.dart`, `rendering.dart`, `services.dart`.
   - Consumes design tokens via `AppTheme.of(context)` (`colors`, `typography`, `density`, `brightness`).
   - Adapts layout across `WindowClass.compact` (<600px), `medium` (600–1023px), `expanded` (1024–1439px), and `large` (≥1440px).
2. **Editor State & Command Layer (`app/lib/src/commands`, `app/lib/src/providers.dart`)**:
   - Maps keyboard shortcuts, menu items, and touch gestures to unified Flutter `Intent` / `Action` classes (`AppCommand`, `defaultCommands(TargetPlatform)`).
   - Separates structural state (Riverpod `Notifier`s) from 60–120 Hz ephemeral interaction state (pointer drag deltas, playhead scrub position).
3. **Engine Contract (`packages/kadra_engine`)**:
   - Pure Dart package (zero Flutter widget dependency).
   - Defines `EngineGateway`, `EngineInfo`, `EngineCapability`, `CancellableJob<T>`, `CancellationToken`, `JobProgress`, and `JobOutcome<T>`.
4. **Platform & Transport Adapters**:
   - Concrete implementations of `EngineGateway` injected at the composition root (`app/lib/main.dart` via `engineGatewayProvider.overrideWithValue(...)`).
   - Native platforms bind to Rust via `flutter_rust_bridge` FFI (`cdylib`/`staticlib`) and share GPU/pixel textures.
   - Web binds to the Rust document/command core compiled to WASM (`wasm32-unknown-unknown`) while routing media decoding/encoding and file persistence through browser-native adapters (`WebCodecs`, `OPFS`/`IndexedDB`).
5. **Rust Core Workspace (`rust/crates/*`)**:
   - Owns the canonical document state, undo/redo operation journal, compositing graph, media pipeline, autosave database, and background job cancellation.

---

## 3. Monorepo Structure (Dart Pub Workspace + Cargo Workspace)

Kadra uses Dart 3.6+ native **Pub Workspaces** (`resolution: workspace` with a single root `pubspec.lock`) alongside a **Cargo Workspace** under `rust/`:

```text
kadra/
├── pubspec.yaml                  # Root Dart Pub Workspace definition
├── pubspec.lock                  # Single shared lockfile for all Dart/Flutter packages
├── .gitignore
├── ARCHITECTURE.md               # System architecture & technical specifications
├── DECISIONS.md                  # Architecture Decision Records (ADR-0001..0009)
├── ROADMAP.md                    # Phased roadmap & small AI-agent tasks
├── AGENTS.md                     # Onboarding, invariants & verification commands for AI agents
├── DEVELOPMENT_STATUS.md         # Live implementation & verification status
├── docs/
│   └── THIRD_PARTY_LICENSES.md   # License registry & codec compliance policy
├── app/                          # Flutter application shell (Windows, macOS, Linux, Android, iOS, Web)
│   ├── pubspec.yaml              # resolution: workspace, uses-material-design: false
│   ├── analysis_options.yaml
│   ├── lib/
│   │   ├── main.dart             # Composition root (ProviderScope + EngineGateway override)
│   │   └── src/
│   │       ├── app.dart          # KadraApp (WidgetsApp + AppThemeScope + Shortcuts/Actions)
│   │       ├── providers.dart    # engineGatewayProvider, engineInfoProvider, themeModeProvider
│   │       ├── commands/
│   │       │   └── app_commands.dart # AppCommandId, Intents, platform-aware Ctrl/Cmd bindings
│   │       └── shell/
│   │           └── home_shell.dart   # Adaptive shell (BottomBar / NavRail / Sidebar)
│   └── test/
│       └── app_test.dart         # Adaptive layout & keyboard shortcut widget tests
├── packages/
│   ├── kadra_design/             # Custom design system (zero Material/Cupertino dependency)
│   │   ├── pubspec.yaml
│   │   ├── analysis_options.yaml
│   │   ├── assets/
│   │   │   └── fonts/
│   │   │       └── README.md     # Font onboarding rules & licensing policy
│   │   ├── lib/
│   │   │   ├── kadra_design.dart
│   │   │   └── src/
│   │   │       ├── tokens/
│   │   │       │   ├── app_colors.dart     # AppPalette & semantic AppColors (light/dark + lerp)
│   │   │       │   └── design_tokens.dart  # AppSpacing, AppRadii, AppMotion, AppDensity, AppElevation
│   │   │       ├── typography/
│   │   │       │   ├── font_registry.dart  # FontRole, FontSource, FontFamilyDescriptor, FontRegistry
│   │   │       │   └── app_typography.dart # AppTypography type scale + tabular figures
│   │   │       ├── icons/
│   │   │       │   ├── app_icons.dart      # AppIconGlyph & AppIcons (ONLY file importing FluentIcons)
│   │   │       │   └── app_icon.dart       # AppIcon widget & AppIconSize
│   │   │       ├── theme/
│   │   │       │   └── app_theme.dart      # AppThemeMode, AppThemeData, AppTheme, AppThemeScope
│   │   │       ├── layout/
│   │   │       │   └── breakpoints.dart    # WindowClass, AppBreakpoints, AdaptiveLayout
│   │   │       └── widgets/
│   │   │           ├── app_pressable.dart  # Focus, hover, touch, keyboard & semantics primitive
│   │   │           ├── app_button.dart     # AppButton (4 variants) & AppIconButton
│   │   │           └── app_surface.dart    # AppSurface themed container
│   │   └── test/
│   │       └── design_system_test.dart
│   └── kadra_engine/             # Pure-Dart engine contract & job primitives
│       ├── pubspec.yaml
│       ├── analysis_options.yaml
│       ├── lib/
│       │   ├── kadra_engine.dart
│       │   └── src/
│       │       ├── engine_gateway.dart      # EngineCapability, EngineInfo, EngineGateway
│       │       ├── jobs.dart                # CancellationToken, JobProgress, JobOutcome, CancellableJob
│       │       └── fake_engine_gateway.dart # FakeEngineGateway for tests & pre-FRB UI work
│       └── test/
│           └── jobs_test.dart
├── rust/                         # Rust workspace (populated in Phase P1)
│   └── crates/
│       ├── kadra_core/           # FRB entrypoint, capability reporting, job registry
│       ├── kadra_doc/            # Scene graph + timeline model, operations, undo/redo
│       ├── kadra_render/         # wgpu compositor, shaders, text shaping
│       ├── kadra_media/          # FFmpeg / hardware decode, encode, proxy & waveform generation
│       ├── kadra_storage/        # SQLite WAL persistence & content-addressed asset store
│       └── kadra_ai/             # Optional local AI inference traits & ONNX adapters
└── tool/                         # Build, codegen & license audit scripts
```

---

## 4. State Management Strategy

A combined design and video editor has two fundamentally different state cadences:

1. **Structural & Application State (1–10 Hz)** — managed with **`flutter_riverpod` (`^3.5.0`)**:
   - Active project metadata, pages/scenes list, layer tree, timeline track/clip structure, inspector properties, active tool, theme mode (`themeModeProvider`), and engine status (`engineInfoProvider`).
   - Uses immutable snapshots projected from the engine (`@immutable` view models with structural equality) and `ref.watch(provider.select(...))` so only affected inspector fields or layer rows rebuild.
2. **High-Frequency Interactive & Playback State (60–120 Hz)** — managed with **dedicated `ValueNotifier`s / `ChangeNotifier`s and `RenderObject` / `CustomPainter` `repaint:` listenables**:
   - Playhead timestamp during video playback or timeline scrubbing.
   - Live pointer marquee, gizmo drag handles (translate/scale/rotate), snapping guide lines, and pinch-zoom viewport matrix (`Matrix4`).
   - **Rule:** High-frequency pointer/playhead ticks **never** mutate global Riverpod providers on every frame and **never** commit an Undo entry per mouse move. Instead:
     - `onPanStart` begins a transient interaction transaction.
     - `onPanUpdate` updates the transient transform / preview surface at display refresh rate.
     - `onPanEnd` commits a single atomic `DocumentOp` to the engine, recording one Undo step.

---

## 5. Custom Design System (`packages/kadra_design`)

### 5.1 Zero Material 3 / Cupertino Dependency
- `app/pubspec.yaml` sets `uses-material-design: false` and has **no** dependency on `material_ui` or `cupertino_ui`.
- Every widget in `kadra_design` and `app` imports `package:flutter/widgets.dart` (plus `services.dart` / `foundation.dart` where needed).
- The root widget (`KadraApp` in `app/lib/src/app.dart`) uses `WidgetsApp` wrapped in `AppThemeScope`.

### 5.2 Tokens & Light / Dark Themes
- **`AppPalette`** (`lib/src/tokens/app_colors.dart`): Private-by-convention primitive color swatches (`neutral50`..`neutral950`, `accent300`..`accent700`, semantic status swatches).
- **`AppColors`**: Immutable semantic color roles (`background`, `surface`, `surfaceRaised`, `surfaceSunken`, `surfaceHover`, `surfacePressed`, `border`, `borderStrong`, `textPrimary`, `textSecondary`, `textDisabled`, `textOnAccent`, `accent`, `accentHover`, `accentPressed`, `focusRing`, `selection`, `canvasBackdrop`, `success`, `warning`, `danger`, `dangerHover`, `scrim`) with `AppColors.light`, `AppColors.dark`, and smooth interpolation via `AppColors.lerp`.
- **`AppSpacing`, `AppRadii`, `AppMotion`, `AppDensity`, `AppElevation`** (`lib/src/tokens/design_tokens.dart`):
  - 4 px spacing grid (`xxs: 2` .. `xxxl: 48`).
  - Reduced-motion support via `AppMotion.resolve(context, duration)` checking `MediaQuery.maybeDisableAnimationsOf(context)`.
  - Input-aware density: `AppDensity.compact` (32 px control height / hit target for mouse/keyboard desktop workflows) and `AppDensity.comfortable` (44 px hit target for touch workflows).

### 5.3 Icons (`AppIcon`, `AppIcons`, `AppIconGlyph`)
- **Single Source of Truth:** `packages/kadra_design/lib/src/icons/app_icons.dart` is the **only** file in the entire repository allowed to import `package:fluentui_system_icons/fluentui_system_icons.dart`.
- **`AppIconGlyph`**: Encapsulates both **Regular** and **Filled** styles across the 20 px and 24 px pixel-grid masters (`regular20`, `filled20`, `regular24`, `filled24`). `glyph.resolve(size: size, filled: filled)` automatically selects the 20 px master for sizes `<= 22` and the 24 px master for larger sizes.
- **`AppIcon`** (`lib/src/icons/app_icon.dart`): Central widget accepting an `AppIconGlyph`, `filled` flag (used automatically for selected/active states in `AppIconButton` and navigation items), `size` (`AppIconSize.sm/md/lg/xl`), `color`, and `semanticLabel`.

### 5.4 Typography & Extensible Font System (`AppTypography`, `FontRegistry`)
- **`FontRegistry`** (`lib/src/typography/font_registry.dart`):
  - Maps semantic UI font roles (`FontRole.ui`, `FontRole.mono`, `FontRole.display`) to `FontFamilyDescriptor`s (`family`, `source: FontSource.bundled | system | userImported`, `license`, `files`, `fallback`).
  - Defaults to `FontFamilyDescriptor.systemDefault` (`fontFamily: null`) while `packages/kadra_design/assets/fonts/` has no bundled `.ttf`/`.otf` files yet.
  - When a bundled font is added to `packages/kadra_design/assets/fonts/<Family>/` and registered in `FontRegistry.defaults()`, `AppTypography.build` automatically sets `package: 'kadra_design'` and the registered family name across all styles.
  - Supports runtime loading of user-imported document fonts via `FontRegistry.loadRuntimeFont(family:, files:, license:)` using Flutter's `FontLoader`, while retaining raw font bytes for the Rust renderer.
- **`AppTypography`** (`lib/src/typography/app_typography.dart`):
  - Defines 8 semantic text styles (`display`, `title`, `heading`, `body`, `bodyStrong`, `label`, `caption`, `mono` with `FontFeature.tabularFigures()` for timecodes and numeric scrubbers).

### 5.5 Adaptive Layout & Multi-Modal Input
- **Adaptive Breakpoints** (`lib/src/layout/breakpoints.dart`):
  - `WindowClass.compact` (< 600 px, phones portrait) → bottom navigation bar, bottom sheets, single-canvas focus.
  - `WindowClass.medium` (600–1023 px, tablets portrait / large phones landscape) → collapsible 72 px icon rail + canvas + drawer inspector.
  - `WindowClass.expanded` (1024–1439 px, tablets landscape / laptops) & `WindowClass.large` (≥ 1440 px, desktop monitors) → persistent 232 px sidebar / tool dock + central canvas + right inspector + bottom multi-track timeline.
- **Mouse, Keyboard, Touch & Hotkeys**:
  - `AppPressable` (`lib/src/widgets/app_pressable.dart`) wraps `FocusableActionDetector` + `GestureDetector` + `Semantics`, providing hover highlights, click cursor, keyboard focus rings, `Enter`/`Space` activation (`ActivateIntent`), and touch press states.
  - `app/lib/src/commands/app_commands.dart` defines platform-aware `SingleActivator` shortcuts (`⌘` on macOS/iOS, `Ctrl` on Windows/Linux/Android/Web) for `ToggleThemeIntent` (`Ctrl/⌘+Shift+L`), `NewDesignIntent` (`Ctrl/⌘+N`), `NewVideoIntent` (`Ctrl/⌘+Shift+N`), `OpenProjectIntent` (`Ctrl/⌘+O`), `UndoIntent` (`Ctrl/⌘+Z`), `RedoIntent` (`Ctrl/⌘+Shift+Z` / `Ctrl+Y`), and `CommandPaletteIntent` (`Ctrl/⌘+K`).

---

## 6. Unified Document Model, Undo/Redo & Local-First Storage

To seamlessly blend **Canva** (multi-page static/animated graphic design) and **InShot** (timeline video/audio editing), Kadra uses a **Unified Spatio-Temporal Document Model** owned by `kadra_doc`:

### 6.1 Document Hierarchy
- **`Project`**:
  - `id: Uuid`, `schema_version: u32`, `title: String`, `created_at`, `updated_at`.
  - `settings: CanvasSpec` (`width_px`, `height_px`, `fps: Rational`, `color_space: Srgb`, `sample_rate: u32`, `mode: ProjectMode::Design | Video | Hybrid`).
  - `assets: Map<AssetId, AssetEntry>` — content-addressed registry of imported images, video clips, audio tracks, SVG vectors, and custom `.ttf`/`.otf` fonts (identified by BLAKE3/SHA-256 hash).
  - `scenes: Vec<Scene>` — in Design mode, each `Scene` is a **Page/Artboard**; in Video mode, a project has one primary `Scene` (or multiple sequential scenes connected by transitions).
- **`Scene`**:
  - `duration: TimeMicros` (integer microseconds to avoid floating-point drift across frame rates; `0` or fixed duration for static pages).
  - `tracks: Vec<Track>` — ordered stack of visual and audio tracks (`TrackKind::VideoPrimary`, `VisualOverlay`, `Audio`, `Caption`).
  - `nodes: Map<NodeId, SceneNode>` — spatial 2D hierarchy of elements (`ImageNode`, `VideoClipNode`, `ShapeNode`, `TextNode`, `StickerNode`, `GroupNode`, `AdjustmentNode`).
- **`SceneNode` & Keyframes**:
  - Every visual node has a time range `[in_us, out_us)` (for static designs, spans the entire scene), a 2D `Transform2D` (anchor, position, scale, rotation), opacity, blend mode, mask, and style properties.
  - Any animatable property is stored as `Animatable<T>` (`Static(T)` or `Keyframed(Vec<Keyframe<T>>)` with cubic-bezier / spring easing).

### 6.2 Operation-Based Undo/Redo & Crash-Safe Autosave
- All mutations to a `Project` are expressed as serializable, deterministic **`DocumentOp`** commands (e.g., `AddNode`, `UpdateTransform`, `SplitClip`, `TrimClip`, `SetText`, `ApplyFilter`).
- Applying a `DocumentOp` produces its exact inverse `DocumentOp` (or stores a structural diff) and appends a row to the **SQLite WAL (`Write-Ahead Logging`)** journal inside the project bundle:
  - **Zero-delay Autosave**: Every committed command is appended to the local SQLite WAL table (`op_log`) in < 1 ms on a background thread.
  - **Instant Crash Recovery**: On restart, Kadra opens the SQLite database, loads the latest periodic checkpoint snapshot (`snapshots` table), and replays any trailing `op_log` entries.
  - **Portable `.kadra` Archive**: A project on disk is a directory (or single SQLite-based `.kadra` package on export) containing `project.db` + `assets/<hash>.<ext>` + `caches/proxies/` (excluded when sharing).

---

## 7. Flutter ↔ Rust Interaction (`flutter_rust_bridge`)

1. **Why `flutter_rust_bridge` (v2.13.0)**:
   - Supports Dart 3.14 / Flutter 3.50 across Windows, macOS, Linux, Android, iOS, and **Web (via WebAssembly)**.
   - First-class support for `async fn` in Rust, `StreamSink<T>` for real-time progress events, opaque Rust handles (`#[frb(opaque)]`), and automatic serialization without manual C header maintenance.
2. **Strict Boundary Rules**:
   - Flutter UI code **never** calls generated FRB functions directly. All calls go through `EngineGateway` (`packages/kadra_engine`).
   - **No synchronous FFI calls for I/O or rendering**: Synchronous FRB calls (`#[frb(sync)]`) are permitted only for trivialO(1) memory reads. Everything else returns a `Future` or `CancellableJob<T>`.
   - **Coarse-grained commands, binary frame buffers**: Dart sends compact command payloads (`DocumentOp`) to Rust; Rust sends back lightweight state deltas and writes rendered pixels directly to shared GPU textures or pre-allocated `Uint8List` pixel buffers.
   - **Cancellation protocol**: Every long-running job allocates a `job_id` and a Rust `CancellationToken` (`tokio_util::sync::CancellationToken`). Calling `job.cancel()` in Dart invokes `engine.cancel_job(job_id)`, tripping the token so decode/render/AI loops abort at the next checkpoint (< 16 ms latency).

---

## 8. Rendering, Interactive Preview & Export Strategy

### 8.1 Unified Compositor (`kadra_render`)
- Built on **`wgpu`** (Vulkan on Windows/Linux/Android, Metal on macOS/iOS, Direct3D 12 on Windows, WebGPU/WebGL2 on Web) with **`tiny-skia` / `vello`** for 2D vector paths and **`cosmic-text` / `parley`** for multi-script text layout and glyph rasterization.
- Evaluates the `Scene` at timestamp `t_us`:
  1. Resolves all active `SceneNode`s where `in_us <= t_us < out_us`.
  2. Interpolates `Animatable<T>` keyframes at `t_us`.
  3. Fetches decoded video frames / image textures from the media cache.
  4. Composites layers bottom-to-top using WGSL shaders (transforms, rounded corners, drop shadows, color LUTs, chroma key, transitions).

### 8.2 Interactive Preview Pipeline (60 FPS Target)
- **Viewport Overlays in Flutter, Content in Rust Texture**:
  - The artboard/video frame is rendered by `kadra_render` into a Flutter `Texture(textureId: id)` bridged via `irondash_texture` (zero-copy `IOSurface` on macOS/iOS, `D3D11Texture2D` on Windows, GL/Vulkan texture on Linux/Android, and `<canvas>`/`ImageBitmap` on Web, with automatic fallback to `BoxedPixelData` CPU buffers).
  - Selection handles, rotation gizmos, snapping guides, and inline text carets are drawn by Flutter (`CustomPainter`) on top of the `Texture` widget in screen space so gizmos remain razor-sharp at any zoom level.
- **Proxy Workflow & Frame Cache**:
  - When a high-bitrate or 4K video is imported, `kadra_media` queues a background `CancellableJob` to generate a lightweight scrub proxy (e.g., 540p H.264 with 15-frame GOP) and pre-computes an audio peak `.waveform` file.
  - A ring buffer caches decoded frames around the current playhead (`[t - 0.5s, t + 1.5s]`). During fast timeline scrubbing, preview resolution automatically drops to ½ or ¼ (`PreviewQuality.draft`) and restores full resolution on pause.

### 8.3 Deterministic Offline Export Pipeline
- Export never records the screen; it runs an offscreen, frame-accurate render loop in `kadra_media` + `kadra_render`:
  - **Static Design Export (PNG / JPEG / WebP / PDF / SVG)**: Evaluates the page at `t_us = 0` at full print/export resolution (up to 8192×8192 tiled if exceeding GPU `max_texture_dimension_2d`) using original full-resolution assets.
  - **Video Export (MP4 H.264/HEVC, WebM VP9/AV1, GIF, WAV/AAC)**:
    1. Steps `frame_idx` from `0` to `total_frames - 1` (`t_us = frame_idx * 1_000_000 / fps`).
    2. Decodes exact source frames from **original** media files (never proxies).
    3. Composites the frame on the GPU via `kadra_render` into an offscreen target.
    4. Pipes the frame to the platform hardware encoder (or software fallback encoder) and mixes audio tracks at 48 kHz F32 via `kadra_media`.
    5. Streams progress (`JobProgress(fraction, message)`) to Dart and deletes partial output files if cancelled.

---

## 9. Web Platform Architecture & Explicit Limitations

Because browsers do not allow native C FFI or raw OS filesystem access, Web uses dedicated adapters behind `EngineGateway`:

| Subsystem | Native (Windows, macOS, Linux, Android, iOS) | Web Browser (`wasm32-unknown-unknown`) |
| :--- | :--- | :--- |
| **Document Model & Undo/Redo** | `kadra_doc` (Rust native via FRB FFI) | `kadra_doc` (Identical Rust crate compiled to WASM via FRB) |
| **2D / Effect Compositor** | `kadra_render` (`wgpu` Metal / Vulkan / DX12) | WebGPU / WebGL2 / `OffscreenCanvas` |
| **Video Decode & Encode** | FFmpeg (LGPL) + OS Hardware Codecs | **WebCodecs API (`VideoDecoder` / `VideoEncoder` / `AudioData`)** + **Mediabunny** (MPL-2.0 MP4/WebM muxer & demuxer); `ffmpeg.wasm` (LGPL) optional fallback |
| **Project & Asset Storage** | SQLite WAL + local filesystem project folders | **Origin Private File System (OPFS)** + IndexedDB metadata store; File System Access API / `.kadra` download for export |
| **Concurrency** | Rust `tokio` + `rayon` native thread pools | Web Workers (+ `SharedArrayBuffer` when COOP/COEP headers are active, graceful single-worker async fallback otherwise) |

### Documented Web Limitations
1. **Browser Memory Ceiling**: 32-bit `wasm32` memory is capped at 4 GB (practically 1–2 GB on mobile browsers). The Web adapter streams video chunks sequentially through `WebCodecs` + `OPFS` rather than buffering entire video files in WASM linear memory.
2. **Codec Support Variance**: WebCodecs hardware encoding on older mobile browsers (e.g. Firefox for Android) may lack certain profiles; `EngineGateway.info()` probes `VideoEncoder.isConfigSupported()` at startup and disables unsupported export presets in the UI.
3. **Cross-Origin Isolation (COOP/COEP)**: Multi-threaded WASM requires `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp`. The Web adapter is designed to work without `SharedArrayBuffer` by running `WebCodecs` and muxing inside dedicated Web Workers via `postMessage` transferable `VideoFrame`/`ArrayBuffer` objects.

---

## 10. Future Local AI Integration (`kadra_ai`)

- **Zero Cloud Requirement**: All AI features are strictly local, optional, and free. No account registration or paid API keys are required.
- **Rust Trait Abstraction**:
  - `kadra_ai` defines capabilities (`BackgroundRemoval`, `SpeechToSubtitles`, `SmartAutoCrop`, `AudioDenoise`) behind a cancel-safe async trait.
  - **Model Manager**: Lists available open-weight models (e.g., RMBG-1.4 / MODNet quantized ONNX for background removal, Whisper-tiny/base quantized for auto-captions), displays download size and hardware requirements, downloads weights into the user's local app data directory, verifies SHA-256 checksums, and runs inference on background threads via `ort` (ONNX Runtime with CoreML / DirectML / NNAPI / XNNPACK execution providers).
