# Bevy Build & Release Tooling

Cross-platform build and release tooling for [Bevy](https://bevyengine.org/)
games. Produces distributable **macOS**, **Windows**, and **Linux** builds from
a single macOS or Linux host, with assets bundled and credits generated
automatically.

**The point of this repo is the tooling** — the `Makefile`, `Dockerfile.linux-build`,
and `scripts/`. The tiny Bevy app in `src/` is just a placeholder so everything
compiles and you can watch the tooling work end to end. Delete it and drop in
your own game; set one variable (`APP_NAME`) at the top of the `Makefile` and
the rest follows.

## What you get

| File | Purpose |
|---|---|
| `Makefile` | All build, release, and setup targets |
| `Dockerfile.linux-build` | Debian image with Bevy's Linux deps, for the Linux build |
| `scripts/bundle_assets.sh` | Copies assets into a release dir + generates credits |
| `assets/manifest.txt` | Optional list of which assets to ship |

To use it in your own project, copy those files into your Bevy package root,
then set `APP_NAME` at the top of the `Makefile` to match your crate name. That
single value drives the binary name, the release zip names, and the container
volume names. (The version is read dynamically from git, so only the name needs
setting.)

## Quick start

```sh
make help          # shows detected APP_NAME / VERSION / CONTAINER and all targets
make run           # build and run the placeholder app
make setup         # install cross-compile toolchains (one time)
make release-all   # build mac, windows, and linux zips into release/
```

## Development targets

```
make build   # cargo build (debug)
make run     # build and run
make fmt     # cargo fmt
make check   # cargo fmt --check + cargo clippy -D warnings
make test    # cargo test
make clean   # cargo clean + remove release/
```

## Release targets

```
make release-mac       # universal (arm64 + x86_64) macOS binary, zipped
make release-windows   # Windows .exe via gnu cross-compile, zipped
make release-linux     # Linux binary built in a container, zipped
make release-all       # clean, then build all three
```

Output goes to `release/<app>-<platform>-<version>.zip`. The version comes from
`git describe --tags --always --dirty`.

## Prerequisites

### macOS builds (host must be macOS)

`lipo` (ships with Xcode command line tools) plus the two Rust targets:

```sh
make setup-mac     # rustup target add aarch64-apple-darwin x86_64-apple-darwin
```

### Building for Windows (from macOS or Linux)

> If you're **on Windows**, you don't need any of this — just `cargo build --release`
> natively. Cross-compiling only applies when your host is macOS or Linux.

Two things are required, and that's the whole "trick":

1. **The Rust standard library for the gnu target** — easy to forget; without it
   you get a "can't find crate for `std`" error:
   ```sh
   rustup target add x86_64-pc-windows-gnu
   ```
2. **A mingw-w64 toolchain on your PATH** — provides `x86_64-w64-mingw32-gcc`,
   which Rust auto-detects as the linker for the gnu target:
   - **macOS:** `brew install mingw-w64`
   - **Debian/Ubuntu:** `sudo apt-get install gcc-mingw-w64-x86-64`
   - **Arch:** `sudo pacman -S mingw-w64-gcc`

That's it — no `.cargo/config.toml` linker override, no copying runtime objects,
and no DLLs to ship alongside the `.exe` (the gnu target statically links the
runtime). Or just run:

```sh
make setup-windows   # does both steps above, idempotently, for your OS
```

> **Alternative:** you can instead target `x86_64-pc-windows-msvc` with
> [`cargo-xwin`](https://github.com/rust-cross/cargo-xwin), which downloads the
> Windows SDK automatically and avoids mingw entirely. The gnu path here works
> and ships a single static binary, so this template sticks with it — but msvc
> is a reasonable swap if you prefer it.

### Linux builds (a container engine)

The Linux binary is built inside a container so the host's libc and system
libraries don't affect the result. The tooling **auto-detects** an engine in
this order: **docker → finch → podman**. Any of them works; install whichever
you already use:

- [Docker](https://docs.docker.com/get-docker/)
- [Finch](https://github.com/runfinch/finch) (`finch vm start` first)
- [Podman](https://podman.io/)

Override the auto-detection explicitly:

```sh
make release-linux CONTAINER=finch
```

Cargo's registry and target dirs are persisted in named container volumes
(`<app>-cargo-cache`, `<app>-cargo-target`) so incremental Linux builds are fast.

## Asset handling

`scripts/bundle_assets.sh` runs automatically during each release target and
copies your assets into the bundle. It has three behaviors:

1. **Manifest present** (`assets/manifest.txt`) — copies only the listed paths.
   This keeps source files, experiments, and large working files out of the
   shipped build. Directories copy their whole tree; files copy individually.
2. **No manifest** — copies the entire `assets/` directory and prints a warning.
3. **Credits** — after copying, it scans the bundled assets for `license.txt`
   files. If it finds any, it generates `CREDITS.txt`; if there are none, it
   writes nothing.

### License format

Credits parsing expects [Sketchfab](https://sketchfab.com/)-style export
`license.txt` files:

```
* title:        Some Model
* author:       Some Author (https://...)
* source:       https://...
* license type: CC-BY-4.0 (...)
```

See `assets/sprites/license.txt` for a working example. If your assets use a
different convention, adjust the parsing block in `scripts/bundle_assets.sh` —
it's a small, clearly-marked section. If you don't ship third-party assets at
all, just don't include any `license.txt` files and no credits file is produced.

## Adapting to your project

1. Copy `Makefile`, `Dockerfile.linux-build`, and `scripts/` into your Bevy
   package root.
2. Set `APP_NAME` at the top of the `Makefile` to match your crate name. It
   becomes the binary name, zip name, and container volume prefix. You can also
   override it per build: `make release-all APP_NAME=foo`.
3. (Optional) Add an `assets/manifest.txt` listing what to ship.
4. (Optional) Copy `build.rs` and the `env!("BUILD_VERSION")` line if you want
   the git version baked into your binary.
5. Run `make setup`, then `make release-all`.
