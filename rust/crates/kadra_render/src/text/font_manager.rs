//! Central font manager for loading, caching, deduplicating, and synchronizing typography assets.

use crate::text::error::TextError;
use cosmic_text::FontSystem;
use kadra_doc::asset::AssetKind;
use kadra_doc::id::AssetId;
use kadra_doc::project::Project;
use kadra_storage::AssetStore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::HashMap;
use std::path::Path;

/// Embedded default OFL-1.1 / Apache-2.0 font files guaranteeing deterministic out-of-the-box rendering.
static NOTO_SANS_BYTES: &[u8] = include_bytes!("../../assets/fonts/NotoSans.ttf");
static NOTO_SANS_ARABIC_BYTES: &[u8] = include_bytes!("../../assets/fonts/NotoSansArabic.ttf");

/// Metadata record describing a font face currently loaded in memory.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LoadedFontInfo {
    /// Unique identifier (asset ID, SHA-256 hash, or builtin name).
    pub id: String,
    /// Primary font family name (e.g. "Noto Sans", "Roboto", "Inter").
    pub family: String,
    /// Numeric font weight (400 = regular, 700 = bold).
    pub weight: u16,
    /// Style description ("normal", "italic", "oblique").
    pub style: String,
    /// Cryptographic SHA-256 hash of the raw font file.
    pub sha256_hash: String,
    /// Size of raw font file in bytes.
    pub byte_size: usize,
    /// Whether this font was loaded as a default built-in fallback.
    pub is_fallback: bool,
}

/// Manages font databases, typeface caches, deduplication, and AssetStore synchronization.
pub struct FontManager {
    font_system: FontSystem,
    loaded_fonts: HashMap<String, LoadedFontInfo>,
    family_to_ids: HashMap<String, Vec<String>>,
    default_family: String,
}

impl Default for FontManager {
    fn default() -> Self {
        Self::new()
    }
}

impl FontManager {
    /// Creates a new font manager initialized with embedded fallback fonts.
    ///
    /// Does not poll host system fontconfig directories to guarantee 100% deterministic
    /// glyph positioning and layout across all target platforms and build environments.
    pub fn new() -> Self {
        let font_system = FontSystem::new();

        let mut manager = Self {
            font_system,
            loaded_fonts: HashMap::new(),
            family_to_ids: HashMap::new(),
            default_family: "Noto Sans".to_string(),
        };

        // Initialize embedded deterministic fallbacks
        let _ = manager.load_embedded("builtin-noto-sans", NOTO_SANS_BYTES, "Noto Sans", true);
        let _ = manager.load_embedded(
            "builtin-noto-sans-arabic",
            NOTO_SANS_ARABIC_BYTES,
            "Noto Sans Arabic",
            true,
        );

        manager
    }

    fn load_embedded(
        &mut self,
        id: &str,
        bytes: &[u8],
        fallback_family: &str,
        is_fallback: bool,
    ) -> Result<Vec<LoadedFontInfo>, TextError> {
        let hash = hex::encode(Sha256::digest(bytes));
        let source = cosmic_text::fontdb::Source::Binary(std::sync::Arc::new(bytes.to_vec()));
        let face_ids = self.font_system.db_mut().load_font_source(source);

        if face_ids.is_empty() {
            return Err(TextError::CorruptFont(format!(
                "Failed to parse embedded font '{id}'"
            )));
        }

        let mut infos = Vec::new();

        for face_id in face_ids {
            let (family, weight, style) = if let Some(face) = self.font_system.db().face(face_id) {
                let fam = face
                    .families
                    .first()
                    .map(|(f, _)| f.clone())
                    .unwrap_or_else(|| fallback_family.to_string());
                let wt = face.weight.0;
                let st = format!("{:?}", face.style).to_lowercase();
                (fam, wt, st)
            } else {
                (fallback_family.to_string(), 400, "normal".to_string())
            };

            let info = LoadedFontInfo {
                id: id.to_string(),
                family: family.clone(),
                weight,
                style,
                sha256_hash: hash.clone(),
                byte_size: bytes.len(),
                is_fallback,
            };

            self.loaded_fonts.insert(id.to_string(), info.clone());
            self.loaded_fonts.insert(hash.clone(), info.clone());
            self.family_to_ids
                .entry(family.to_lowercase())
                .or_default()
                .push(id.to_string());

            infos.push(info);
        }

        Ok(infos)
    }

    /// Returns a shared reference to the inner `cosmic_text::FontSystem`.
    pub fn font_system(&self) -> &FontSystem {
        &self.font_system
    }

    /// Returns an exclusive mutable reference to the inner `cosmic_text::FontSystem`.
    pub fn font_system_mut(&mut self) -> &mut FontSystem {
        &mut self.font_system
    }

    /// Returns the default font family name used when no specific family is requested.
    pub fn default_family(&self) -> &str {
        &self.default_family
    }

    /// Configures the default font family name.
    pub fn set_default_family(&mut self, family: impl Into<String>) {
        self.default_family = family.into();
    }

    /// Returns `true` if a font matching the provided ID, SHA-256 hash, or family name is loaded.
    pub fn has_font(&self, id_or_hash_or_family: &str) -> bool {
        if self.loaded_fonts.contains_key(id_or_hash_or_family) {
            return true;
        }
        self.family_to_ids
            .contains_key(&id_or_hash_or_family.to_lowercase())
    }

    /// Returns all registered fonts currently loaded in memory.
    pub fn list_loaded_fonts(&self) -> Vec<LoadedFontInfo> {
        let mut seen = std::collections::HashSet::new();
        let mut list = Vec::new();

        for info in self.loaded_fonts.values() {
            if seen.insert(&info.sha256_hash) {
                list.push(info.clone());
            }
        }

        list.sort_by(|a, b| a.family.cmp(&b.family));
        list
    }

    /// Loads font data from memory bytes, validating magic bytes, computing SHA-256,
    /// and deduplicating identical files.
    pub fn load_font_data(
        &mut self,
        preferred_id: Option<&str>,
        data: Vec<u8>,
    ) -> Result<Vec<LoadedFontInfo>, TextError> {
        // 1. Magic bytes validation
        if data.len() < 12 {
            return Err(TextError::CorruptFont(
                "Font data is too short (< 12 bytes)".to_string(),
            ));
        }

        let is_valid_signature = data.starts_with(&[0x00, 0x01, 0x00, 0x00]) // TrueType
            || data.starts_with(b"OTTO") // OpenType PostScript
            || data.starts_with(b"ttcf") // TrueType Collection
            || data.starts_with(b"true") // TrueType Mac
            || data.starts_with(b"typ1") // Type 1 PostScript
            || data.starts_with(b"wOFF") // WOFF 1.0
            || data.starts_with(b"wOF2"); // WOFF 2.0

        if !is_valid_signature {
            return Err(TextError::CorruptFont(
                "Unrecognized font file header signature".to_string(),
            ));
        }

        // 2. Compute SHA-256 for content addressing and deduplication
        let hash = hex::encode(Sha256::digest(&data));
        let font_id = preferred_id.unwrap_or(&hash).to_string();

        // 3. Deduplication check: if hash is already loaded, reuse existing entry
        if let Some(existing) = self.loaded_fonts.get(&hash) {
            let mut info = existing.clone();
            info.id = font_id.clone();
            self.loaded_fonts.insert(font_id, info.clone());
            return Ok(vec![info]);
        }

        let byte_len = data.len();

        // 4. Feed into cosmic-text / fontdb
        let source = cosmic_text::fontdb::Source::Binary(std::sync::Arc::new(data));
        let face_ids = self.font_system.db_mut().load_font_source(source);
        if face_ids.is_empty() {
            return Err(TextError::CorruptFont(
                "Unable to parse font faces from data".to_string(),
            ));
        }

        let mut infos = Vec::new();

        for face_id in face_ids {
            let (family, weight, style) = if let Some(face) = self.font_system.db().face(face_id) {
                let fam = face
                    .families
                    .first()
                    .map(|(f, _)| f.clone())
                    .unwrap_or_else(|| "Unknown Font".to_string());
                let wt = face.weight.0;
                let st = format!("{:?}", face.style).to_lowercase();
                (fam, wt, st)
            } else {
                ("Unknown Font".to_string(), 400, "normal".to_string())
            };

            let info = LoadedFontInfo {
                id: font_id.clone(),
                family: family.clone(),
                weight,
                style,
                sha256_hash: hash.clone(),
                byte_size: byte_len,
                is_fallback: false,
            };

            self.loaded_fonts.insert(font_id.clone(), info.clone());
            self.loaded_fonts.insert(hash.clone(), info.clone());
            self.family_to_ids
                .entry(family.to_lowercase())
                .or_default()
                .push(font_id.clone());

            infos.push(info);
        }

        Ok(infos)
    }

    /// Loads a font file from the local file system.
    pub fn load_from_path(
        &mut self,
        path: impl AsRef<Path>,
    ) -> Result<Vec<LoadedFontInfo>, TextError> {
        let path = path.as_ref();
        if !path.exists() {
            return Err(TextError::Io(std::io::Error::new(
                std::io::ErrorKind::NotFound,
                format!("Font file not found: {}", path.display()),
            )));
        }

        let bytes = std::fs::read(path)?;
        let name = path.file_stem().map(|s| s.to_string_lossy().to_string());

        self.load_font_data(name.as_deref(), bytes)
    }

    /// Loads a font from an `AssetStore` given its unique `AssetId`.
    pub fn load_from_asset_store(
        &mut self,
        store: &AssetStore,
        asset_id: &AssetId,
        hash: &str,
        ext: &str,
    ) -> Result<Vec<LoadedFontInfo>, TextError> {
        let clean_ext = ext.trim_start_matches('.').to_lowercase();
        let sub_dir = if hash.len() >= 2 { &hash[0..2] } else { "00" };
        let rel_path = format!("{sub_dir}/{hash}.{clean_ext}");

        let file_path = store.resolve_asset_path(&rel_path)?;
        if !file_path.exists() {
            return Err(TextError::AssetMissing(asset_id.to_string()));
        }

        let bytes = std::fs::read(&file_path)?;
        self.load_font_data(Some(asset_id.as_str()), bytes)
    }

    /// Synchronizes all registered font assets in a `Project` with this font manager.
    ///
    /// Restores custom typography upon opening existing projects without re-downloading
    /// or duplicate loading. Missing files are reported gracefully without crashing.
    pub fn sync_project_fonts(
        &mut self,
        store: &AssetStore,
        project: &Project,
    ) -> Result<usize, TextError> {
        let mut synced_count = 0;

        for asset in &project.assets {
            if asset.kind == AssetKind::Font {
                if self.has_font(asset.id.as_str()) {
                    continue;
                }
                if let Some(existing) = self.loaded_fonts.get(&asset.hash).cloned() {
                    let mut info = existing;
                    info.id = asset.id.as_str().to_string();
                    self.loaded_fonts
                        .insert(asset.id.as_str().to_string(), info);
                    synced_count += 1;
                    continue;
                }

                match self.load_from_asset_store(
                    store,
                    &asset.id,
                    &asset.hash,
                    &asset.file_extension,
                ) {
                    Ok(_) => synced_count += 1,
                    Err(TextError::AssetMissing(id)) => {
                        // Log warning or record missing asset; do not abort other assets
                        eprintln!("Warning: Font asset {id} missing from asset store on reload");
                    }
                    Err(e) => return Err(e),
                }
            }
        }

        Ok(synced_count)
    }
}
