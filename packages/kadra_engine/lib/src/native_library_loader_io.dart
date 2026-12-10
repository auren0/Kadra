import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

/// Attempts to locate the compiled `kadra_core` dynamic library.
///
/// Checks:
/// 1. Relocatable production bundle layout relative to the active executable:
///    `<bundle_dir>/lib/libkadra_core.so` and `<bundle_dir>/libkadra_core.so`.
/// 2. Known local repository development/test build targets relative to `Directory.current`.
/// 3. Dynamic linker default search paths (using RPATH `$ORIGIN/lib` or system linker).
ExternalLibrary? findDefaultKadraCoreLibrary() {
  // 1. Production bundle layout relative to Platform.resolvedExecutable
  try {
    final String exeDir = File(Platform.resolvedExecutable).parent.path;
    final List<String> bundleCandidates = <String>[
      '$exeDir/lib/libkadra_core.so',
      '$exeDir/libkadra_core.so',
    ];
    for (final String path in bundleCandidates) {
      final File file = File(path);
      if (file.existsSync()) {
        return ExternalLibrary.open(file.path);
      }
    }
  } catch (_) {
    // Platform.resolvedExecutable may be unavailable or restricted in custom harnesses
  }

  // 2. Development & test runner paths relative to Directory.current
  final List<String> devCandidates = <String>[
    '../rust/target/release/libkadra_core.so',
    '../rust/target/debug/libkadra_core.so',
    '../../rust/target/release/libkadra_core.so',
    '../../rust/target/debug/libkadra_core.so',
    'rust/target/release/libkadra_core.so',
    'rust/target/debug/libkadra_core.so',
    'target/release/libkadra_core.so',
    'target/debug/libkadra_core.so',
  ];
  for (final String path in devCandidates) {
    try {
      final File file = File(path);
      if (file.existsSync()) {
        return ExternalLibrary.open(file.absolute.path);
      }
    } catch (_) {}
  }

  // 3. Dynamic linker standard resolution (RPATH $ORIGIN/lib or LD_LIBRARY_PATH)
  try {
    return ExternalLibrary.open('libkadra_core.so');
  } catch (_) {
    return null;
  }
}
