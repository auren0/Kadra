import 'package:flutter/foundation.dart';

import 'texture_bridge_io.dart'
    if (dart.library.js_interop) 'texture_bridge_web.dart';

/// Multiplatform abstraction for Flutter external texture management.
abstract interface class TextureBridge {
  static TextureBridge? _overrideInstance;
  static TextureBridge? _defaultInstance;

  /// Retrieves the active texture bridge instance for this platform.
  static TextureBridge get instance {
    if (_overrideInstance != null) return _overrideInstance!;
    _defaultInstance ??= createPlatformTextureBridge();
    return _defaultInstance!;
  }

  /// Injects a mock or fake texture bridge for unit and widget tests.
  @visibleForTesting
  static void setMockInstance(TextureBridge? mock) {
    _overrideInstance = mock;
  }

  /// Returns true if external textures are natively supported on this platform/runner.
  bool get isAvailable;

  /// Registers and returns a new texture ID (> 0) or -1 if unsupported.
  int createTexture();

  /// Updates pixel data of the registered texture.
  bool updatePixels(int textureId, Uint8List pixels, int width, int height);

  /// Unregisters and destroys the specified texture.
  bool destroyTexture(int textureId);
}
