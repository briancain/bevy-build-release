#!/bin/bash
# Bundles game assets into a release directory.
#
# Behavior:
#   1. If assets/manifest.txt exists, copies ONLY the paths it lists (curated
#      bundle — keeps unused/source assets out of the shipped build).
#   2. If there is no manifest, copies the ENTIRE assets/ directory and warns.
#   3. After copying, scans the bundled assets for `license.txt` files and, if
#      any are found, generates a CREDITS.txt. If none are found, no credits
#      file is written (nothing to credit).
#
# License files are parsed in Sketchfab's export format:
#     * title:        ...
#     * author:       ...
#     * source:       ...
#     * license type: ...
# If your assets use a different convention, adjust the parsing block below.
#
# Usage:   APP_NAME="My Game" ./scripts/bundle_assets.sh <dest-dir>
set -euo pipefail

DEST="${1:?usage: bundle_assets.sh <dest-dir>}"
APP_NAME="${APP_NAME:-Game}"
ASSET_SRC="assets"
MANIFEST="$ASSET_SRC/manifest.txt"
CREDITS="$DEST/CREDITS.txt"

# Nothing to bundle if there's no assets directory at all.
if [ ! -d "$ASSET_SRC" ]; then
    echo "No '$ASSET_SRC' directory found; skipping asset bundling."
    exit 0
fi

mkdir -p "$DEST/assets"

# --- Copy assets ---------------------------------------------------------
if [ -f "$MANIFEST" ]; then
    echo "Bundling assets listed in $MANIFEST..."
    while IFS= read -r line; do
        # Skip comments and blank lines.
        case "$line" in \#*|"") continue;; esac
        src="$ASSET_SRC/$line"
        if [ -d "$src" ]; then
            mkdir -p "$DEST/assets/$line"
            cp -R "$src/." "$DEST/assets/$line/"
        elif [ -f "$src" ]; then
            mkdir -p "$DEST/assets/$(dirname "$line")"
            cp "$src" "$DEST/assets/$line"
        else
            echo "WARNING: manifest entry not found: $src" >&2
        fi
    done < "$MANIFEST"
else
    echo "WARNING: no $MANIFEST found — copying the entire $ASSET_SRC/ directory." >&2
    cp -R "$ASSET_SRC/." "$DEST/assets/"
fi

# --- Generate credits (only if license files exist) ----------------------
licenses=$(find "$DEST/assets" -name "license.txt" | sort)

if [ -z "$licenses" ]; then
    echo "No license.txt files found; skipping CREDITS.txt."
    exit 0
fi

{
    echo "$APP_NAME — Asset Credits"
    echo "========================"
    echo ""
    echo "This build uses the following third-party assets."
    echo ""

    echo "$licenses" | while read -r lic; do
        # Strip the leading "* field:" label and any surrounding whitespace.
        strip() { grep -m1 "^\* $1:" "$lic" | sed -E "s/^\* $1:[[:space:]]*//"; }
        title=$(strip "title")
        author=$(strip "author")
        source=$(strip "source")
        license=$(strip "license type")

        if [ -n "$title" ]; then
            echo "\"$title\""
            [ -n "$author" ]  && echo "  Author:  $author"
            [ -n "$source" ]  && echo "  Source:  $source"
            [ -n "$license" ] && echo "  License: $license"
            echo ""
        fi
    done
} > "$CREDITS"

echo "Credits written to $CREDITS"
