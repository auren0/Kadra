//! Time and frame rate representations using integer microseconds.

use serde::{Deserialize, Serialize};
use std::fmt;
use std::ops::{Add, AddAssign, Sub, SubAssign};

/// Integer microsecond timestamp or duration.
///
/// Using integer microseconds (`i64`) prevents floating-point rounding drift
/// across 23.976, 24, 25, 29.97, 30, 50, 60, and 120 FPS timelines.
#[derive(
    Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize, Default,
)]
#[serde(transparent)]
pub struct TimeMicros(pub i64);

impl TimeMicros {
    /// Zero microsecond constant.
    pub const ZERO: TimeMicros = TimeMicros(0);
    /// Microseconds per second.
    pub const MICROS_PER_SEC: i64 = 1_000_000;
    /// Microseconds per millisecond.
    pub const MICROS_PER_MS: i64 = 1_000;

    /// Creates a timestamp from microseconds.
    pub const fn from_micros(micros: i64) -> Self {
        Self(micros)
    }

    /// Creates a timestamp from milliseconds.
    pub const fn from_millis(millis: i64) -> Self {
        Self(millis * Self::MICROS_PER_MS)
    }

    /// Creates a timestamp from floating-point seconds.
    pub fn from_seconds_f64(seconds: f64) -> Self {
        Self((seconds * Self::MICROS_PER_SEC as f64).round() as i64)
    }

    /// Returns the raw value in microseconds.
    pub const fn as_micros(&self) -> i64 {
        self.0
    }

    /// Returns the value in milliseconds.
    pub const fn as_millis(&self) -> i64 {
        self.0 / Self::MICROS_PER_MS
    }

    /// Returns the value as floating-point seconds.
    pub fn as_seconds_f64(&self) -> f64 {
        self.0 as f64 / Self::MICROS_PER_SEC as f64
    }

    /// Returns true if the timestamp is non-negative.
    pub const fn is_non_negative(&self) -> bool {
        self.0 >= 0
    }
}

impl fmt::Display for TimeMicros {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}µs", self.0)
    }
}

impl From<i64> for TimeMicros {
    fn from(micros: i64) -> Self {
        Self(micros)
    }
}

impl From<TimeMicros> for i64 {
    fn from(t: TimeMicros) -> Self {
        t.0
    }
}

impl Add for TimeMicros {
    type Output = Self;
    fn add(self, rhs: Self) -> Self::Output {
        Self(self.0 + rhs.0)
    }
}

impl AddAssign for TimeMicros {
    fn add_assign(&mut self, rhs: Self) {
        self.0 += rhs.0;
    }
}

impl Sub for TimeMicros {
    type Output = Self;
    fn sub(self, rhs: Self) -> Self::Output {
        Self(self.0 - rhs.0)
    }
}

impl SubAssign for TimeMicros {
    fn sub_assign(&mut self, rhs: Self) {
        self.0 -= rhs.0;
    }
}

/// A half-open time range `[start, start + duration)`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct TimeRange {
    /// Start time in microseconds (inclusive).
    pub start: TimeMicros,
    /// Duration in microseconds.
    pub duration: TimeMicros,
}

impl TimeRange {
    /// Creates a new time range from start time and duration.
    pub const fn new(start: TimeMicros, duration: TimeMicros) -> Self {
        Self { start, duration }
    }

    /// Creates a time range from `[in_us, out_us)` bounds.
    pub fn from_in_out(in_us: TimeMicros, out_us: TimeMicros) -> Self {
        let duration = if out_us >= in_us {
            out_us - in_us
        } else {
            TimeMicros::ZERO
        };
        Self {
            start: in_us,
            duration,
        }
    }

    /// Returns the end timestamp (exclusive).
    pub fn end(&self) -> TimeMicros {
        self.start + self.duration
    }

    /// Returns true if the time range contains the specified timestamp.
    pub fn contains(&self, time: TimeMicros) -> bool {
        time >= self.start && time < self.end()
    }

    /// Returns true if this range overlaps with another range.
    pub fn overlaps(&self, other: &TimeRange) -> bool {
        self.start < other.end() && other.start < self.end()
    }
}

/// Rational frame rate representation for accurate timecode calculations.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct FrameRate {
    /// Numerator (e.g. 30000 for 29.97 FPS, 30 for 30 FPS).
    pub numerator: u32,
    /// Denominator (e.g. 1001 for 29.97 FPS, 1 for 30 FPS).
    pub denominator: u32,
}

impl FrameRate {
    /// Creates a standard integer frame rate.
    pub const fn fps(fps: u32) -> Self {
        Self {
            numerator: fps,
            denominator: 1,
        }
    }

    /// 23.976 FPS (standard cinema / NTSC film).
    pub const fn fps_23_976() -> Self {
        Self {
            numerator: 24000,
            denominator: 1001,
        }
    }

    /// 24 FPS (cinema standard).
    pub const fn fps_24() -> Self {
        Self::fps(24)
    }

    /// 25 FPS (PAL standard).
    pub const fn fps_25() -> Self {
        Self::fps(25)
    }

    /// 29.97 FPS (NTSC standard).
    pub const fn fps_29_97() -> Self {
        Self {
            numerator: 30000,
            denominator: 1001,
        }
    }

    /// 30 FPS (standard digital video).
    pub const fn fps_30() -> Self {
        Self::fps(30)
    }

    /// 50 FPS (PAL high frame rate).
    pub const fn fps_50() -> Self {
        Self::fps(50)
    }

    /// 59.94 FPS (NTSC high frame rate).
    pub const fn fps_59_94() -> Self {
        Self {
            numerator: 60000,
            denominator: 1001,
        }
    }

    /// 60 FPS (high frame rate digital video / web).
    pub const fn fps_60() -> Self {
        Self::fps(60)
    }

    /// Returns the frame rate as a floating point number.
    pub fn as_f64(&self) -> f64 {
        if self.denominator == 0 {
            0.0
        } else {
            self.numerator as f64 / self.denominator as f64
        }
    }

    /// Converts a frame index to microseconds.
    pub fn frame_to_time(&self, frame: u64) -> TimeMicros {
        if self.numerator == 0 {
            return TimeMicros::ZERO;
        }
        let micros =
            (frame as u128 * self.denominator as u128 * TimeMicros::MICROS_PER_SEC as u128)
                / self.numerator as u128;
        TimeMicros(micros as i64)
    }

    /// Converts microseconds to the nearest frame index.
    pub fn time_to_frame(&self, time: TimeMicros) -> u64 {
        if time.0 <= 0 || self.denominator == 0 {
            return 0;
        }
        let frames = (time.0 as u128 * self.numerator as u128)
            / (self.denominator as u128 * TimeMicros::MICROS_PER_SEC as u128);
        frames as u64
    }
}

impl Default for FrameRate {
    fn default() -> Self {
        Self::fps_30()
    }
}
