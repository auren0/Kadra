# Architecture Decision Records (`DECISIONS.md`)

This document records the foundational architectural decisions for **Kadra** so that developers and AI agents can understand *why* the system is structured as it is without losing context.

---

## ADR-0001: Dart Pub Workspace + Cargo Workspace Monorepo

- **Status:** Accepted & Implemented (Dart workspace active; `rust/` directory prepared for Phase P1)
- **Context:** Kadra consists of a Flutter multi-platform shell (`app/`), a strict Material-free design system (`packages/kadra_design`), a pure-Dart engine contract (`packages/kadra_engine`), and a multi-crate Rust core (`rust/crates/*`). Managing separate `pubspec.lock` files across local packages causes version drift and slow dependency resolution.
- **Decision:** Use Dart's native **Pub Workspace** (`workspace:` in root `pubspec.yaml` and `resolution: workspace` in each package) with a single shared `pubspec.lock` at the repository root. Pair it with a single Cargo workspace in `rust/Cargo.toml`.
- **Consequences:**
  - Enforces compile-time dependency boundaries (`kadra_design` cannot import `kadra_app`; `kadra_engine` cannot import Flutter widgets).
  - A single `flutter pub get` at the repository root resolves all packages.

---

## ADR-0002: Custom Design System on `WidgetsApp` Without Material 3 or Cupertino

- **Status:** Accepted & Implemented (`packages/kadra_design`, `app/lib/src/app.dart`)
- **Context:** Starting in Flutter 3.47+, `package:flutter/material.dart` is deprecated and decoupled into standalone `material_ui` and `cupertino_ui` packages. Product requirements mandate a completely custom design system with zero visual or architectural dependency on Material 3.
- **Decision:**
  1. Remove `material_ui` and `cupertino_ui` from `dependencies` and set `uses-material-design: false` in `app/pubspec.yaml`.
  2. Build the root application on `WidgetsApp` + `AppThemeScope` (`InheritedWidget` providing `AppThemeData`, `DefaultTextStyle`, and `IconTheme`).
  3. Build all interactive controls (`AppButton`, `AppIconButton`, `AppSurface`, navigation bars) on top of a shared `AppPressable` primitive (`FocusableActionDetector` + `GestureDetector` + `Semantics`).
- **Consequences:**
  - Zero Material ripple effects, elevation tints, or unwanted Material font bundles.
  - We own overlays, dialogs, tooltips, and text input chrome explicitly in `packages/kadra_design`.

---

## ADR-0003: Exclusive Use of Microsoft Fluent UI System Icons via `AppIcon`

- **Status:** Accepted & Implemented (`packages/kadra_design/lib/src/icons/`)
- **Context:** The UI must exclusively use Microsoft Fluent UI System Icons (`fluentui_system_icons: ^1.1.273`, MIT license), support both Regular and Filled variants, and route all icon usage through a centralized `AppIcon`.
- **Decision:**
  1. Only `packages/kadra_design/lib/src/icons/app_icons.dart` is permitted to import `package:fluentui_system_icons/fluentui_system_icons.dart`.
  2. Every semantic icon in `AppIcons` is an `AppIconGlyph` storing four verified `IconData` constants: `regular20`, `filled20`, `regular24`, and `filled24`.
  3. `AppIcon(glyph, filled: ..., size: ...)` resolves the 20 px master for sizes `<= 22` and the 24 px master for sizes `> 22`.
- **Consequences:**
  - Regular → Filled state transitions (e.g. selected tab or tool button) are guaranteed to work for every icon in `AppIcons.all` (verified by unit tests in `design_system_test.dart`).

---

## ADR-0004: Central `FontRegistry` and `AppTypography` with Future `assets/fonts` Support

- **Status:** Accepted & Implemented (`packages/kadra_design/lib/src/typography/`)
- **Context:** The application must work out of the box before custom font files are committed, allow seamless addition of bundled UI fonts in `packages/kadra_design/assets/fonts/`, and support user-imported fonts for design/video documents.
- **Decision:**
  1. `FontRegistry` decouples semantic font roles (`FontRole.ui`, `FontRole.mono`, `FontRole.display`) from concrete font families and tracks each font's `FontSource` (`bundled`, `system`, `userImported`) and SPDX license.
  2. When `FontRegistry.defaults()` maps a role to `FontFamilyDescriptor.systemDefault`, `AppTypography.build` emits `fontFamily: null` (platform system font). When switched to a `FontSource.bundled` descriptor, it emits `fontFamily: descriptor.family` and `package: 'kadra_design'`.
  3. Runtime document fonts are loaded via `FontRegistry.loadRuntimeFont` (`FontLoader`) and their raw bytes are persisted in the project asset store so the Rust exporter renders identical glyphs.
- **Consequences:**
  - Adding or changing UI fonts requires zero edits to feature widgets.

---

## ADR-0005: Hybrid State Management (Riverpod 3.5 + High-Frequency Listenables)

- **Status:** Accepted & Implemented (`app/lib/src/providers.dart`)
- **Context:** Video scrubbing and canvas gizmo manipulation run at 60–120 Hz, whereas project/layer/inspector mutations run at user-action cadence. Putting 120 Hz pointer coordinates into global app state causes full widget tree rebuilds and jank.
- **Decision:**
  - Use **`flutter_riverpod` (`^3.5.0`)** for dependency injection (`engineGatewayProvider`), app/session state (`themeModeProvider`), and structural document state.
  - Use local `ValueNotifier` / `ChangeNotifier` tickers wired directly to `CustomPainter(repaint: ...)` or `ValueListenableBuilder` for 60–120 Hz playhead and canvas transform interactions, committing an atomic command to the engine only when a gesture finishes.

---

## ADR-0006: `flutter_rust_bridge` v2.13 Behind `EngineGateway` & Cooperative `CancellableJob`

- **Status:** Accepted & Partially Implemented (`packages/kadra_engine`)
- **Context:** Heavy computation must live in Rust without blocking the Flutter UI thread, must be cancellable, and must remain testable in pure Dart and adaptable on Web.
- **Decision:**
  1. Define the pure-Dart `EngineGateway` contract, `EngineCapability` set, and `CancellableJob<T>` / `CancellationToken` / `JobProgress` / `JobOutcome<T>` in `packages/kadra_engine`.
  2. Provide `FakeEngineGateway` for deterministic widget tests and early UI development.
  3. Implement the production gateway using `flutter_rust_bridge` (`2.13.0`), pairing Dart's `CancellationToken` with `tokio_util::sync::CancellationToken` on the Rust side.

---

## ADR-0007: Unified Scene-Graph + Timeline Document Model & SQLite WAL Storage

- **Status:** Accepted (Scheduled for Phase P2)
- **Context:** Canva-style static designs (pages, layers, vector/text nodes) and InShot-style videos (tracks, clips, transitions, audio keyframes) share 80% of their 2D layout, styling, and compositing logic.
- **Decision:**
  - Represent every project as a `Project` containing `Scene`s, where each `Scene` holds both a spatial node tree (`SceneNode`) and temporal `Track`s with `[in_us, out_us)` intervals and `Animatable<T>` properties (timestamps in integer microseconds `i64`).
  - Persist projects locally in an SQLite database (WAL mode) containing an append-only operation log (`op_log`) for instant autosave, crash recovery, and persistent Undo/Redo, alongside content-addressed media files (`assets/<blake3_hash>.<ext>`).

---

## ADR-0008: Dual Media & Rendering Pipeline (Native `wgpu` + FFmpeg LGPL vs. Web `WebCodecs`)

- **Status:** Accepted (Scheduled for Phases P4–P8)
- **Context:** Native C FFmpeg libraries and native GPU texture sharing (`irondash_texture`) cannot execute inside browser sandboxes without severe performance penalties (`ffmpeg.wasm` lacks hardware acceleration and consumes excessive RAM).
- **Decision:**
  - **Native (Windows, macOS, Linux, Android, iOS):** Rust `wgpu` compositor sharing frames with Flutter via external textures (`irondash_texture`), paired with LGPL FFmpeg + OS hardware video decoders/encoders.
  - **Web:** Compile `kadra_doc` and core logic to WASM (`wasm32-unknown-unknown`), render to WebGPU/WebGL2 `<canvas>`, and handle video/audio demuxing, hardware decoding/encoding, and muxing via browser **WebCodecs API** + **Mediabunny** (MPL-2.0), keeping `ffmpeg.wasm` (LGPL) strictly as an optional fallback.

---

## ADR-0009: Strict Permissive / Weak-Copyleft Licensing & Zero-Cloud Policy

- **Status:** Accepted & Enforced (`docs/THIRD_PARTY_LICENSES.md`)
- **Context:** Kadra must remain 100% free with no mandatory accounts, paid APIs, or GPL license contamination.
- **Decision:**
  - Accept only MIT, Apache-2.0, BSD-2/3-Clause, MPL-2.0, ISC, Public Domain, and OFL-1.1 (for fonts) dependencies in the core codebase.
  - Configure FFmpeg strictly under **LGPL-2.1-or-later** (never `--enable-gpl` or `--enable-nonfree`) and prefer OS hardware encoders or BSD-licensed Cisco OpenH264 / `libvpx` / `rav1e`.

---

## ADR-0010: Deterministic Hierarchical Composition, Effective Lock Semantics, Font Asset Identity & Serialized Gesture Transactions

- **Status:** Accepted & Implemented (P4-05 Stabilization)
- **Context:** Audit of P4-05 revealed four structural divergences between `kadra_doc`, `kadra_render`, and Flutter UI: (1) ancestor group locks did not propagate to descendants, (2) `ReorderNode` only mutated `scene.nodes` indices while the renderer sorted by `(track_z_index, track_idx, z_index, node_idx)` and ignored `GroupNode.children_ids`, (3) font selection relied on family name strings rather than stable `font_asset_id` / builtin identity, and (4) `AppSlider` emitted discrete ops per pointer move without serialized gesture transactions.
- **Decision:**
  1. **Computed Effective Lock:** `effective_locked` is strictly a derived runtime property (`node.is_locked || any_ancestor.is_locked`, computed with cycle guards) exposed via `NodeBoundsInfo` / `SceneNodeBounds` / `EngineNodeBounds` and never serialized to Project JSON. Locking never alters rendered pixels and never mutates descendants' own `is_locked` flags.
  2. **Unified Hierarchical Composition Order:** `Scene::composition_order_indices()` in `kadra_doc` defines the single canonical bottom-to-top painter's order (roots ordered by `(track_z_index, track_idx, z_index, node_idx)`, children inside a group ordered by `(z_index, children_ids_pos, node_idx)`). `CpuBackend`, `hit_test`, `compute_scene_node_bounds`, and `LayerTreePanel` (reversed top-to-bottom) all consume this exact order. `DocumentOp::ReorderNode` supports backward-compatible scoped sibling fields (`to_sibling_index`, `validate_parent`, `target_parent_id`, `validate_track`, `target_track_id`, `new_z_index`, `old_z_index`, `new_children_ids`), rejects cross-group/cross-track drops, synchronizes `GroupNode.children_ids`, suppresses no-op Undo records, and is 100% reversible.
  3. **Stable Font Asset Identity:** `FontManager::resolve_font(font_asset_id, family, weight)` prioritizes `font_asset_id`, preserves asset store entries when unselected, and handles missing assets gracefully. `TextNodeSnapshot.copyWith` uses a sentinel to distinguish omitted vs explicit `null` clearing. Switching fonts updates `(font_family, font_weight, font_asset_id)` atomically in one Undo record.
  4. **Serialized Gesture Transactions:** `AppSlider` exposes `onChangeStart`/`onChanged`/`onChangeEnd`/`onChangeCancel` across pointer, touch, keyboard, accessibility, pointer-cancel, and dispose lifecycles. `CommandProcessor::ActiveGesture` coalesces transform, opacity, text, shape style, and text style updates into a single Undo record (or zero on no-op/cancel). `CanvasEditorController` and `CanvasInteractionController` serialize all async operations on a zone-safe FIFO queue with generation invalidation and exclusive panel gesture ownership.
