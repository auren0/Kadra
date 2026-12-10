# Third-Party Licenses & Compliance

Kadra is a completely free, local-first application. Every runtime dependency,
bundled font, icon set, and media codec must use a permissive or weak-copyleft
license compatible with free multi-platform distribution.

## Current Direct Dependencies

| Component | Version | License | Usage |
| :--- | :--- | :--- | :--- |
| Flutter SDK (`widgets`, `services`, `foundation`, `rendering`, `painting`) | 3.50.1 (Dart 3.14.0) | BSD-3-Clause | Core UI framework (`WidgetsApp`) |
| `flutter_riverpod` / `riverpod` | 3.5.0 | MIT | Application & editor state management |
| `file_selector` | 1.1.0 | BSD-3-Clause | Native and Web file picker dialogs |
| `super_drag_and_drop` | 0.9.1 | MIT | Desktop and Web drag-and-drop file ingestion |
| `ffi` | 2.1.3 | BSD-3-Clause | Native C FFI utilities and memory management |
| `fluentui_system_icons` | 1.1.273 | MIT | Exclusive UI icon set (Regular & Filled) |
| `meta` | 1.16.0 | BSD-3-Clause | Annotations in `kadra_engine` |
| `serde` / `serde_derive` | 1.0.229 | MIT OR Apache-2.0 | Serialization framework in `kadra_doc` and `kadra_storage` |
| `serde_json` | 1.0.154 | MIT OR Apache-2.0 | JSON serialization/deserialization in `kadra_doc` and `kadra_storage` |
| `rusqlite` (bundled SQLite 3.49.1) | 0.33.0 | MIT (SQLite: Public Domain) | Local transactional project database & WAL mode in `kadra_storage` |
| `sha2` | 0.10.9 | MIT OR Apache-2.0 | Cryptographic SHA-256 content addressing in `kadra_storage` |
| `hex` | 0.4.3 | MIT OR Apache-2.0 | Hexadecimal hash encoding in `kadra_storage` |
| `thiserror` / `thiserror-impl` | 2.0.21 | MIT OR Apache-2.0 | Ergonomic typed error derivation in `kadra_storage` and `kadra_render` |
| `tiny-skia` / `tiny-skia-path` | 0.12.0 | BSD-3-Clause | Pure-Rust software 2D rasterizer in `kadra_render` |
| `image` (features: `png`, `jpeg`) | 0.25.x | MIT OR Apache-2.0 | PNG & JPEG image decoding and dimension probing in `kadra_render` |
| `cosmic-text` (with `swash`) | 0.19.0 | MIT OR Apache-2.0 | Deterministic text shaping, BiDi, ligatures, line breaking in `kadra_render` |
| `swash` | 0.2.10 | MIT OR Apache-2.0 | Font rasterization and glyph positioning in `kadra_render` |
| `fontdb` | 0.23.0 | MIT | In-memory font face database and metadata indexing in `kadra_render` |
| `tempfile` | 3.27.0 | MIT OR Apache-2.0 | Temporary directory test isolation in `kadra_storage` (dev only) |
| `flutter_lints` / `lints` | 6.0.0 | BSD-3-Clause | Static analysis (dev only) |
| `test` / `flutter_test` | 1.32.0 | BSD-3-Clause | Unit & widget testing (dev only) |

## Planned Native / Web Media & Core Dependencies

| Component | Target | License | Compliance Policy |
| :--- | :--- | :--- | :--- |
| `flutter_rust_bridge` | All | MIT | Dart ↔ Rust FFI / WASM codegen |
| `wgpu` / `vello` / `tiny-skia` | All | MIT OR Apache-2.0 | GPU & CPU 2D/video compositing |
| `cosmic-text` / `parley` / `fontdue` | All | MIT OR Apache-2.0 | Deterministic text shaping & rasterization |
| `rusqlite` (bundled SQLite) | Native | MIT (SQLite: Public Domain) | Local project database & WAL undo/autosave |
| FFmpeg (`libavcodec`, `libavformat`, `libavfilter`, `libswscale`) | Desktop / Mobile | **LGPL-2.1-or-later** | Must be compiled **without** `--enable-gpl` and **without** `--enable-nonfree`. Link dynamically where required by platform rules and include attribution & source/build config in distribution. |
| Platform Hardware Codecs (VideoToolbox, MediaCodec, Media Foundation, VAAPI, WebCodecs) | All | OS / Browser provided | Preferred path for H.264 / HEVC / AAC / VP9 / AV1 decode & encode |
| Cisco OpenH264 / `rav1e` / `libvpx` | Desktop / Mobile | BSD-2-Clause / BSD-3-Clause | Royalty-free / patent-covered software fallback encoders (avoid bundling GPL `x264`/`x265` in default builds) |
| `Mediabunny` | Web | MPL-2.0 | Pure-TypeScript WebCodecs MP4/WebM/MKV muxer & demuxer |
| `ort` (ONNX Runtime) | Native / Web | MIT | Optional local AI inference runtime |

## Bundled Fonts Policy (`packages/kadra_design/assets/fonts/`)

- Only fonts licensed under **SIL Open Font License 1.1 (OFL-1.1)**, **Apache-2.0**,
  or **MIT** may be committed to `packages/kadra_design/assets/fonts/`.
- Each font family directory must include its original license file (e.g. `OFL.txt`)
  and be registered in `FontRegistry` with its SPDX identifier and listed in
  this document.
