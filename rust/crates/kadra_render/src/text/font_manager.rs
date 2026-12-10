//! Central font manager for loading, caching, deduplicating, and synchronizing typography assets.

use crate::text::error::TextError;
use cosmic_text::FontSystem;
use kadra_doc::asset::AssetKind;
use kadra_doc::id::AssetId;
use kadra_doc::project::Project;
use kadra_storage::AssetStore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::{HashMap, HashSet};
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

/// Resolved concrete font identity selected by [`FontManager::resolve_font`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ResolvedFont {
    /// Concrete family name to pass into `cosmic-text`.
    pub family: String,
    /// Concrete available weight selected for shaping.
    pub weight: u16,
    /// Stable font identifier (`id`) of the resolved face, if registered.
    pub font_id: Option<String>,
    /// True if the resolved font is an embedded fallback.
    pub is_fallback: bool,
    /// True if a `font_asset_id` was requested on the node but was not loaded/available.
    pub asset_missing: bool,
}

/// Manages font databases, typeface caches, deduplication, and AssetStore synchronization.
pub struct FontManager {
    font_system: FontSystem,
    /// Maps stable font ID (e.g. `builtin-noto-sans` or project `AssetId`) -> loaded face records.
    fonts_by_id: HashMap<String, Vec<LoadedFontInfo>>,
    /// Maps content SHA-256 hash -> canonical parsed face metadata for deduplication without re-parsing.
    faces_by_hash: HashMap<String, Vec<LoadedFontInfo>>,
    /// Maps lowercased family name -> registered font IDs (deduplicated).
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
            fonts_by_id: HashMap::new(),
            faces_by_hash: HashMap::new(),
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

    fn register_family_alias(&mut self, family: &str, font_id: &str) {
        let entry = self.family_to_ids.entry(family.to_lowercase()).or_default();
        if !entry.iter().any(|existing| existing == font_id) {
            entry.push(font_id.to_string());
        }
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

            self.register_family_alias(&family, id);
            infos.push(info);
        }

        self.fonts_by_id.insert(id.to_string(), infos.clone());
        self.faces_by_hash.insert(hash, infos.clone());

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
        if self.fonts_by_id.contains_key(id_or_hash_or_family) {
            return true;
        }
        if self.faces_by_hash.contains_key(id_or_hash_or_family) {
            return true;
        }
        self.family_to_ids
            .contains_key(&id_or_hash_or_family.to_lowercase())
    }

    /// Returns loaded face records registered under an exact font ID (asset ID or builtin ID).
    pub fn get_fonts_by_id(&self, id: &str) -> Option<&[LoadedFontInfo]> {
        self.fonts_by_id.get(id).map(Vec::as_slice)
    }

    /// Resolves the concrete font family and weight for a `TextNode`, prioritizing
    /// explicit `font_asset_id` identity over raw family name, and falling back
    /// gracefully when a referenced font asset is missing.
    pub fn resolve_font(
        &self,
        font_asset_id: Option<&AssetId>,
        requested_family: &str,
        requested_weight: u16,
    ) -> ResolvedFont {
        // 1. Explicit project font asset identity takes precedence
        if let Some(asset_id) = font_asset_id {
            if let Some(faces) = self.fonts_by_id.get(asset_id.as_str()) {
                if let Some(best) = pick_closest_weight(faces, requested_weight) {
                    return ResolvedFont {
                        family: best.family.clone(),
                        weight: best.weight,
                        font_id: Some(best.id.clone()),
                        is_fallback: best.is_fallback,
                        asset_missing: false,
                    };
                }
            }

            // Referenced font asset is missing: fall back safely without failing
            let fallback = self.resolve_by_family_or_default(requested_family, requested_weight);
            return ResolvedFont {
                family: fallback.family,
                weight: fallback.weight,
                font_id: fallback.font_id,
                is_fallback: true,
                asset_missing: true,
            };
        }

        // 2. Builtin / family-based resolution (font_asset_id is None)
        self.resolve_by_family_or_default(requested_family, requested_weight)
    }

    fn resolve_by_family_or_default(
        &self,
        requested_family: &str,
        requested_weight: u16,
    ) -> ResolvedFont {
        if let Some(ids) = self.family_to_ids.get(&requested_family.to_lowercase()) {
            // Collect faces for this family, preferring builtin fallbacks when font_asset_id is None
            let mut builtin_faces = Vec::new();
            let mut all_faces = Vec::new();
            for id in ids {
                if let Some(faces) = self.fonts_by_id.get(id) {
                    for f in faces {
                        if f.is_fallback {
                            builtin_faces.push(f.clone());
                        }
                        all_faces.push(f.clone());
                    }
                }
            }
            let pool = if !builtin_faces.is_empty() {
                &builtin_faces
            } else {
                &all_faces
            };
            if let Some(best) = pick_closest_weight(pool, requested_weight) {
                return ResolvedFont {
                    family: best.family.clone(),
                    weight: best.weight,
                    font_id: Some(best.id.clone()),
                    is_fallback: best.is_fallback,
                    asset_missing: false,
                };
            }
        }

        // Default fallback family
        if let Some(ids) = self.family_to_ids.get(&self.default_family.to_lowercase()) {
            let mut faces = Vec::new();
            for id in ids {
                if let Some(list) = self.fonts_by_id.get(id) {
                    faces.extend(list.iter().cloned());
                }
            }
            if let Some(best) = pick_closest_weight(&faces, requested_weight) {
                return ResolvedFont {
                    family: best.family.clone(),
                    weight: best.weight,
                    font_id: Some(best.id.clone()),
                    is_fallback: true,
                    asset_missing: false,
                };
            }
        }

        ResolvedFont {
            family: self.default_family.clone(),
            weight: requested_weight,
            font_id: None,
            is_fallback: true,
            asset_missing: false,
        }
    }

    /// Returns all registered font faces currently loaded in memory in deterministic order,
    /// deduplicated by `(sha256_hash, weight, style)` (preferring explicit project asset entries
    /// over builtin fallbacks when hashes collide).
    pub fn list_loaded_fonts(&self) -> Vec<LoadedFontInfo> {
        let mut all: Vec<LoadedFontInfo> = self
            .fonts_by_id
            .values()
            .flat_map(|faces| faces.iter().cloned())
            .collect();

        // Sort deterministically first so deduplication always selects the same canonical entry
        all.sort_by(|a, b| {
            a.family
                .cmp(&b.family)
                .then_with(|| a.weight.cmp(&b.weight))
                .then_with(|| a.is_fallback.cmp(&b.is_fallback))
                .then_with(|| a.id.cmp(&b.id))
        });

        let mut seen: HashSet<(String, u16, String)> = HashSet::new();
        let mut list = Vec::new();
        for info in all {
            let key = (info.sha256_hash.clone(), info.weight, info.style.clone());
            if seen.insert(key) {
                list.push(info);
            }
        }

        list
    }

    /// Loads font data from memory bytes, validating magic bytes, computing SHA-256,
    /// and deduplicating fontdb parsing for identical files while preserving distinct `preferred_id`s.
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

        // 3. Deduplication check: if hash is already parsed in fontdb, reuse metadata under new ID
        if let Some(existing_faces) = self.faces_by_hash.get(&hash).cloned() {
            let mut aliased = Vec::with_capacity(existing_faces.len());
            for existing in existing_faces {
                let mut info = existing;
                info.id = font_id.clone();
                info.is_fallback = false;
                self.register_family_alias(&info.family, &font_id);
                aliased.push(info);
            }
            self.fonts_by_id.insert(font_id, aliased.clone());
            return Ok(aliased);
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

            self.register_family_alias(&family, &font_id);
            infos.push(info);
        }

        self.fonts_by_id.insert(font_id, infos.clone());
        self.faces_by_hash.insert(hash, infos.clone());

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
                if self.fonts_by_id.contains_key(asset.id.as_str()) {
                    continue;
                }
                if let Some(existing_faces) = self.faces_by_hash.get(&asset.hash).cloned() {
                    let mut aliased = Vec::with_capacity(existing_faces.len());
                    for existing in existing_faces {
                        let mut info = existing;
                        info.id = asset.id.as_str().to_string();
                        info.is_fallback = false;
                        self.register_family_alias(&info.family, asset.id.as_str());
                        aliased.push(info);
                    }
                    self.fonts_by_id
                        .insert(asset.id.as_str().to_string(), aliased);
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
                        // Missing font asset is non-fatal; renderer falls back cleanly
                        eprintln!("Warning: Font asset {id} missing from asset store on reload");
                    }
                    Err(e) => {
                        // Corrupt or unreadable font asset must not crash project loading
                        eprintln!(
                            "Warning: Font asset {} failed to load on reload ({e}); using fallback",
                            asset.id
                        );
                    }
                }
            }
        }

        Ok(synced_count)
    }
}

fn pick_closest_weight(faces: &[LoadedFontInfo], requested_weight: u16) -> Option<&LoadedFontInfo> {
    faces
        .iter()
        .min_by_key(|f| (f.weight.abs_diff(requested_weight), f.weight))
}
