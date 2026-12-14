// Modified by the Zhiyi Bopomo project from BopoMola v1.1.0 (Apache-2.0).
//! File flags shared by model mapping and the learning store. A FIFO must
//! never block the input thread before the regular-file check.

#[cfg(target_vendor = "apple")]
mod platform {
    use std::os::fd::AsRawFd;

    pub(crate) const O_NOFOLLOW: i32 = 0x0100;
    pub(crate) const O_NONBLOCK: i32 = 0x0004;
    pub(crate) const ELOOP: i32 = 62;

    // Order data before rename without a full device flush on the key path.
    pub(crate) fn barrier(file: &std::fs::File) -> bool {
        const F_FULLFSYNC: i32 = 51;
        const F_BARRIERFSYNC: i32 = 85;
        extern "C" {
            fn fcntl(fd: i32, cmd: i32, ...) -> i32;
        }
        // SAFETY: the file owns a live fd and neither command takes an argument.
        let fd = file.as_raw_fd();
        unsafe { fcntl(fd, F_BARRIERFSYNC) != -1 || fcntl(fd, F_FULLFSYNC) != -1 }
    }
}

#[cfg(any(target_os = "linux", target_os = "android"))]
mod platform {
    // Linux UAPI, also used by Android bionic. asm-arm64/asm/fcntl.h
    // overrides the asm-generic O_NOFOLLOW used by x86_64.
    #[cfg(target_arch = "x86_64")]
    pub(crate) const O_NOFOLLOW: i32 = 0o400000;
    #[cfg(target_arch = "aarch64")]
    pub(crate) const O_NOFOLLOW: i32 = 0o100000;
    #[cfg(not(any(target_arch = "x86_64", target_arch = "aarch64")))]
    compile_error!("File flags are verified only for x86_64 and aarch64 Linux/Android");

    pub(crate) const O_NONBLOCK: i32 = 0o4000;
    pub(crate) const ELOOP: i32 = 40;

    pub(crate) fn barrier(file: &std::fs::File) -> bool {
        file.sync_data().is_ok()
    }
}

pub(crate) use platform::{barrier, ELOOP, O_NOFOLLOW, O_NONBLOCK};
