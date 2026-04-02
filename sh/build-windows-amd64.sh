#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FRONTEND_DIR="$ROOT_DIR/frontend"
SOURCE_DIR="$ROOT_DIR/source"
RELEASE_DIR="$ROOT_DIR/releases/statping-windows-amd64"
BUILD_DIR="$ROOT_DIR/build"
OUTPUT_EXE="$RELEASE_DIR/statping.exe"
OUTPUT_ZIP="$BUILD_DIR/statping-windows-amd64.zip"
NODE_VERSION="${NODE_VERSION:-16.20.2}"
VERSION="${VERSION:-$(git -C "$ROOT_DIR" describe --tags --always --dirty 2>/dev/null || echo dev)}"
COMMIT="${COMMIT:-$(git -C "$ROOT_DIR" rev-parse HEAD)}"

log() {
  printf '[build-win-amd64] %s\n' "$*"
}

fail() {
  printf '[build-win-amd64] ERROR: %s\n' "$*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "missing required command: $1"
}

load_nvm() {
  export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"

  if [ -s "$NVM_DIR/nvm.sh" ]; then
    # shellcheck source=/dev/null
    . "$NVM_DIR/nvm.sh"
  elif command -v brew >/dev/null 2>&1; then
    local brew_nvm
    brew_nvm="$(brew --prefix nvm 2>/dev/null || true)"
    if [ -n "$brew_nvm" ] && [ -s "$brew_nvm/nvm.sh" ]; then
      # shellcheck source=/dev/null
      . "$brew_nvm/nvm.sh"
    fi
  fi

  command -v nvm >/dev/null 2>&1 || fail "nvm not found. Install nvm first, then rerun."
}

use_node_version() {
  load_nvm
  log "using Node.js $NODE_VERSION via nvm"
  nvm install "$NODE_VERSION" >/dev/null
  nvm use "$NODE_VERSION" >/dev/null
  log "active node: $(node -v)"
}

prepare_dirs() {
  mkdir -p "$RELEASE_DIR" "$BUILD_DIR"
  rm -f "$OUTPUT_EXE" "$OUTPUT_ZIP"
  rm -rf "$SOURCE_DIR/dist" "$FRONTEND_DIR/dist"
}

build_frontend() {
  log "building frontend"
  cd "$FRONTEND_DIR"
  yarn install
  yarn build

  log "copying frontend assets into source/dist"
  cp -r "$FRONTEND_DIR/dist" "$SOURCE_DIR/"
  cp -r "$FRONTEND_DIR/src/assets/scss" "$SOURCE_DIR/dist/"
  cp "$FRONTEND_DIR/public/robots.txt" "$SOURCE_DIR/dist/"
}

embed_assets() {
  log "embedding frontend assets with rice"
  cd "$SOURCE_DIR"
  rm -f rice-box.go
  rice embed-go
}

build_windows_binary() {
  log "building windows/amd64 binary"
  cd "$ROOT_DIR"
  CGO_ENABLED=1 \
  CC=x86_64-w64-mingw32-gcc \
  CXX=x86_64-w64-mingw32-g++ \
  GO111MODULE=on \
  GOOS=windows \
  GOARCH=amd64 \
  go build -a \
    -ldflags "-s -w -extldflags -static -X main.VERSION=$VERSION -X main.COMMIT=$COMMIT" \
    -o "$OUTPUT_EXE" ./cmd
}

package_zip() {
  log "packaging zip archive"
  cd "$ROOT_DIR"
  zip -j "$OUTPUT_ZIP" "$OUTPUT_EXE" >/dev/null
}

main() {
  require_cmd go
  require_cmd yarn
  require_cmd rice
  require_cmd zip
  require_cmd x86_64-w64-mingw32-gcc
  require_cmd x86_64-w64-mingw32-g++

  use_node_version
  prepare_dirs
  build_frontend
  embed_assets
  build_windows_binary
  package_zip

  log "done"
  log "exe: $OUTPUT_EXE"
  log "zip: $OUTPUT_ZIP"
}

main "$@"
