#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
BUILD_DIR="${JCB_BUILD_DIR:-$HOME/Developer/Builds/JCB_Digger}"
mkdir -p "$BUILD_DIR"
swift test --scratch-path "$BUILD_DIR/.build"
