#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/qt-plugin/build"
PLASMA_DEST="$HOME/.local/share/plasma/wallpapers/org.rwall.wallpaper"
BIN_DEST="$HOME/.local/bin"

echo "==> Building Rust workspace (release)..."
cargo build --release --manifest-path "$ROOT_DIR/Cargo.toml"

echo "==> Configuring & building Qt6 GPU QML plugin..."
cmake -S "$ROOT_DIR/qt-plugin" -B "$BUILD_DIR" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DRWALL_CORE_LIB="$ROOT_DIR/target/release/librwall_core.a"
cmake --build "$BUILD_DIR"

echo "==> Installing CLI to $BIN_DEST/rwall..."
mkdir -p "$BIN_DEST"
install -m 755 "$ROOT_DIR/target/release/rwall" "$BIN_DEST/rwall"

echo "==> Installing Plasma 6 wallpaper plugin to $PLASMA_DEST..."
rm -rf "$PLASMA_DEST"
mkdir -p "$PLASMA_DEST"
cp -r "$ROOT_DIR/plasma-plugin/org.rwall.wallpaper/"* "$PLASMA_DEST/"
mkdir -p "$PLASMA_DEST/contents/ui/org/rwall"
cp -r "$BUILD_DIR/org/rwall/"* "$PLASMA_DEST/contents/ui/org/rwall/"

echo ""
echo "Done! Installed:"
echo "  CLI:    $BIN_DEST/rwall"
echo "  Plugin: $PLASMA_DEST"
echo ""
echo "Quick preview test (without changing Plasma wallpaper yet):"
echo "  QML_IMPORT_PATH=\"$BUILD_DIR\" qml6 \"$ROOT_DIR/preview.qml\""
echo ""
echo "Then in another terminal:"
echo "  $BIN_DEST/rwall img /path/to/image.jpg --transition wave --duration 0.8"
