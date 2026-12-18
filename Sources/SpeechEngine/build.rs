// SPDX-License-Identifier: GPL-3.0-or-later
//
// On Apple Silicon the engine links ggml's Metal code, whose `@available`
// checks call `__isPlatformVersionAtLeast` from clang's own runtime. rustc
// links with `-nodefaultlibs`, which leaves that runtime out, so it is named
// here from the toolchain that compiled the C++ side.
use std::process::Command;

fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    let os = std::env::var("CARGO_CFG_TARGET_OS").unwrap_or_default();
    let arch = std::env::var("CARGO_CFG_TARGET_ARCH").unwrap_or_default();
    if os != "macos" || arch != "aarch64" {
        return;
    }
    let Ok(output) = Command::new("xcrun").args(["clang", "-print-resource-dir"]).output() else {
        return;
    };
    let resources = String::from_utf8_lossy(&output.stdout).trim().to_string();
    let runtime = format!("{resources}/lib/darwin/libclang_rt.osx.a");
    if !resources.is_empty() && std::path::Path::new(&runtime).exists() {
        println!("cargo:rustc-link-arg={runtime}");
    }
}
