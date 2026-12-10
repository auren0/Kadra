import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Roles a font can play in the UI chrome (not in user documents).
enum FontRole {
  /// Default UI text.
  ui,

  /// Timecodes, numeric fields, code. Should have tabular figures.
  mono,

  /// Large headings / marketing surfaces.
  display,
}

/// Where a font comes from.
enum FontSource {
  /// Declared in `packages/kadra_design/pubspec.yaml` and shipped in
  /// `packages/kadra_design/assets/fonts/`.
  bundled,

  /// Provided by the OS (no family name → platform default).
  system,

  /// Imported by the user at runtime for use inside documents.
  userImported,
}

/// One weight/style file of a bundled font family.
@immutable
final class FontAssetFile {
  const FontAssetFile(this.assetPath, {this.weight = 400, this.italic = false});

  final String assetPath;
  final int weight;
  final bool italic;
}

/// Description of a font family and its licence.
@immutable
final class FontFamilyDescriptor {
  const FontFamilyDescriptor({
    required this.family,
    required this.source,
    required this.license,
    this.files = const <FontAssetFile>[],
    this.fallback = const <String>[],
  });

  /// System default font: no explicit family, the platform chooses.
  static const FontFamilyDescriptor systemDefault = FontFamilyDescriptor(
    family: '',
    source: FontSource.system,
    license: 'platform',
  );

  /// Family name as used in `TextStyle.fontFamily`. Empty for system default.
  final String family;
  final FontSource source;

  /// SPDX identifier (e.g. `OFL-1.1`, `Apache-2.0`). Only OFL-1.1, Apache-2.0,
  /// MIT, or similarly permissive licences are allowed (see DECISIONS.md).
  final String license;
  final List<FontAssetFile> files;
  final List<String> fallback;

  bool get isSystemDefault => source == FontSource.system && family.isEmpty;
}

/// Central registry of fonts used by the app chrome and of runtime-loaded
/// document fonts.
///
/// How to add a bundled UI font (see `assets/fonts/README.md`):
/// 1. Put the files into `packages/kadra_design/assets/fonts/<Family>/`.
/// 2. Declare them under `flutter: fonts:` in `packages/kadra_design/pubspec.yaml`.
/// 3. Register a [FontFamilyDescriptor] with [FontSource.bundled] for a role
///    in [FontRegistry.defaults].
/// 4. Add the licence to `docs/THIRD_PARTY_LICENSES.md`.
class FontRegistry {
  FontRegistry({Map<FontRole, FontFamilyDescriptor>? roles})
    : _roles = <FontRole, FontFamilyDescriptor>{
        for (final FontRole r in FontRole.values)
          r: roles?[r] ?? FontFamilyDescriptor.systemDefault,
      };

  /// Current defaults. No fonts are bundled yet, so everything falls back to
  /// the platform font. Replace entries here once fonts are added.
  factory FontRegistry.defaults() => FontRegistry();

  /// Package that owns bundled font assets.
  static const String assetPackage = 'kadra_design';

  final Map<FontRole, FontFamilyDescriptor> _roles;
  final Map<String, FontFamilyDescriptor> _runtimeFonts =
      <String, FontFamilyDescriptor>{};

  FontFamilyDescriptor descriptorFor(FontRole role) => _roles[role]!;

  /// Family for `TextStyle.fontFamily`, or `null` to use the platform default.
  String? familyFor(FontRole role) {
    final FontFamilyDescriptor d = descriptorFor(role);
    return d.isSystemDefault ? null : d.family;
  }

  /// Package for `TextStyle.package` (only for bundled fonts).
  String? packageFor(FontRole role) =>
      descriptorFor(role).source == FontSource.bundled ? assetPackage : null;

  List<String>? fallbackFor(FontRole role) {
    final List<String> f = descriptorFor(role).fallback;
    return f.isEmpty ? null : f;
  }

  /// Fonts registered at runtime (user-imported document fonts).
  Iterable<FontFamilyDescriptor> get runtimeFonts => _runtimeFonts.values;

  /// Registers font bytes with the engine under [family] using [FontLoader].
  ///
  /// The Rust exporter will need the same font files: callers must also keep
  /// the original bytes in the project's asset store (see ARCHITECTURE.md §9).
  Future<void> loadRuntimeFont({
    required String family,
    required List<Uint8List> files,
    String license = 'unknown',
  }) async {
    final FontLoader loader = FontLoader(family);
    for (final Uint8List bytes in files) {
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
    _runtimeFonts[family] = FontFamilyDescriptor(
      family: family,
      source: FontSource.userImported,
      license: license,
    );
  }
}
