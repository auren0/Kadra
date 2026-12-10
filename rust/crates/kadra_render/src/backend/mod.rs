//! Abstract and concrete rendering backend implementations.

use crate::command::DrawCommand;
use crate::error::RenderError;
use crate::types::{RenderOptions, RenderResult};

pub mod cpu;
pub mod gpu;

pub use cpu::CpuBackend;
pub use gpu::NullGpuBackend;

/// Pluggable backend interface for executing drawing commands.
///
/// Decouples scene graph evaluation, hierarchy resolution, and layer sorting
/// from the concrete execution target (software CPU rasterizer, hardware wgpu, etc.).
pub trait RenderBackend: Send + Sync {
    /// Returns the human-readable identifier of the backend (e.g. "cpu-tiny-skia").
    fn name(&self) -> &'static str;

    /// Returns `true` if this backend executes on a hardware GPU device.
    fn is_gpu(&self) -> bool;

    /// Executes the list of draw commands targeting the given pixel dimensions.
    fn render(
        &mut self,
        commands: &[DrawCommand],
        target_size: (u32, u32),
        options: &RenderOptions,
    ) -> Result<RenderResult, RenderError>;
}
