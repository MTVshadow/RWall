# Maintainer: MTVshadow
pkgname=rwall
pkgver=0.5.0
pkgrel=1
pkgdesc="Fast Rust GPU wallpaper engine and native KDE Plasma 6 wallpaper plugin (Images, GIF/WebP/APNG, VA-API Video, 16 GPU effects + 5 Weather effects, 24 Audio Visualizers, Clock/Weather/System Monitor widgets, Gallery, Profiles, .rwall packs, Game Mode)"
arch=('x86_64')
url="https://github.com/MTVshadow/RWall"
license=('MIT')
depends=(
    'qt6-base'
    'qt6-declarative'
    'libplasma'
    'kirigami'
    'ffmpeg'
)
makedepends=(
    'rust'
    'cargo'
    'cmake'
    'ninja'
    'qt6-shadertools'
)
optdepends=(
    'gamemode: automatic Game Mode pause via D-Bus'
    'pipewire-pulse: system audio reactivity via parec'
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

    install -Dm644 "$root_dir/LICENSE" "$pkgdir/usr/share/licenses/$pkgname/LICENSE"
    install -Dm644 "$root_dir/README.md" "$pkgdir/usr/share/doc/$pkgname/README.md"
}
