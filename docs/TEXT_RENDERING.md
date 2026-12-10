# Deterministic Text Shaping & Font Asset Sync (`docs/TEXT_RENDERING.md`)

This document describes the typography and text rendering subsystem of **Kadra** introduced in **P4-04**, powered by `cosmic-text`, `swash`, `fontdb`, and integrated with `kadra_render` (`CpuBackend`) and `kadra_storage` (`AssetStore`).

---

## 1. Architectural Principles & Goals

1. **Deterministic Typography Across Platforms:**
   Rendering text must produce byte-for-byte identical results regardless of host operating system or system-installed fonts. The engine does NOT query host system font directories (e.g. `/usr/share/fonts`, Windows Fonts).
2. **Deterministic Embedded Fallbacks:**
   The engine bundles compact, high-quality permissive Apache-2.0 fallback fonts (`Noto Sans` for Latin/Cyrillic/Greek and `Noto Sans Arabic` for complex BiDi scripts) directly in binary memory.
3. **Content-Addressed Dynamic Font Sync:**
   User-imported fonts are ingested into the SQLite-backed `AssetStore` with SHA-256 deduplication and synced into `FontManager` on document open without redundant disk reads.
4. **Advanced OpenType & BiDi Shaping:**
   Uses `cosmic-text` (v0.19.0) with advanced shaping enabled:
   - Unicode Bidirectional Algorithm (LTR / RTL mixed scripts).
   - Complex script shaping and cursive joining (Arabic, Hebrew).
   - Standard and discretionary OpenType ligatures (e.g. `fi`, `fl`, `ffi`).
   - Kerning pairs and glyph metric positioning.
   - Word wrapping (`Wrap::Word`) and paragraph alignment (`Left`, `Center`, `Right`, `Justified`).
5. **Arbitrary 2D Affine Transformations:**
   Rendered text seamlessly participates in Kadra's 2D scene graph: arbitrary position, rotation, scale, anchor point, opacity compounding, and blend modes.
6. **Pure-Dart & FFI Isolation:**
   Typography management is exposed across FFI in `kadra_core` and wrapped in pure Dart in `packages/kadra_engine` (`EngineLoadedFont`, `EngineRenderSession`) without any Flutter widget or engine dependencies.

---

## 2. Text Shaping & Rasterization Pipeline

```mermaid
graph TD
    TextNode["TextNode (text, font_family, font_size, weight, alignment, line_height, font_asset_id)"] --> SceneGraph["Scene Graph Evaluator"]
    SceneGraph --> DrawText["DrawCommand::DrawText"]
    DrawText --> FM["FontManager (Arc&lt;Mutex&lt;FontManager&gt;&gt;)"]
    FM --> Shaper["TextShaper::shape()"]
    Shaper --> Buffer["cosmic_text::Buffer (Advanced Shaping)"]
    Buffer --> Layout["LayoutRunIter (Glyph Positions & Baseline Metrics)"]
    Layout --> Rasterizer["SwashCache (Glyph Bitmap Generation)"]
    Rasterizer --> Blit["Alpha Blending into Local Text Pixmap"]
    Blit --> Transform["tiny_skia Pattern & Affine Matrix (Position, Rotation, Scale)"]
    Transform --> Canvas["tiny_skia Canvas Compositing (Porter-Duff Over)"]
```

### 2.1 Shaping Execution (`TextShaper`)
Given `TextShapingParams`:
1. Constructs a `cosmic_text::Buffer` with font size and line height metrics.
2. Applies layout constraints: bounding box width and height enable `Wrap::Word`.
3. Sets text with `Shaping::Advanced` and specified `Align`.
4. Evaluates `layout_runs()`:
   - Computes physical glyph positions `physical((0.0, line_y), 1.0)`.
   - Records line baseline `line_y`, `line_top`, `line_height`.
   - Computes tight visual bounding box `Rect::new(min_x, min_y, max_x - min_x, max_y - min_y)`.
   - Detects missing glyphs (font fallback triggers if glyph ID is 0).

### 2.2 Glyph Rasterization & Software Compositing (`CpuBackend`)
1. Allocates a local `tiny_skia::Pixmap` sized to the layout bounds.
2. Iterates shaped glyphs and invokes `swash_cache.with_pixels(font_system, cache_key, color, |px, py, pixel_color| ...)`.
3. Blends rasterized glyph pixels into the local pixmap using integer Porter-Duff Over:
   $$A_{out} = A_{src} + A_{dst} \cdot (1 - A_{src})$$
   $$C_{out} = C_{src} \cdot A_{src} + C_{dst} \cdot (1 - A_{src})$$
4. Constructs a `tiny_skia::Pattern` from the local pixmap and applies the node's affine transformation matrix `skia_transform`.
5. Fills the bounding path onto the target canvas with bilinear filtering, respecting opacity and blend modes.

---

## 3. Font Asset Synchronization (`FontManager`)

### 3.1 Content Addressing & Validation
- **Magic Bytes Validation:** Every loaded font is validated against known signatures (`0x00010000`, `OTTO`, `ttcf`, `true`, `typ1`, `wOFF`, `wOF2`). Corrupt or truncated files are rejected with `TextError::CorruptFont`.
- **SHA-256 Deduplication:** When importing fonts, the SHA-256 hash is computed. If the font data is already loaded in `FontSystem`, existing face IDs are reused, avoiding memory duplication.

### 3.2 Opening Existing Projects
When a project is opened:
1. `SceneRenderer::sync_fonts(asset_store, project)` iterates `project.assets` where `kind == AssetKind::Font`.
2. If already loaded by asset ID or hash, it links the asset ID alias and skips disk I/O.
3. If not yet loaded, it loads the binary data from the content-addressed asset store (`{hash[0..2]}/{hash}.{ext}`) and parses font faces.
4. Missing files are logged gracefully without halting project rendering.

---

## 4. Hit-Testing & Spatial Bounds

Text nodes dynamically report spatial bounds without hardcoded estimates:
1. `compute_scene_node_bounds` uses `TextShaper::shape` to calculate the exact layout bounds.
2. If the user set explicit dimensions on the text box, those dimensions are respected; otherwise, the natural text layout dimensions are used.
3. `hit_test` transforms canvas touch/mouse coordinates through the inverse transformation matrix $M^{-1}$ to test against the computed layout rect.

---

## 5. Verification & Test Suite

The text rendering subsystem is verified by 25 exhaustive tests in `rust/crates/kadra_render/tests/text_rendering_tests.rs`:
1. `test_1_latin_text_shaping` — Latin basic shaping and metrics.
2. `test_2_cyrillic_text_shaping` — Cyrillic Unicode shaping.
3. `test_3_mixed_unicode_shaping` — Mixed Latin + Cyrillic in a single run.
4. `test_4_diacritics_shaping` — Combining diacritics and accents.
5. `test_5_ligatures_shaping` — OpenType standard ligatures (`fi`, `fl`).
6. `test_6_kerning_metrics` — Kerning pairs adjust horizontal advancement.
7. `test_7_word_wrapping` — Multi-line word wrapping within box constraints.
8. `test_8_text_alignment` — Center and right alignment line metrics.
9. `test_9_line_height` — Custom line height multipliers.
10. `test_10_bidi_text_shaping` — RTL Arabic text shaping and cursive joining.
11. `test_11_empty_string` — Zero-sized metrics and safe early return.
12. `test_12_long_string_multiline` — Stress test with 50+ words wrapped.
13. `test_13_missing_glyph_handling` — Graceful `.notdef` fallback detection.
14. `test_14_missing_font_fallback` — Fallback to default family when font is unknown.
15. `test_15_corrupt_font_rejected` — Magic byte and parsing rejection.
16. `test_16_import_font_to_asset_store` — Ingestion into SQLite asset store.
17. `test_17_font_deduplication` — Identical font bytes produce deduplicated asset.
18. `test_18_reopen_document_font_sync` — Reopening project synchronizes fonts.
19. `test_19_render_text_to_rgba8` — Software rasterization to RGBA8 buffer.
20. `test_20_text_opacity` — Node opacity compounds onto rendered text.
21. `test_21_rotated_text_block` — 45-degree rotated text block rendering.
22. `test_22_hit_test_text_node` — Accurate spatial bounds hit-testing.
23. `test_23_render_determinism` — Multiple independent runs produce byte-for-byte identical output.
24. `test_24_document_immutability` — Rendering leaves document model completely untouched.
25. `test_25_resource_cleanup` — Proper release of text buffers and caches.

---

## 6. P4-05 Stabilization Updates (Font Asset Identity Synchronization)

- **Asset-ID First Resolution (`FontManager::resolve_font`):** Text shaping in `CpuBackend::DrawText`, `hit_test_with_fonts`, and `compute_scene_node_bounds_with_fonts` resolves fonts via `font_asset_id` first (falling back deterministically to family/builtin fallback with `asset_missing: true` if an asset is absent).
- **RenderSession Bounds Accuracy:** `RenderSession::hit_test` and `RenderSession::get_scene_node_bounds` pass the session's live `FontManager` into text shaping so selection boxes and gizmos reflect loaded project fonts.
- **Atomic UI Identity Updates:** `TypographyInspectorSection` lists only actually loaded `EngineLoadedFont` faces and available weights, updates `(fontFamily, fontWeight, fontAssetId)` atomically in 1 Undo entry, uses sentinel `TextNodeSnapshot.copyWith` to explicitly clear `fontAssetId: null` when switching to builtin fonts, and never deletes project fonts from `AssetStore` when unselected.
- **Regression Coverage:** Covered by Rust tests 15–20 in `rust/crates/kadra_render/tests/p4_05_stabilization_tests.rs`, Flutter widget tests 9–11 & 24 in `app/test/p4_05_stabilization_test.dart`, and real Linux FFI integration test `Native FFI #3` in `packages/kadra_engine/test/p4_05_native_integration_test.dart`.
