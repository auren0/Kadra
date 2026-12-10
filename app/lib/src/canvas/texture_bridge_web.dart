import 'dart:typed_data';

import 'texture_bridge.dart';

TextureBridge createPlatformTextureBridge() => const WebTextureBridge();

/// Web implementation of [TextureBridge].
///
/// External textures via platform channels / C FFI are not applicable on Web.
final class WebTextureBridge implements TextureBridge {
  const WebTextureBridge();

  @override
  bool get isAvailable => false;

  @override
  int createTexture() => -1;

  @override
  bool updatePixels(int textureId, Uint8List pixels, int width, int height) =>
      false;

  @override
  bool destroyTexture(int textureId) => false;
}
