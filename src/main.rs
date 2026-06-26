//! Minimal Bevy application — a placeholder so this template compiles, runs,
//! and exercises the build/release tooling out of the box.
//!
//! THIS IS NOT THE POINT OF THE REPO. The point is the Makefile, Dockerfile,
//! and scripts/. Delete this file and drop in your own game; the tooling reads
//! everything it needs from Cargo.toml.

use bevy::prelude::*;

fn main() {
    println!("bevy-game starting (build {})", env!("BUILD_VERSION"));

    App::new()
        .add_plugins(DefaultPlugins.set(WindowPlugin {
            primary_window: Some(Window {
                title: "Bevy Build/Release Template".to_string(),
                ..default()
            }),
            ..default()
        }))
        .add_systems(Startup, setup)
        .run();
}

/// Spawns a 2D camera so the window renders cleanly instead of hitting an empty
/// render graph.
fn setup(mut commands: Commands) {
    commands.spawn(Camera2d);
}
