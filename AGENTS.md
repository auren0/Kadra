# AI Agent Guide & Engineering Playbook (`AGENTS.md`)

Read this file first before modifying any code in the **Kadra** repository. Also consult `DEVELOPMENT_STATUS.md` for the current verification state, `ARCHITECTURE.md` for system design, `DECISIONS.md` for ADRs, and `ROADMAP.md` for the next task.

---

## 1. Non-Negotiable Architectural Invariants

1. **NO Material 3 or Cupertino anywhere in the codebase:**
   - Never import `package:flutter/material.dart`, `package:material_ui/material_ui.dart`, `package:flutter/cupertino.dart`, or `package:cupertino_ui/cupertino_ui.dart`.
   - Never set `uses-material-design: true` in `app/pubspec.yaml`.
   - Build all widgets using `package:flutter/widgets.dart` and `package:kadra_design/kadra_design.dart`.
2. **Microsoft Fluent UI System Icons ONLY via `AppIcon` & `AppIcons`:**
   - `packages/kadra_design/lib/src/icons/app_icons.dart` is the **only** file allowed to import `package:fluentui_system_icons/fluentui_system_icons.dart`.
   - Every icon in `AppIcons` must define all four verified variants (`regular20`, `filled20`, `regular24`, `filled24`) in an `AppIconGlyph` and be added to `AppIcons.all`.
   - Never invent icon identifiers without verifying they exist in `fluentui_system_icons` (`1.1.273`) and running `flutter test packages/kadra_design/test/design_system_test.dart`.
3. **Typography & Fonts via `FontRegistry` and `AppTypography`:**
   - Never hardcode font sizes or `TextStyle` objects in feature widgets; always use `AppTheme.of(context).typography` (`display`, `title`, `heading`, `body`, `bodyStrong`, `label`, `caption`, `mono`).
   - Bundled UI fonts go in `packages/kadra_design/assets/fonts/<Family>/` under permissive licenses (OFL-1.1 / Apache-2.0 / MIT) and are registered in `FontRegistry.defaults()`.
4. **Strict Package Boundaries:**
   - `packages/kadra_engine` is pure Dart (no Flutter dependency).
   - `packages/kadra_design` depends only on `flutter` (`widgets.dart`) and `fluentui_system_icons` (no Riverpod or engine dependency).
   - `app` connects `kadra_design`, `kadra_engine`, and `flutter_riverpod`.
5. **Non-Blocking & Cancellable Engine Operations:**
   - All heavy work must run asynchronously behind `EngineGateway` and return a `CancellableJob<T>` (or `Future` for fast metadata queries) with cooperative `CancellationToken` support.
6. **Web Compatibility by Design:**
   - Never assume `dart:io` `File` or native C FFI exists on Web. Gate platform specifics behind `EngineGateway` and `EngineCapability`.

---

## 2. Environment & Toolchain Notes

- **Workspace Root:** `/home/auren/Projects/kadra`
- **Flutter / Dart SDK Path:** `/home/auren/Development/flutter/bin/flutter` and `/home/auren/Development/flutter/bin/dart` (Flutter `3.50.1`, Dart `3.14.0`).
  - *Note for sandboxed execution:* If `/home/auren/Development/flutter/bin` is not mounted inside the default command sandbox, run Flutter/Dart CLI commands with `BypassSandbox: true`.
- **System FFmpeg:** `/usr/bin/ffmpeg` (FFmpeg `9.0.2`).
- **Rust Toolchain (`cargo` / `rustc`):** Not currently installed in the host environment (`/home/auren/.cargo/bin` is absent). Installing `rustup` is the prerequisite for starting Phase P1 (`ROADMAP.md`).

---

## 3. Verification Checklist (Run After Every Change)

From `/home/auren/Projects/kadra`:

```bash
# 1. Resolve workspace dependencies
/home/auren/Development/flutter/bin/flutter pub get

# 2. Verify formatting (zero changes allowed)
/home/auren/Development/flutter/bin/dart format --output=none --set-exit-if-changed app packages

# 3. Run static analysis across all workspace packages
/home/auren/Development/flutter/bin/flutter analyze

# 4. Run all unit and widget test suites
/home/auren/Development/flutter/bin/flutter test app/test packages/kadra_design/test packages/kadra_engine/test
```

Once `rust/Cargo.toml` is created in Phase P1 and `cargo` is installed, also run:

```bash
cd /home/auren/Projects/kadra/rust && cargo check --workspace && cargo test --workspace
```

---

## 4. Coding & Testing Guidelines for Agents

- **Keep changes small and focused:** Implement one task ID from `ROADMAP.md` at a time.
- **Never claim a test passed without running it:** Always record actual command outputs in `DEVELOPMENT_STATUS.md`.
- **Accessibility & Multi-Input First:** Every custom control must use `AppPressable` (or `FocusableActionDetector` + `Semantics`), provide a `semanticLabel` when icon-only, support keyboard navigation (`Tab`, `Enter`, `Space`), and respect `AppTheme.of(context).density.minHitTarget`.
- **License Hygiene:** Before adding any dependency to `pubspec.yaml` or `Cargo.toml`, check its license and add it to `docs/THIRD_PARTY_LICENSES.md`.

---

## 5. Token-Saving Rules for Agents

- Never read `build/`, `target/`, `.dart_tool/`, or generated files (`*.g.dart`, `frb_generated.*`) unless debugging codegen.
- Search with `rg -n` first; read only targeted line ranges (`StartLine`/`EndLine`), not whole large files.
- Keep replies concise: summarize diffs, file paths, and command outcomes instead of quoting docs or large code blocks.
- Run targeted tests while iterating (`flutter test <file>` / `cargo test -p <crate>`); run the full verification checklist once before handoff.
- Avoid spawning subagents for single-file lookups or small tasks.
