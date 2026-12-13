// Modified by the Zhiyi Bopomo project from BopoMola v1.1.0 (Apache-2.0).
use std::sync::{Condvar, Mutex};

/// Two, not one: with 3 test threads (the macOS runner's cores) two engines at once made this file faster on the Mac and
/// kept the summed RSS of the test process and its children under the limit (docs/spec/release-and-ci.md §4 has the numbers).
const ENGINES_AT_ONCE: usize = 2;
static BUSY: Mutex<usize> = Mutex::new(0);
static FREED: Condvar = Condvar::new();

/// One of the ENGINES_AT_ONCE places, held until dropped.
pub(crate) struct Slot;
pub(crate) fn slot() -> Slot {
    let mut busy = BUSY.lock().unwrap_or_else(|e| e.into_inner());
    while *busy >= ENGINES_AT_ONCE {
        busy = FREED.wait(busy).unwrap_or_else(|e| e.into_inner());
    }
    *busy += 1;
    Slot
}
impl Drop for Slot {
    fn drop(&mut self) {
        *BUSY.lock().unwrap_or_else(|e| e.into_inner()) -= 1;
        FREED.notify_one();
    }
}
