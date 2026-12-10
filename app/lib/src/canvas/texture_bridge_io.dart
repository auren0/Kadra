import 'dart:ffi' as ffi;
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'texture_bridge.dart';

TextureBridge createPlatformTextureBridge() => LinuxTextureBridge.instance;

/// Linux implementation of [TextureBridge] connecting to `kadra_texture_bridge`
/// exported symbols in the application executable.
final class LinuxTextureBridge implements TextureBridge {
  LinuxTextureBridge._() {
    _init();
  }

  static final LinuxTextureBridge instance = LinuxTextureBridge._();

  bool _initialized = false;
  bool _available = false;

  late final int Function() _createTexture;
  late final bool Function(int, ffi.Pointer<ffi.Uint8>, int, int) _updatePixels;
  late final bool Function(int) _destroyTexture;

  void _init() {
    if (_initialized) return;
    _initialized = true;

    if (!Platform.isLinux) {
      _available = false;
      return;
    }

    try {
      final ffi.DynamicLibrary process = ffi.DynamicLibrary.process();
      final bool Function() isAvailableNative = process
          .lookupFunction<ffi.Bool Function(), bool Function()>(
            'kadra_texture_bridge_is_available',
          );

      if (!isAvailableNative()) {
        _available = false;
        return;
      }

      _createTexture = process
          .lookupFunction<ffi.Int64 Function(), int Function()>(
            'kadra_texture_bridge_create_texture',
          );
      _updatePixels = process
          .lookupFunction<
            ffi.Bool Function(
              ffi.Int64,
              ffi.Pointer<ffi.Uint8>,
              ffi.Uint32,
              ffi.Uint32,
            ),
            bool Function(int, ffi.Pointer<ffi.Uint8>, int, int)
          >('kadra_texture_bridge_update_pixels');
      _destroyTexture = process
          .lookupFunction<ffi.Bool Function(ffi.Int64), bool Function(int)>(
            'kadra_texture_bridge_destroy_texture',
          );

      _available = true;
    } catch (_) {
      _available = false;
    }
  }

  @override
  bool get isAvailable => _available;

  @override
  int createTexture() {
    if (!_available) return -1;
    try {
      return _createTexture();
    } catch (_) {
      return -1;
    }
  }

  @override
  bool updatePixels(int textureId, Uint8List pixels, int width, int height) {
    if (!_available || textureId < 0) return false;
    final int byteCount = pixels.length;
    if (byteCount != width * height * 4) return false;

    try {
      final ffi.Pointer<ffi.Uint8> ptr = malloc<ffi.Uint8>(byteCount);
      try {
        final Uint8List nativeList = ptr.asTypedList(byteCount);
        nativeList.setAll(0, pixels);
        return _updatePixels(textureId, ptr, width, height);
      } finally {
        malloc.free(ptr);
      }
    } catch (_) {
      return false;
    }
  }

  @override
  bool destroyTexture(int textureId) {
    if (!_available || textureId < 0) return false;
    try {
      return _destroyTexture(textureId);
    } catch (_) {
      return false;
    }
  }
}
