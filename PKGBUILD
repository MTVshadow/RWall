# Maintainer: MTVshadow
pkgname=rwall
pkgver=0.6.0
pkgrel=1
pkgdesc="Fast Rust + Qt6 GPU live wallpaper engine for KDE Plasma 6, Hyprland, Sway, Niri, X11 & GNOME (Video/GIF/WebP, 15 music-reactive FX, 25 visualizers + live shape editor, ambient audio, GLSL/QML scripting, 6 cross-WM widgets, Game Mode)"
arch=('x86_64' 'aarch64')
url="https://github.com/MTVshadow/RWall"
license=('GPL-3.0-or-later')
depends=(
    'qt6-base'
    'qt6-declarative'
    'qt6-multimedia'
    'kirigami'
    'ffmpeg'
)
makedepends=(
    'rust'
    'cargo'
    'cmake'
    'ninja'
    'qt6-shadertools'
    'layer-shell-qt'
)
optdepends=(
    'libplasma: native KDE Plasma 6 desktop wallpaper plugin'
    'layer-shell-qt: native Wayland wlr-layer-shell background for Hyprland, Sway, Niri, River'
    'gnome-shell: GNOME Wayland live wallpaper bridge extension (rwall@rwall.org)'
    'gamemode: automatic Game Mode pause via D-Bus'
    'pipewire-pulse: system audio reactivity via parec'
    'alsa-utils: optional legacy ALSA audio capture chain (arecord)'
    'qt6-shadertools: on-the-fly compilation of custom user GLSL .frag shaders'
    'upower: automatic pause when running on laptop battery'
)

build() {
    local root_dir="$startdir"
    cargo build --release --manifest-path "$root_dir/Cargo.toml"

    cmake -S "$root_dir/qt-plugin" -B "$srcdir/qt-build" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DRWALL_CORE_LIB="$root_dir/target/release/librwall_core.a"
    cmake --build "$srcdir/qt-build"
}

package() {
    local root_dir="$startdir"
    local rwall_bin="$root_dir/target/release/rwall"
    install -Dm755 "$rwall_bin" "$pkgdir/usr/bin/rwall"
    install -Dm755 "$srcdir/qt-build/rwall-daemon" "$pkgdir/usr/bin/rwall-daemon"
    ln -sf "rwall-daemon" "$pkgdir/usr/bin/rwall-gui"

    # Systemd user unit for standalone Wayland/X11 WM sessions
    install -dm755 "$pkgdir/usr/lib/systemd/user"
    sed 's|%h/.local/bin/rwall-daemon|/usr/bin/rwall-daemon|g' \
        "$root_dir/scripts/rwall-daemon.service" \
        > "$pkgdir/usr/lib/systemd/user/rwall-daemon.service"

    # Shell completions
    install -dm755 "$pkgdir/usr/share/bash-completion/completions"
    install -dm755 "$pkgdir/usr/share/zsh/site-functions"
    install -dm755 "$pkgdir/usr/share/fish/vendor_completions.d"
    "$rwall_bin" completions bash > "$pkgdir/usr/share/bash-completion/completions/rwall"
    "$rwall_bin" completions zsh > "$pkgdir/usr/share/zsh/site-functions/_rwall"
    "$rwall_bin" completions fish > "$pkgdir/usr/share/fish/vendor_completions.d/rwall.fish"

    local dest="$pkgdir/usr/share/plasma/wallpapers/org.rwall.wallpaper"
    install -dm755 "$dest"
    cp -r "$root_dir/plasma-plugin/org.rwall.wallpaper/"* "$dest/"
    install -dm755 "$dest/contents/ui/org/rwall"
    cp -r "$srcdir/qt-build/org/rwall/"* "$dest/contents/ui/org/rwall/"

    # GNOME Shell Bridge Extension (workaround for Mutter lacking wlr-layer-shell)
    local gnome_dest="$pkgdir/usr/share/gnome-shell/extensions/rwall@rwall.org"
    install -Dm644 "$root_dir/gnome-extension/rwall@rwall.org/metadata.json" "$gnome_dest/metadata.json"
    install -Dm644 "$root_dir/gnome-extension/rwall@rwall.org/extension.js" "$gnome_dest/extension.js"

    install -Dm644 "$root_dir/LICENSE" "$pkgdir/usr/share/licenses/$pkgname/LICENSE"
    install -Dm644 "$root_dir/README.md" "$pkgdir/usr/share/doc/$pkgname/README.md"
    install -Dm644 "$root_dir/SCRIPTING.md" "$pkgdir/usr/share/doc/$pkgname/SCRIPTING.md"
}
