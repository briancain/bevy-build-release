.PHONY: build run fmt check test clean help \
        release-mac release-windows release-linux release-all \
        setup setup-mac setup-windows

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

# APP_NAME drives the output binary name, the release zip names, and the
# container volume names. Set it to match the `name` field in your Cargo.toml.
# Override per-invocation with: make <target> APP_NAME=foo
APP_NAME ?= bevy-game

VERSION := $(shell git describe --tags --always --dirty 2>/dev/null || echo "0.0.0")
RELEASE_DIR := release

# Container engine for the Linux build. Auto-detects in preference order
# docker -> finch -> podman. Override explicitly with:
#     make release-linux CONTAINER=finch
CONTAINER ?= $(shell for c in docker finch podman; do command -v $$c >/dev/null 2>&1 && { echo $$c; break; }; done)

LINUX_IMAGE  := $(APP_NAME)-linux-builder
CARGO_CACHE  := $(APP_NAME)-cargo-cache
CARGO_TARGET := $(APP_NAME)-cargo-target

# ---------------------------------------------------------------------------
# Development
# ---------------------------------------------------------------------------

help:
	@echo "Usage: make [target]"
	@echo ""
	@echo "Resolved: APP_NAME=$(APP_NAME)  VERSION=$(VERSION)  CONTAINER=$(CONTAINER)"
	@echo ""
	@echo "Development:"
	@echo "  build            Compile the project (debug)"
	@echo "  run              Build and run"
	@echo "  fmt              Format all Rust code"
	@echo "  check            Verify formatting + run clippy lints"
	@echo "  test             Run unit tests"
	@echo "  clean            Wipe build artifacts and release/"
	@echo ""
	@echo "Release:"
	@echo "  release-mac      Universal macOS binary, bundled into a zip"
	@echo "  release-windows  Windows binary (gnu cross-compile), bundled into a zip"
	@echo "  release-linux    Linux binary built in a container, bundled into a zip"
	@echo "  release-all      Clean and build all three platforms"
	@echo ""
	@echo "Setup (one-time toolchain bootstrap):"
	@echo "  setup            Install all cross-compile targets + toolchains"
	@echo "  setup-mac        Install macOS universal-binary targets"
	@echo "  setup-windows    Install Windows target + mingw-w64 linker"

build:
	cargo build

run:
	cargo run

fmt:
	cargo fmt

check:
	cargo fmt --check
	cargo clippy -- -D warnings

test:
	cargo test

clean:
	cargo clean
	rm -rf $(RELEASE_DIR)

# ---------------------------------------------------------------------------
# Release: macOS (universal binary via lipo)
# ---------------------------------------------------------------------------

release-mac:
	@echo "Building release for aarch64-apple-darwin..."
	cargo build --release --target aarch64-apple-darwin
	@echo "Building release for x86_64-apple-darwin..."
	cargo build --release --target x86_64-apple-darwin
	@echo "Creating universal binary..."
	@mkdir -p $(RELEASE_DIR)/$(APP_NAME)-mac
	lipo -create \
		target/aarch64-apple-darwin/release/$(APP_NAME) \
		target/x86_64-apple-darwin/release/$(APP_NAME) \
		-output $(RELEASE_DIR)/$(APP_NAME)-mac/$(APP_NAME)
	@APP_NAME="$(APP_NAME)" ./scripts/bundle_assets.sh $(RELEASE_DIR)/$(APP_NAME)-mac
	@echo "Creating zip..."
	@cd $(RELEASE_DIR) && zip -r $(APP_NAME)-mac-$(VERSION).zip $(APP_NAME)-mac
	@echo "Done: $(RELEASE_DIR)/$(APP_NAME)-mac-$(VERSION).zip"

# ---------------------------------------------------------------------------
# Release: Windows (gnu cross-compile — see README "Building for Windows")
# ---------------------------------------------------------------------------

release-windows:
	@echo "Building release for x86_64-pc-windows-gnu..."
	cargo build --release --target x86_64-pc-windows-gnu
	@echo "Bundling..."
	@mkdir -p $(RELEASE_DIR)/$(APP_NAME)-windows
	@cp target/x86_64-pc-windows-gnu/release/$(APP_NAME).exe $(RELEASE_DIR)/$(APP_NAME)-windows/
	@APP_NAME="$(APP_NAME)" ./scripts/bundle_assets.sh $(RELEASE_DIR)/$(APP_NAME)-windows
	@echo "Creating zip..."
	@cd $(RELEASE_DIR) && zip -r $(APP_NAME)-windows-$(VERSION).zip $(APP_NAME)-windows
	@echo "Done: $(RELEASE_DIR)/$(APP_NAME)-windows-$(VERSION).zip"

# ---------------------------------------------------------------------------
# Release: Linux (built inside a container so host libc/deps don't matter)
# ---------------------------------------------------------------------------

release-linux:
	@test -n "$(CONTAINER)" || { echo "ERROR: no container engine found (need docker, finch, or podman). See README."; exit 1; }
	@echo "Using container engine: $(CONTAINER)"
	@echo "Building Linux builder image..."
	$(CONTAINER) build --platform linux/amd64 -t $(LINUX_IMAGE) -f Dockerfile.linux-build .
	@echo "Building release for x86_64-unknown-linux-gnu..."
	$(CONTAINER) run --rm --platform linux/amd64 \
		-v $(CURDIR):/build \
		-v $(CARGO_CACHE):/usr/local/cargo/registry \
		-v $(CARGO_TARGET):/build/target \
		$(LINUX_IMAGE) \
		cargo build --release --target x86_64-unknown-linux-gnu
	@echo "Extracting binary from container volume..."
	@mkdir -p $(RELEASE_DIR)/$(APP_NAME)-linux
	$(CONTAINER) run --rm --platform linux/amd64 \
		-v $(CARGO_TARGET):/build/target \
		-v $(CURDIR)/$(RELEASE_DIR):/out \
		$(LINUX_IMAGE) \
		cp /build/target/x86_64-unknown-linux-gnu/release/$(APP_NAME) /out/$(APP_NAME)-linux/$(APP_NAME)
	@APP_NAME="$(APP_NAME)" ./scripts/bundle_assets.sh $(RELEASE_DIR)/$(APP_NAME)-linux
	@echo "Creating zip..."
	@cd $(RELEASE_DIR) && zip -r $(APP_NAME)-linux-$(VERSION).zip $(APP_NAME)-linux
	@echo "Done: $(RELEASE_DIR)/$(APP_NAME)-linux-$(VERSION).zip"

release-all:
	@echo "=== Building all platforms ==="
	@rm -rf $(RELEASE_DIR)
	@echo "\n=== Mac ==="
	$(MAKE) release-mac
	@echo "\n=== Windows ==="
	$(MAKE) release-windows
	@echo "\n=== Linux ==="
	$(MAKE) release-linux
	@echo "\n=== All releases built ==="
	@ls -lh $(RELEASE_DIR)/*.zip

# ---------------------------------------------------------------------------
# One-time toolchain setup
# ---------------------------------------------------------------------------

setup: setup-mac setup-windows
	@echo ""
	@echo "Toolchain setup complete."
	@echo "Linux builds use a container ($(CONTAINER)); no rustup target needed."

setup-mac:
	rustup target add aarch64-apple-darwin x86_64-apple-darwin

# Installs the two things Windows cross-compilation needs:
#   1. the Rust std library for the gnu target
#   2. a mingw-w64 toolchain (provides the linker Rust auto-detects)
# Idempotent: skips the mingw install if the linker is already on PATH.
setup-windows:
	rustup target add x86_64-pc-windows-gnu
	@if command -v x86_64-w64-mingw32-gcc >/dev/null 2>&1; then \
		echo "mingw-w64 already present: $$(x86_64-w64-mingw32-gcc --version | head -1)"; \
	elif [ "$$(uname)" = "Darwin" ]; then \
		echo "Installing mingw-w64 via Homebrew..."; brew install mingw-w64; \
	elif command -v apt-get >/dev/null 2>&1; then \
		echo "Installing mingw-w64 via apt..."; sudo apt-get update && sudo apt-get install -y gcc-mingw-w64-x86-64; \
	elif command -v pacman >/dev/null 2>&1; then \
		echo "Installing mingw-w64 via pacman..."; sudo pacman -S --needed mingw-w64-gcc; \
	else \
		echo "Could not auto-install mingw-w64. Install it manually (see README), then re-run."; exit 1; \
	fi
