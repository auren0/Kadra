import 'dart:io';

/// Returns the default persistent directory for Kadra SQLite project storage
/// (`<dir>/kadra.db` and `<dir>/assets/`).
String defaultProjectStorageDir() {
  final Map<String, String> env = Platform.environment;
  if (Platform.isLinux) {
    final String? xdgData = env['XDG_DATA_HOME'];
    final String base = (xdgData != null && xdgData.trim().isNotEmpty)
        ? xdgData.trim()
        : (env['HOME'] != null ? '${env['HOME']}/.local/share' : '.');
    return '$base/kadra/storage';
  }
  if (Platform.isMacOS) {
    final String home = env['HOME'] ?? '.';
    return '$home/Library/Application Support/kadra/storage';
  }
  if (Platform.isWindows) {
    final String appData = env['APPDATA'] ?? env['LOCALAPPDATA'] ?? '.';
    return '$appData\\kadra\\storage';
  }
  return 'kadra_storage';
}
