#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/qt-plugin/build"
PLASMA_DEST="$HOME/.local/share/plasma/wallpapers/org.rwall.wallpaper"
BIN_DEST="$HOME/.local/bin"
SYSTEMD_DEST="$HOME/.config/systemd/user"

echo "==> Building Rust workspace (release)..."
cargo build --release --manifest-path "$ROOT_DIR/Cargo.toml"

echo "==> Configuring & building Qt6 GPU QML plugin + standalone rwall-daemon..."
cmake -S "$ROOT_DIR/qt-plugin" -B "$BUILD_DIR" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DRWALL_CORE_LIB="$ROOT_DIR/target/release/librwall_core.a"
cmake --build "$BUILD_DIR"

echo "==> Installing CLI & multi-WM daemon to $BIN_DEST..."
mkdir -p "$BIN_DEST"
install -m 755 "$ROOT_DIR/target/release/rwall" "$BIN_DEST/rwall"
install -m 755 "$BUILD_DIR/rwall-daemon" "$BIN_DEST/rwall-daemon"
ln -sf "rwall-daemon" "$BIN_DEST/rwall-gui"

echo "==> Installing Plasma 6 wallpaper plugin & shared QML UI to $PLASMA_DEST..."
rm -rf "$PLASMA_DEST"
mkdir -p "$PLASMA_DEST"
cp -r "$ROOT_DIR/plasma-plugin/org.rwall.wallpaper/"* "$PLASMA_DEST/"
mkdir -p "$PLASMA_DEST/contents/ui/org/rwall"
cp -r "$BUILD_DIR/org/rwall/"* "$PLASMA_DEST/contents/ui/org/rwall/"

echo "==> Installing user systemd service to $SYSTEMD_DEST/rwall-daemon.service..."
mkdir -p "$SYSTEMD_DEST"
install -m 644 "$ROOT_DIR/scripts/rwall-daemon.service" "$SYSTEMD_DEST/rwall-daemon.service"

echo ""
echo "Done! Installed:"
echo "  CLI:            $BIN_DEST/rwall"
echo "  Multi-WM Daemon:$BIN_DEST/rwall-daemon  (Hyprland / Sway / Niri / X11)"
echo "  Settings GUI:   $BIN_DEST/rwall-gui     (or: rwall gui)"
echo "  Plasma Plugin:  $PLASMA_DEST"
echo "  Systemd Unit:   $SYSTEMD_DEST/rwall-daemon.service"
echo ""
echo "KDE Plasma 6:"
echo "  kquitapp6 plasmashell; kstart plasmashell"
echo ""
echo "Hyprland / Sway / Niri:"
echo "  exec-once = rwall-daemon   # or: systemctl --user enable --now rwall-daemon"
echo "  rwall gui                  # open standalone RWall Studio settings"
