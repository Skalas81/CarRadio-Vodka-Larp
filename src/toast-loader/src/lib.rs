//! Car Radio's toast loader: a mod the game loads from its mods folder. It only starts
//! car-radio-toast\CarRadioToast.exe beside it (the animated toasts, in a process of its
//! own, so nothing it does can stop the game) and does nothing else in the game.
use std::ffi::{c_void, OsString};
use std::os::windows::ffi::OsStringExt;
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::Command;

#[link(name = "kernel32")]
extern "system" {
    fn GetModuleFileNameW(module: *mut c_void, name: *mut u16, size: u32) -> u32;
    fn DisableThreadLibraryCalls(module: *mut c_void) -> i32;
}

const DLL_PROCESS_ATTACH: u32 = 1;
const DETACHED_PROCESS: u32 = 0x0000_0008;

#[no_mangle]
pub extern "system" fn DllMain(module: *mut c_void, reason: u32, _reserved: *mut c_void) -> i32 {
    if reason == DLL_PROCESS_ATTACH {
        unsafe { DisableThreadLibraryCalls(module) };
        let m = module as usize;
        // Not inside DllMain: the thread runs once the loader is done with us.
        let _ = std::thread::Builder::new().name("carradio-toast".into()).spawn(move || start(m));
    }
    1
}

fn start(module: usize) {
    let mut buf = [0u16; 1024];
    let n = unsafe { GetModuleFileNameW(module as *mut c_void, buf.as_mut_ptr(), buf.len() as u32) } as usize;
    if n == 0 || n >= buf.len() {
        return;
    }
    let dll = PathBuf::from(OsString::from_wide(&buf[..n]));
    let Some(mods) = dll.parent() else { return };
    let exe = mods.join("car-radio-toast").join("CarRadioToast.exe");
    if !exe.is_file() {
        return;
    }
    let _ = Command::new(&exe)
        .arg("--pid")
        .arg(std::process::id().to_string())
        .arg("--log")
        .arg(mods.join("musicmode.log"))
        .current_dir(mods)
        .creation_flags(DETACHED_PROCESS)
        .spawn();
}
