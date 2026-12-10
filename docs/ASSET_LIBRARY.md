# Asset Library & Media Ingestion (`docs/ASSET_LIBRARY.md`)

This document describes the media asset management, ingestion architecture, format detection, and cross-platform drag-and-drop capabilities implemented in Kadra for stage **P3-03**.

---

## 1. Architectural Overview

The Kadra Asset Library provides a responsive, local-first media management interface that ingests user files (images, audio, video, vector graphics, and fonts) into a content-addressed storage repository backed by Rust:

```
┌─────────────────────────────────────────────────────────────┐
│                      Kadra App (Flutter)                    │
│                                                             │
│  ┌───────────────────────┐       ┌──────────────────────┐  │
│  │   AssetLibraryView    │       │    AssetDropZone     │  │
│  │   (Search / Filters)  │       │(super_drag_and_drop) │  │
│  └──────────┬────────────┘       └──────────┬───────────┘  │
│             │                               │              │
│             ▼                               ▼              │
│  ┌──────────────────────────────────────────────────────┐  │
│  │             assetsProvider / Riverpod State          │  │
│  └──────────────────────────┬───────────────────────────┘  │
└─────────────────────────────┼───────────────────────────────┘
                              │
                    Engine & Gateway Boundary
                              │
┌─────────────────────────────┼───────────────────────────────┐
│              packages/kadra_engine (Pure Dart)              │
│                                                             │
│   ┌─────────────────────┐       ┌────────────────────────┐  │
│   │ NativeAssetGateway  │       │   WebEngineGateway /   │  │
│   │ (Desktop / Mobile)  │       │    FakeAssetGateway    │  │
│   └──────────┬──────────┘       └────────────────────────┘  │
└──────────────┼──────────────────────────────────────────────┘
               │ flutter_rust_bridge FFI
┌──────────────┼──────────────────────────────────────────────┐
│                  rust/crates/kadra_core                     │
│                                                             │
│   ┌─────────────────────────────────────────────────────┐   │
│   │       AssetSession (open / import / verify)         │   │
│   └──────────────────────────┬──────────────────────────┘   │
└──────────────────────────────┼──────────────────────────────┘
                               │
┌──────────────────────────────┼──────────────────────────────┐
│                 rust/crates/kadra_storage                   │
│                                                             │
│   ┌─────────────────────────────────────────────────────┐   │
│   │  AssetStore (Content-Addressed SHA-256 Storage)     │   │
│   │  - detect_and_verify_media (Magic byte verification)│   │
│   │  - SQLite Metadata & Content Deduplication          │   │
│   └─────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────┘
```

---

## 2. Ingestion Mechanics: File Picker & Drag-and-Drop

### 2.1 File Picker (`file_selector`)
- In production, clicking the **Import** button invokes `file_selector.openFiles(acceptedTypeGroups: ...)` supporting all common image, video, audio, and SVG extensions.
- In automated widget and unit tests, `filePickerCallbackProvider` allows overriding file selection with pure in-memory paths without requiring OS dialog interaction.

### 2.2 Drag-and-Drop (`super_drag_and_drop`)
- Integrated via `AssetDropZone`, wrapping the entire library view.
- Supports native desktop OS file drops (GNOME/KDE on Linux, macOS Finder, Windows Explorer) and Web browser drop sessions.
- Multi-file drops are extracted asynchronously via `Formats.fileUri`.
- Duplicate drop event firing within a 200ms debounce threshold is suppressed to prevent event bounce.
- Interactive hover feedback activates a distinctive accent border and overlay banner (`Drop media files to import`).
- Test hooks `simulateHover(bool)` and `simulateDrop(List<String>)` enable rigorous headless widget testing without native drag daemons.

---

## 3. Strict Media Format Detection & Integrity

Media files are inspected using a two-tier verification strategy in `kadra_storage::asset_store::detect_and_verify_media`:

1. **Extension Filter:** Fast preliminary triage against supported media types (`png`, `jpg`, `jpeg`, `gif`, `webp`, `bmp`, `mp4`, `mov`, `mkv`, `webm`, `avi`, `mp3`, `wav`, `ogg`, `flac`, `aac`, `m4a`, `svg`, `ttf`, `otf`, `woff`, `woff2`).
2. **Magic Byte Signature Inspection:** Reads up to the first 1024 bytes of the physical file to verify genuine binary signatures:
   - **PNG:** `\x89PNG\r\n\x1a\n`
   - **JPEG:** `\xFF\xD8\xFF`
   - **GIF:** `GIF87a` / `GIF89a`
   - **WebP:** `RIFF....WEBP`
   - **BMP:** `BM`
   - **MP4 / MOV:** `....ftyp` (ISO Base Media File Format)
   - **MKV / WebM:** `\x1A\x45\xDF\xA3` (EBML header)
   - **AVI:** `RIFF....AVI `
   - **MP3:** ID3v2 tag (`ID3`) or MPEG frame sync (`\xFF\xFB`, `\xFF\xF3`, `\xFF\xF2`)
   - **WAV:** `RIFF....WAVE`
   - **FLAC:** `fLaC`
   - **OGG:** `OggS`
   - **SVG:** Valid UTF-8 XML containing `<svg`
   - **Font:** OpenType / TrueType signatures (`\x00\x01\x00\x00`, `OTTO`, `wOFF`, `wOF2`)

Disguised files (such as `.txt` files renamed to `.png` or empty files) are rejected atomically with `StorageError::InvalidAssetData`.

---

## 4. SHA-256 Deduplication & Content-Addressed Organization

- Every ingested file is hashed via SHA-256 in a streaming buffer (64 KiB chunks).
- Storage layout is partitioned by the first two characters of the digest:
  ```
  assets/
    ├── ab/
    │   └── ab89f134...c4.png
    └── 3f/
        └── 3f0812aa...91.mp4
  ```
- **Deduplication:** When an identical file (matching SHA-256) is imported again, `AssetStore` returns the existing `AssetRecord` with `isDeduplicated: true`. No duplicate disk space is consumed.
- **Integrity Verification:** `verifyAssetIntegrity(assetId)` streams the stored file, recomputes the SHA-256 checksum, and compares it to the indexed metadata. Returns `AssetIntegrityStatus.valid`, `corrupted`, or `missing`.

---

## 5. Error Isolation & Batch Resilience

- Ingesting a batch of files (e.g. 10 files where 2 are corrupt or unsupported) is **non-blocking**:
  - Valid files are successfully imported and immediately rendered in the UI grid.
  - Erroneous files are caught individually without halting the remaining queue.
  - `AssetBatchBanner` appears at the top of the library with detailed metrics:
    `Imported 8 files (2 files failed) · 1 duplicate file skipped`
    along with expandable details for each failed file path.

---

## 6. Design System & Accessibility Compliance

- Built strictly with `package:kadra_design` and `package:flutter/widgets.dart`.
- **Zero Material 3 or Cupertino** widgets or icons.
- All controls (`AppButton`, `AppPressable`, `AppTextField`, `AppIcon`, `AssetCard`) respect focus nodes, keyboard navigation (`Enter`, `Space`), and accessibility semantics (`semanticLabel: 'Delete filename.mp4'`).
- Adaptive responsive layout: smoothly scales from wide desktop multi-column grids down to single-column mobile viewports without layout overflows.
