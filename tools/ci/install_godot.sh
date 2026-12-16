#!/usr/bin/env bash
# Installs the pinned Godot editor (headless-capable) and, with --templates,
# the export templates. Downloads come from the official GitHub releases and
# are verified against pinned SHA-512 checksums before use.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$HERE/godot_version.env"
TAG="${GODOT_VERSION}-${GODOT_FLAVOR}"
BASE="https://github.com/godotengine/godot/releases/download/${TAG}"
CACHE="${GODOT_CACHE_DIR:-$HOME/.cache/mine-climb-godot}"
BIN_DIR="${GODOT_BIN_DIR:-$HOME/.local/bin}"
mkdir -p "$CACHE" "$BIN_DIR"

fetch() { # name sha512
  local name="$1" sum="$2"
  if [[ ! -f "$CACHE/$name" ]] || ! echo "$sum  $CACHE/$name" | sha512sum -c --status -; then
    echo "Downloading $name"
    curl -fsSL --retry 3 -o "$CACHE/$name" "$BASE/$name"
  fi
  echo "$sum  $CACHE/$name" | sha512sum -c -
}

EDITOR_ZIP="Godot_v${TAG}_linux.x86_64.zip"
fetch "$EDITOR_ZIP" "$GODOT_EDITOR_SHA512"
unzip -o -q "$CACHE/$EDITOR_ZIP" -d "$CACHE/editor"
ln -sf "$CACHE/editor/Godot_v${TAG}_linux.x86_64" "$BIN_DIR/godot"
"$BIN_DIR/godot" --version

if [[ "${1:-}" == "--templates" ]]; then
  TPZ="Godot_v${TAG}_export_templates.tpz"
  DEST="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.${GODOT_FLAVOR}"
  if [[ ! -f "$DEST/windows_release_x86_64.exe" ]]; then
    fetch "$TPZ" "$GODOT_TEMPLATES_SHA512"
    mkdir -p "$DEST"
    unzip -o -q -j "$CACHE/$TPZ" \
      'templates/version.txt' 'templates/icudt_godot.dat' \
      'templates/windows_release_x86_64.exe' 'templates/windows_debug_x86_64.exe' \
      'templates/windows_release_x86_64_console.exe' 'templates/windows_debug_x86_64_console.exe' \
      'templates/linux_release.x86_64' 'templates/linux_debug.x86_64' \
      'templates/macos.zip' -d "$DEST"
    rm -f "$CACHE/$TPZ"   # 670 MB; the unpacked templates are what gets cached
  fi
  ls -la "$DEST"
fi
