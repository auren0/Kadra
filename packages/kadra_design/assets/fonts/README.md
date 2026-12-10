# UI fonts

This folder is intentionally empty for now. The app falls back to the platform
default font until fonts are added here (`FontRegistry.defaults()` returns
`FontSource.system` for every `FontRole`).

## Adding a UI font

1. Use only fonts under **OFL-1.1**, **Apache-2.0**, **MIT** or similarly
   permissive licences. Keep the licence file next to the fonts
   (e.g. `Inter/OFL.txt`).
2. Copy files to `assets/fonts/<Family>/` (prefer static `.ttf`/`.otf` per
   weight; variable fonts are OK but test `FontVariation` on all platforms,
   including Web).
3. Declare them in `packages/kadra_design/pubspec.yaml`:

   ```yaml
   flutter:
     fonts:
       - family: Inter
         fonts:
           - asset: assets/fonts/Inter/Inter-Regular.ttf
             weight: 400
           - asset: assets/fonts/Inter/Inter-SemiBold.ttf
             weight: 600
   ```

4. Register the family in `FontRegistry.defaults()`
   (`lib/src/typography/font_registry.dart`) with `FontSource.bundled`,
   the SPDX licence and the file list.
5. Add an entry to `docs/THIRD_PARTY_LICENSES.md`.
6. Run `flutter test` in `packages/kadra_design`.

Document (user content) fonts are NOT stored here: they live in the project's
asset store and are loaded at runtime via `FontRegistry.loadRuntimeFont`.
