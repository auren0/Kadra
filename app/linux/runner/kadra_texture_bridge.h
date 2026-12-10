#ifndef KADRA_TEXTURE_BRIDGE_H_
#define KADRA_TEXTURE_BRIDGE_H_

#include <flutter_linux/flutter_linux.h>
#include <stdbool.h>
#include <stdint.h>

G_BEGIN_DECLS

/**
 * Initializes the texture bridge with the application's Flutter texture registrar.
 */
G_MODULE_EXPORT void kadra_texture_bridge_init(FlTextureRegistrar* registrar);

/**
 * Returns true if the texture bridge is initialized and ready to register textures.
 */
G_MODULE_EXPORT bool kadra_texture_bridge_is_available(void);

/**
 * Creates and registers a new Flutter external pixel buffer texture.
 * Returns the texture ID (> 0) usable in Flutter's Texture widget, or -1 on error.
 */
G_MODULE_EXPORT int64_t kadra_texture_bridge_create_texture(void);

/**
 * Updates the pixel buffer of the specified texture with new tightly-packed RGBA data.
 * Safe to call from any thread.
 */
G_MODULE_EXPORT bool kadra_texture_bridge_update_pixels(
    int64_t texture_id,
    const uint8_t* pixels,
    uint32_t width,
    uint32_t height);

/**
 * Unregisters and destroys the specified texture.
 */
G_MODULE_EXPORT bool kadra_texture_bridge_destroy_texture(int64_t texture_id);

G_END_DECLS

#endif  // KADRA_TEXTURE_BRIDGE_H_
