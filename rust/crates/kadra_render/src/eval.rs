//! Interpolation and evaluation of animatable properties across timeline microseconds.

use kadra_doc::{Animatable, ColorRgba, EasingKind, Point2D, Scale2D, TimeMicros};

/// Evaluates an easing curve factor for a normalized progress value `t` in `[0.0, 1.0]`.
pub fn evaluate_easing(easing: &EasingKind, t: f64) -> f64 {
    let clamped_t = t.clamp(0.0, 1.0);
    match easing {
        EasingKind::Linear => clamped_t,
        EasingKind::EaseIn => clamped_t * clamped_t,
        EasingKind::EaseOut => 1.0 - (1.0 - clamped_t) * (1.0 - clamped_t),
        EasingKind::EaseInOut => {
            if clamped_t < 0.5 {
                2.0 * clamped_t * clamped_t
            } else {
                1.0 - (-2.0 * clamped_t + 2.0).powi(2) / 2.0
            }
        }
        EasingKind::Step => {
            if clamped_t >= 1.0 {
                1.0
            } else {
                0.0
            }
        }
        EasingKind::CubicBezier { x1, y1, x2, y2 } => {
            // Fast cubic-bezier approximation
            sample_cubic_bezier(*x1, *y1, *x2, *y2, clamped_t)
        }
        EasingKind::Spring { stiffness, damping } => {
            // Simplified damped harmonic oscillation approximation
            let omega = stiffness.abs().sqrt().max(0.1);
            let zeta = (damping.abs() / (2.0 * omega)).clamp(0.1, 1.5);
            let envelope = (-zeta * omega * clamped_t).exp();
            1.0 - envelope * (omega * clamped_t).cos()
        }
    }
}

fn sample_cubic_bezier(_x1: f64, y1: f64, _x2: f64, y2: f64, t: f64) -> f64 {
    // 1D Bezier curve evaluation along y for normalized parameter t
    let one_minus_t = 1.0 - t;
    3.0 * one_minus_t * one_minus_t * t * y1 + 3.0 * one_minus_t * t * t * y2 + t * t * t
}

/// Helper trait to linearly interpolate between two values of type `T`.
pub trait Lerp {
    /// Linearly interpolates from `self` to `other` by parameter `factor` in `[0.0, 1.0]`.
    fn lerp(&self, other: &Self, factor: f64) -> Self;
}

impl Lerp for f64 {
    fn lerp(&self, other: &Self, factor: f64) -> Self {
        self + factor * (other - self)
    }
}

impl Lerp for Point2D {
    fn lerp(&self, other: &Self, factor: f64) -> Self {
        Point2D::new(self.x.lerp(&other.x, factor), self.y.lerp(&other.y, factor))
    }
}

impl Lerp for Scale2D {
    fn lerp(&self, other: &Self, factor: f64) -> Self {
        Scale2D::new(self.x.lerp(&other.x, factor), self.y.lerp(&other.y, factor))
    }
}

impl Lerp for ColorRgba {
    fn lerp(&self, other: &Self, factor: f64) -> Self {
        let f = factor.clamp(0.0, 1.0);
        let r = (self.r as f64).lerp(&(other.r as f64), f).round() as u8;
        let g = (self.g as f64).lerp(&(other.g as f64), f).round() as u8;
        let b = (self.b as f64).lerp(&(other.b as f64), f).round() as u8;
        let a = (self.a as f64).lerp(&(other.a as f64), f).round() as u8;
        ColorRgba::rgba(r, g, b, a)
    }
}

/// Evaluates an [`Animatable<T>`] at a specific timestamp `time`.
pub fn evaluate_animatable<T: Clone + Lerp>(
    anim: &Animatable<T>,
    time: TimeMicros,
    default: T,
) -> T {
    match anim {
        Animatable::Static { value } => value.clone(),
        Animatable::Keyframed { keyframes } => {
            if keyframes.is_empty() {
                return default;
            }
            if keyframes.len() == 1 || time <= keyframes[0].time {
                return keyframes[0].value.clone();
            }
            if time >= keyframes.last().unwrap().time {
                return keyframes.last().unwrap().value.clone();
            }

            // Find surrounding keyframes
            for i in 0..keyframes.len() - 1 {
                let k0 = &keyframes[i];
                let k1 = &keyframes[i + 1];

                if time >= k0.time && time <= k1.time {
                    let dt = (k1.time.as_micros() - k0.time.as_micros()) as f64;
                    if dt <= 0.0 {
                        return k1.value.clone();
                    }
                    let progress = (time.as_micros() - k0.time.as_micros()) as f64 / dt;
                    let eased_factor = evaluate_easing(&k0.easing, progress);
                    return k0.value.lerp(&k1.value, eased_factor);
                }
            }

            keyframes.last().unwrap().value.clone()
        }
    }
}
