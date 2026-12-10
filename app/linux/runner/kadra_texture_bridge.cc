#include "kadra_texture_bridge.h"

#include <cstring>
#include <mutex>
#include <unordered_map>
#include <vector>

G_DECLARE_FINAL_TYPE(KadraPixelBufferTexture,
                     kadra_pixel_buffer_texture,
                     KADRA,
                     PIXEL_BUFFER_TEXTURE,
                     FlPixelBufferTexture)

struct _KadraPixelBufferTexture {
  FlPixelBufferTexture parent_instance;

  GMutex mutex;
  std::vector<uint8_t> buffer_front;
  std::vector<uint8_t> buffer_back;
  uint32_t width;
  uint32_t height;
  bool has_new_frame;
};

G_DEFINE_TYPE(KadraPixelBufferTexture,
              kadra_pixel_buffer_texture,
              fl_pixel_buffer_texture_get_type())

static gboolean kadra_pixel_buffer_texture_copy_pixels(
    FlPixelBufferTexture* texture,
    const uint8_t** out_buffer,
    uint32_t* width,
    uint32_t* height,
    GError** error) {
  KadraPixelBufferTexture* self = KADRA_PIXEL_BUFFER_TEXTURE(texture);

  g_mutex_lock(&self->mutex);
  if (self->has_new_frame) {
    self->buffer_front.swap(self->buffer_back);
    self->has_new_frame = false;
  }

  if (self->buffer_front.empty() || self->width == 0 || self->height == 0) {
    g_mutex_unlock(&self->mutex);
    return FALSE;
  }

  *out_buffer = self->buffer_front.data();
  *width = self->width;
  *height = self->height;
  g_mutex_unlock(&self->mutex);

  return TRUE;
}

static void kadra_pixel_buffer_texture_dispose(GObject* object) {
  KadraPixelBufferTexture* self = KADRA_PIXEL_BUFFER_TEXTURE(object);
  g_mutex_clear(&self->mutex);
  G_OBJECT_CLASS(kadra_pixel_buffer_texture_parent_class)->dispose(object);
}

static void kadra_pixel_buffer_texture_class_init(
    KadraPixelBufferTextureClass* klass) {
  FL_PIXEL_BUFFER_TEXTURE_CLASS(klass)->copy_pixels =
      kadra_pixel_buffer_texture_copy_pixels;
  G_OBJECT_CLASS(klass)->dispose = kadra_pixel_buffer_texture_dispose;
}

static void kadra_pixel_buffer_texture_init(KadraPixelBufferTexture* self) {
  g_mutex_init(&self->mutex);
  self->width = 0;
  self->height = 0;
  self->has_new_frame = false;
}

// Global registrar and textures registry
static FlTextureRegistrar* g_registrar = nullptr;
static std::mutex g_registry_mutex;
static std::unordered_map<int64_t, KadraPixelBufferTexture*> g_textures;

void kadra_texture_bridge_init(FlTextureRegistrar* registrar) {
  std::lock_guard<std::mutex> lock(g_registry_mutex);
  if (g_registrar != nullptr) {
    g_object_unref(g_registrar);
  }
  g_registrar = registrar;
  if (g_registrar != nullptr) {
    g_object_ref(g_registrar);
  }
}

bool kadra_texture_bridge_is_available(void) {
  std::lock_guard<std::mutex> lock(g_registry_mutex);
  return g_registrar != nullptr;
}

int64_t kadra_texture_bridge_create_texture(void) {
  std::lock_guard<std::mutex> lock(g_registry_mutex);
  if (g_registrar == nullptr) {
    return -1;
  }

  KadraPixelBufferTexture* texture = KADRA_PIXEL_BUFFER_TEXTURE(
      g_object_new(kadra_pixel_buffer_texture_get_type(), nullptr));
  if (!fl_texture_registrar_register_texture(g_registrar,
                                             FL_TEXTURE(texture))) {
    g_object_unref(texture);
    return -1;
  }

  int64_t texture_id = fl_texture_get_id(FL_TEXTURE(texture));
  g_textures[texture_id] = texture;
  return texture_id;
}

bool kadra_texture_bridge_update_pixels(int64_t texture_id,
                                        const uint8_t* pixels,
                                        uint32_t width,
                                        uint32_t height) {
  if (pixels == nullptr || width == 0 || height == 0) {
    return false;
  }

  KadraPixelBufferTexture* texture = nullptr;
  FlTextureRegistrar* registrar = nullptr;
  {
    std::lock_guard<std::mutex> lock(g_registry_mutex);
    if (g_registrar == nullptr) {
      return false;
    }
    auto it = g_textures.find(texture_id);
    if (it == g_textures.end()) {
      return false;
    }
    texture = it->second;
    registrar = g_registrar;
    g_object_ref(texture);
  }

  size_t bytes = static_cast<size_t>(width) * height * 4;
  {
    g_mutex_lock(&texture->mutex);
    texture->width = width;
    texture->height = height;
    texture->buffer_back.resize(bytes);
    std::memcpy(texture->buffer_back.data(), pixels, bytes);
    texture->has_new_frame = true;
    g_mutex_unlock(&texture->mutex);
  }

  fl_texture_registrar_mark_texture_frame_available(registrar,
                                                    FL_TEXTURE(texture));
  g_object_unref(texture);
  return true;
}

bool kadra_texture_bridge_destroy_texture(int64_t texture_id) {
  KadraPixelBufferTexture* texture = nullptr;
  FlTextureRegistrar* registrar = nullptr;
  {
    std::lock_guard<std::mutex> lock(g_registry_mutex);
    if (g_registrar == nullptr) {
      return false;
    }
    auto it = g_textures.find(texture_id);
    if (it == g_textures.end()) {
      return false;
    }
    texture = it->second;
    registrar = g_registrar;
    g_textures.erase(it);
  }

  fl_texture_registrar_unregister_texture(registrar, FL_TEXTURE(texture));
  g_object_unref(texture);
  return true;
}
