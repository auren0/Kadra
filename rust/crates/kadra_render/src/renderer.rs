//! High-level scene renderer orchestrating preparation, layer sorting, and backend rasterization.

use crate::backend::{CpuBackend, RenderBackend};
use crate::error::RenderError;
use crate::image_cache::{ImageCache, SyncImagesReport};
use crate::scene_graph::prepare_scene;
use crate::text::{FontManager, TextError};
use crate::types::{RenderContext, RenderOptions, RenderResult};
use kadra_doc::{CanvasSpec, Project, Scene, SceneId};
use kadra_storage::AssetStore;
use std::sync::{Arc, Mutex};

/// Main rendering orchestrator for Kadra documents and scenes.
///
/// Converts declarative scene nodes into deterministic drawing commands and
/// executes them against a pluggable `RenderBackend` (defaults to software `CpuBackend`).
pub struct SceneRenderer {
    backend: Box<dyn RenderBackend>,
    font_manager: Arc<Mutex<FontManager>>,
    image_cache: Arc<Mutex<ImageCache>>,
}

impl Default for SceneRenderer {
    fn default() -> Self {
        Self::new()
    }
}

impl SceneRenderer {
    /// Creates a new scene renderer backed by the deterministic software `CpuBackend`.
    pub fn new() -> Self {
        let cpu = CpuBackend::new();
        let font_manager = cpu.font_manager();
        let image_cache = cpu.image_cache();
        Self {
            backend: Box::new(cpu),
            font_manager,
            image_cache,
        }
    }

    /// Creates a scene renderer using a custom pluggable backend (e.g. `NullGpuBackend` or future `WgpuBackend`).
    pub fn with_backend(backend: Box<dyn RenderBackend>) -> Self {
        Self {
            backend,
            font_manager: Arc::new(Mutex::new(FontManager::new())),
            image_cache: Arc::new(Mutex::new(ImageCache::new())),
        }
    }

    /// Returns a shared reference to the font manager used by this renderer.
    pub fn font_manager(&self) -> Arc<Mutex<FontManager>> {
        Arc::clone(&self.font_manager)
    }

    /// Returns a shared reference to the decoded image cache used by this renderer.
    pub fn image_cache(&self) -> Arc<Mutex<ImageCache>> {
        Arc::clone(&self.image_cache)
    }

    /// Synchronizes project font assets stored in `store` into the renderer's font manager.
    pub fn sync_fonts(
        &mut self,
        store: &AssetStore,
        project: &Project,
    ) -> Result<usize, TextError> {
        let mut guard = self
            .font_manager
            .lock()
            .map_err(|e| TextError::Layout(format!("FontManager lock poisoned: {e}")))?;
        guard.sync_project_fonts(store, project)
    }

    /// Synchronizes project image assets stored in `store` into the renderer's image cache.
    pub fn sync_images(
        &mut self,
        store: &AssetStore,
        project: &Project,
    ) -> Result<SyncImagesReport, RenderError> {
        let mut guard = self
            .image_cache
            .lock()
            .map_err(|e| RenderError::BackendError {
                backend: self.backend.name(),
                message: format!("ImageCache lock poisoned: {e}"),
            })?;
        Ok(guard.sync_project_images(store, project))
    }

    /// Returns a reference to the active rasterization backend.
    pub fn backend(&self) -> &dyn RenderBackend {
        &*self.backend
    }

    /// Returns a mutable reference to the active rasterization backend.
    pub fn backend_mut(&mut self) -> &mut dyn RenderBackend {
        &mut *self.backend
    }

    /// Renders an individual `Scene` using the provided canvas specification and options.
    ///
    /// Guarantees:
    /// - Purely immutable read: does not mutate `Scene` or `CanvasSpec`.
    /// - Deterministic layer ordering and coordinate transformations.
    /// - Returns a validated `RenderResult` with RGBA pixel data.
    pub fn render_scene(
        &mut self,
        scene: &Scene,
        spec: &CanvasSpec,
        options: &RenderOptions,
    ) -> Result<RenderResult, RenderError> {
        let context = RenderContext::new(spec, options)?;
        let commands = prepare_scene(scene, &context)?;
        self.backend
            .render(&commands, (context.width, context.height), options)
    }

    /// Renders a scene from a `Project`.
    ///
    /// If `scene_id` is provided, that specific scene is rendered.
    /// If `None`, the first scene of the project is rendered by default.
    pub fn render_project(
        &mut self,
        project: &Project,
        scene_id: Option<&SceneId>,
        options: &RenderOptions,
    ) -> Result<RenderResult, RenderError> {
        if project.scenes.is_empty() {
            return Err(RenderError::ProjectEmpty);
        }

        let scene = if let Some(id) = scene_id {
            project
                .scenes
                .iter()
                .find(|s| &s.id == id)
                .ok_or_else(|| RenderError::SceneNotFound(id.clone()))?
        } else {
            &project.scenes[0]
        };

        self.render_scene(scene, &project.settings, options)
    }
}
