// Embeds the crate version plus the current git short SHA into a compile-time
// environment variable named BUILD_VERSION, so a running binary can report
// exactly which commit it was built from. Read it with env!("BUILD_VERSION").
//
// Optional template sugar: delete this file (and the env! call in src/main.rs)
// if you don't want git info baked into your binary.
use std::process::Command;

fn main() {
    let version = env!("CARGO_PKG_VERSION");

    let sha = Command::new("git")
        .args(["rev-parse", "--short", "HEAD"])
        .output()
        .ok()
        .filter(|o| o.status.success())
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string())
        .unwrap_or_else(|| "unknown".to_string());

    let dirty = Command::new("git")
        .args(["diff", "--quiet", "HEAD"])
        .status()
        .map(|s| !s.success())
        .unwrap_or(false);

    let full = if dirty {
        format!("{version}+{sha}-dirty")
    } else {
        format!("{version}+{sha}")
    };

    println!("cargo::rustc-env=BUILD_VERSION={full}");
    println!("cargo::rerun-if-changed=.git/HEAD");
    println!("cargo::rerun-if-changed=.git/refs/");
}
