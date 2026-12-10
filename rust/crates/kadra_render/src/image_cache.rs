//! Decoded bitmap image cache for deterministic CPU/GPU rendering.
//!
//! Decodes PNG and JPEG image assets once into premultiplied RGBA8 `tiny_skia::Pixmap`
//! buffers with strict dimension and byte limits, caching both loaded images and
//! non-fatal missing/corrupt error states so rendering never re-decodes per frame
//! and never crashes on missing or corrupted files.

use image::ImageFormat;
use kadra_doc::{AssetId, AssetKind, Project};
use kadra_storage::AssetStore;
use std::collections::HashMap;
use std::io::Cursor;
use std::sync::Arc;

/// Maximum allowed width or height of a decoded image in pixels (8K).
pub const MAX_IMAGE_DIMENSION: u32 = 8192;

/// Maximum allowed total pixels per decoded image (32 MP, ~128 MB RGBA).
pub const MAX_IMAGE_PIXELS: u64 = 33_554_432;

/// Maximum allowed encoded file size in bytes (64 MB).
pub const MAX_IMAGE_FILE_BYTES: u64 = 64 * 1024 * 1024;

/// A decoded, premultiplied RGBA8 bitmap ready for fast compositing.
#[derive(Clone)]
pub struct DecodedImage {
    pub width: u32,
    pub height: u32,
    pub pixmap: Arc<tiny_skia::Pixmap>,
}

impl std::fmt::Debug for DecodedImage {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("DecodedImage")
            .field("width", &self.width)
            .field("height", &self.height)
            .finish()
    }
}

/// Cache entry for an image asset ID.
#[derive(Debug, Clone)]
pub enum CachedImageState {
    /// Successfully decoded and cached image.
    Loaded(DecodedImage),
    /// Missing, unsupported, oversized, or corrupted image (renders placeholder).
    Error(String),
}

/// Summary returned by `ImageCache::sync_project_images`.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct SyncImagesReport {
    pub loaded: usize,
    pub failed: usize,
}

/// Thread-safe (under `Mutex`) decoded image cache keyed by `AssetId` and content hash.
#[derive(Debug, Default)]
pub struct ImageCache {
    by_id: HashMap<String, CachedImageState>,
    by_hash: HashMap<String, DecodedImage>,
}

impl ImageCache {
    /// Creates an empty image cache.
    pub fn new() -> Self {
        Self::default()
    }

    /// Returns cached state for `asset_id`, if any.
    pub fn get(&self, asset_id: &str) -> Option<&CachedImageState> {
        self.by_id.get(asset_id)
    }

    /// Returns pixel dimensions of a loaded image, if cached.
    pub fn dimensions(&self, asset_id: &str) -> Option<(u32, u32)> {
        match self.by_id.get(asset_id) {
            Some(CachedImageState::Loaded(img)) => Some((img.width, img.height)),
            _ => None,
        }
    }

    /// Returns total number of cached entries (loaded + error).
    pub fn len(&self) -> usize {
        self.by_id.len()
    }

    /// Returns true if the cache has no entries.
    pub fn is_empty(&self) -> bool {
        self.by_id.is_empty()
    }

    /// Decodes PNG or JPEG bytes with strict size limits and stores them under `asset_id`.
    pub fn load_from_bytes(
        &mut self,
        asset_id: &str,
        bytes: &[u8],
        content_hash: Option<&str>,
    ) -> Result<(u32, u32), String> {
        if let Some(hash) = content_hash {
            if let Some(existing) = self.by_hash.get(hash).cloned() {
                let dims = (existing.width, existing.height);
                self.by_id
                    .insert(asset_id.to_string(), CachedImageState::Loaded(existing));
                return Ok(dims);
            }
        }

        match decode_png_or_jpeg(bytes) {
            Ok(decoded) => {
                let dims = (decoded.width, decoded.height);
                if let Some(hash) = content_hash {
                    self.by_hash.insert(hash.to_string(), decoded.clone());
                }
                self.by_id
                    .insert(asset_id.to_string(), CachedImageState::Loaded(decoded));
                Ok(dims)
            }
            Err(err) => {
                self.by_id
                    .insert(asset_id.to_string(), CachedImageState::Error(err.clone()));
                Err(err)
            }
        }
    }

    /// Loads and caches an image asset from `AssetStore` using its content hash and extension.
    pub fn load_from_asset_store(
        &mut self,
        store: &AssetStore,
        asset_id: &AssetId,
        hash: &str,
        ext: &str,
    ) -> Result<(u32, u32), String> {
        if let Some(CachedImageState::Loaded(existing)) = self.by_id.get(asset_id.as_str()) {
            return Ok((existing.width, existing.height));
        }
        if let Some(existing) = self.by_hash.get(hash).cloned() {
            let dims = (existing.width, existing.height);
            self.by_id.insert(
                asset_id.as_str().to_string(),
                CachedImageState::Loaded(existing),
            );
            return Ok(dims);
        }

        let clean_ext = ext.trim_start_matches('.').to_lowercase();
        let sub_dir = if hash.len() >= 2 { &hash[0..2] } else { "00" };
        let rel_path = format!("{sub_dir}/{hash}.{clean_ext}");

        let file_path = match store.resolve_asset_path(&rel_path) {
            Ok(p) => p,
            Err(e) => {
                let msg = format!("Invalid asset path for {}: {e}", asset_id);
                self.by_id.insert(
                    asset_id.as_str().to_string(),
                    CachedImageState::Error(msg.clone()),
                );
                return Err(msg);
            }
        };

        let meta = match std::fs::metadata(&file_path) {
            Ok(m) => m,
            Err(e) => {
                let msg = format!("Image asset {} missing at {:?}: {e}", asset_id, file_path);
                self.by_id.insert(
                    asset_id.as_str().to_string(),
                    CachedImageState::Error(msg.clone()),
                );
                return Err(msg);
            }
        };

        if meta.len() > MAX_IMAGE_FILE_BYTES {
            let msg = format!(
                "Image asset {} exceeds max file size ({} bytes > {} bytes)",
                asset_id,
                meta.len(),
                MAX_IMAGE_FILE_BYTES
            );
            self.by_id.insert(
                asset_id.as_str().to_string(),
                CachedImageState::Error(msg.clone()),
            );
            return Err(msg);
        }

        let bytes = match std::fs::read(&file_path) {
            Ok(b) => b,
            Err(e) => {
                let msg = format!("Failed to read image asset {}: {e}", asset_id);
                self.by_id.insert(
                    asset_id.as_str().to_string(),
                    CachedImageState::Error(msg.clone()),
                );
                return Err(msg);
            }
        };

        self.load_from_bytes(asset_id.as_str(), &bytes, Some(hash))
    }

    /// Synchronizes all `AssetKind::Image` entries registered in `project` from `store`.
    ///
    /// Missing or corrupt files are recorded as `CachedImageState::Error` and never
    /// abort synchronization of the remaining assets.
    pub fn sync_project_images(
        &mut self,
        store: &AssetStore,
        project: &Project,
    ) -> SyncImagesReport {
        let mut report = SyncImagesReport::default();

        for asset in &project.assets {
            if asset.kind != AssetKind::Image {
                continue;
            }
            if matches!(
                self.by_id.get(asset.id.as_str()),
                Some(CachedImageState::Loaded(_))
            ) {
                continue;
            }
            match self.load_from_asset_store(store, &asset.id, &asset.hash, &asset.file_extension) {
                Ok(_) => report.loaded += 1,
                Err(msg) => {
                    eprintln!("Warning: {msg}");
                    report.failed += 1;
                }
            }
        }

        report
    }
}

fn decode_png_or_jpeg(bytes: &[u8]) -> Result<DecodedImage, String> {
    if bytes.is_empty() {
        return Err("Image data is empty".to_string());
    }
    if (bytes.len() as u64) > MAX_IMAGE_FILE_BYTES {
        return Err(format!(
            "Image data exceeds max size ({} bytes > {} bytes)",
            bytes.len(),
            MAX_IMAGE_FILE_BYTES
        ));
    }

    let reader = image::ImageReader::new(Cursor::new(bytes))
        .with_guessed_format()
        .map_err(|e| format!("Failed to inspect image format: {e}"))?;

    let format = reader
        .format()
        .ok_or_else(|| "Unrecognized image format (expected PNG or JPEG)".to_string())?;
    if !matches!(format, ImageFormat::Png | ImageFormat::Jpeg) {
        return Err(format!(
            "Unsupported image format {:?} (only PNG and JPEG are supported)",
            format
        ));
    }

    let (width, height) = reader
        .into_dimensions()
        .map_err(|e| format!("Invalid image header: {e}"))?;
    if width == 0 || height == 0 {
        return Err("Image dimensions must be positive".to_string());
    }
    if width > MAX_IMAGE_DIMENSION || height > MAX_IMAGE_DIMENSION {
        return Err(format!(
            "Image dimensions {}x{} exceed maximum allowed {}x{}",
            width, height, MAX_IMAGE_DIMENSION, MAX_IMAGE_DIMENSION
        ));
    }
    let total_pixels = (width as u64) * (height as u64);
    if total_pixels > MAX_IMAGE_PIXELS {
        return Err(format!(
            "Image pixel count {} exceeds maximum allowed {}",
            total_pixels, MAX_IMAGE_PIXELS
        ));
    }

    let decoded = image::load_from_memory_with_format(bytes, format)
        .map_err(|e| format!("Failed to decode {:?} image: {e}", format))?;
    let rgba = decoded.to_rgba8();

    let mut pixmap = tiny_skia::Pixmap::new(width, height)
        .ok_or_else(|| format!("Failed to allocate pixmap {}x{}", width, height))?;

    // Convert straight RGBA8 -> premultiplied RGBA8 once at load time.
    let dst = pixmap.data_mut();
    for (src_px, dst_px) in rgba
        .as_raw()
        .as_chunks::<4>()
        .0
        .iter()
        .zip(dst.as_chunks_mut::<4>().0.iter_mut())
    {
        let a = src_px[3] as u16;
        if a == 255 {
            *dst_px = *src_px;
        } else if a == 0 {
            *dst_px = [0, 0, 0, 0];
        } else {
            dst_px[0] = ((src_px[0] as u16 * a + 127) / 255) as u8;
            dst_px[1] = ((src_px[1] as u16 * a + 127) / 255) as u8;
            dst_px[2] = ((src_px[2] as u16 * a + 127) / 255) as u8;
            dst_px[3] = a as u8;
        }
    }

    Ok(DecodedImage {
        width,
        height,
        pixmap: Arc::new(pixmap),
    })
}
