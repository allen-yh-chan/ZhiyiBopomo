//! Per-key latency budget for the replay tests.
//!
//! A key must stay under 16 ms at p95 (one 60 Hz frame). See docs/spec/evaluation.md §7.
#![allow(dead_code)] // some test files use it only in release builds

use std::time::Duration;

/// 16 ms, or `SHANJIE_KEY_BUDGET_MS` when it is set to a whole number of milliseconds (a bad value panics).
pub fn key_budget() -> Duration {
    match std::env::var("SHANJIE_KEY_BUDGET_MS") {
        Ok(v) => Duration::from_millis(v.parse().expect("SHANJIE_KEY_BUDGET_MS must be a whole number of milliseconds")),
        Err(_) => Duration::from_millis(16),
    }
}
