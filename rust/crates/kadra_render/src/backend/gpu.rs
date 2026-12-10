//! GPU backend abstraction and headless target interface for future `wgpu` hardware rendering.

use super::cpu::CpuBackend;
use super::RenderBackend;
use crate::command::DrawCommand;
use crate::error::RenderError;
use crate::types::{RenderOptions, RenderResult};

/// Headless GPU target interface preparing for `wgpu` Metal/Vulkan/Direct3D integration.
///
/// In Phase P4-01, this backend serves as the structural abstraction point ensuring
/// that the scene graph preparation and draw command dispatch pipeline remain
/// 100% decoupled from whether pixels are rendered on CPU or GPU.
///
/// When actual hardware GPU initialization is requested without a physical GPU device
/// (e.g. in containerized CI environments), this backend records dispatched draw commands
/// and delegates rasterization to the software fallback pipeline.
#[derive(Debug, Default, Clone)]
pub struct NullGpuBackend {
    /// Recorded draw commands executed during the last render pass.
    pub last_commands_count: usize,
    /// Software fallback rasterizer.
    fallback: CpuBackend,
}

impl NullGpuBackend {
    /// Creates a new headless GPU backend interface.
    pub fn new() -> Self {
        Self {
            last_commands_count: 0,
            fallback: CpuBackend::new(),
        }
    }
}

impl RenderBackend for NullGpuBackend {
    fn name(&self) -> &'static str {
        "headless-gpu-stub"
    }

    fn is_gpu(&self) -> bool {
        true
    }

    fn render(
        &mut self,
        commands: &[DrawCommand],
        target_size: (u32, u32),
        options: &RenderOptions,
    ) -> Result<RenderResult, RenderError> {
        self.last_commands_count = commands.len();

        // Safe headless delegation to software pipeline
        self.fallback.render(commands, target_size, options)
    }
}
