# RWall — Fast Rust + Qt6 GPU Live Wallpaper Engine

<p align="center">
  <b>Native KDE Plasma 6 Wallpaper Plugin &amp; Multi-WM Wayland / X11 Daemon (Hyprland · Sway · Niri · i3 · bspwm · River · Wayfire)</b><br/>
  <sub>
    <a href="LICENSE">GPL-3.0-or-later</a> ·
    Rust + Qt6 RHI / GLSL ·
    AMD / Intel / NVIDIA ·
    PipeWire / PulseAudio / ALSA ·
    <a href="README.uk.md">🇺🇦 Українська версія</a>
  </sub>
</p>

<p align="center">
  <img src="assets/demo.webp" alt="RWall Live Wallpaper Demo — Audio Visualizers, GPU Effects, Weather &amp; Clock Widgets" width="860"/><br/>
  <sub>Real-time capture on Linux: FFT audio visualizers, music-reactive shaders, live snow &amp; weather, spinning MPRIS vinyl cover, 3D parallax &amp; clock styles · <a href="assets/demo.mp4">Download 720p MP4</a></sub>
</p>

**RWall** is a fast, lightweight, 100% open-source GPU live wallpaper engine built with **Rust + Qt6 RHI/GLSL**. It brings hardware-accelerated video wallpapers, 15 music-reactive shaders, 25 real-time audio visualizers with live GPU shape constructors, ambient soundscapes, an open GLSL/QML scripting system, 6 cross-WM desktop widgets, and a full GUI studio — with zero paywalls, a fraction of the RAM/VRAM of Wallpaper Engine, and **`0% CPU / 0% GPU`** during games, fullscreen windows, screen lock, or silence.

---

## Highlights

### Media Engine & Performance
- **Every format out of the box:**
  - **Images:** `PNG`, `JPEG` (`zune-jpeg`), `WebP`, `BMP`, `QOI` — scaled directly on the GPU.
  - **Streaming animations:** `GIF`, animated `WebP`, `APNG` — instant 1st-frame start without unpacking all frames into RAM.
  - **Hardware-decoded video:** `MP4`, `WebM`, `MKV`, `MOV`, `AVI` via system **FFmpeg** with automatic GPU cascade: **VA-API (AMD / Intel)** → **NVDEC CUDA (NVIDIA)** → **VDPAU (legacy NVIDIA)** → multi-threaded CPU fallback, plus **native NV12 pass-through** and **persistent zero-copy `QRhiTexture` (`R8`/`RG8`/`RGBA8`) in-place GPU uploads** (zero `QImage`/`QThreadPool` RGBA expansion, 4× lower PCIe bandwidth & video VRAM).
- **Render Quality & Graphics Pipeline (per monitor):**
  - **FPS Limit:** `Auto`, `15`, `24`, `30`, `45`, `60`, `75`, `90`, `120 FPS` — paces shader, mouse, and video frame publishing while preserving exact `1.0×` playback speed.
  - **Anti-Aliasing:** `Off`, **FXAA** (edge-aware smoothing), or **SSAA 2× (RGSS)** (4-tap rotated-grid supersampling for crisp downscaling of 1440p/4K videos onto smaller screens).
  - **Post-Processing:** `Off`, **Standard** (ACES Filmic tone mapping + vibrance + subtle vignette), or **Ultra** (+ Contrast-Adaptive Sharpening **CAS** + HDR highlight bloom).
  - **Lighting:** `Off`, **Studio** (2.5D normal-mapped key light & specular relief), or **Dynamic** (cursor spotlight + audio-reactive edge rim lighting).
  - **Reflections:** `Off`, **Glossy/Wet Floor** (animated Fresnel reflection along the lower screen), or **Screen Glass + Floor** (+ cursor-parallax glass sheen).
  - **Background Blur & Customizable Vignette:** **5 blur modes** (General uniform blur, 13-tap 2D Gaussian blur, plus **Horizontal, Vertical & Cross X+Y fluted-glass striped blur** — keeping visualizers & widgets sharp on top) with strength & radius sliders, plus **6 Vignette shapes** (Classic radial, Horizontal cinema bands, Vertical curtains, Rectangular frame, Horizontal stripes, Vertical stripes) with strength, radius, softness, and `#HEX` color picker.
- **Shared Media Pool:** multiple monitors or settings previews displaying the same video/GIF decode it **once** (no duplicate RAM or hardware-decoder sessions).
- **Live GPU transitions:** `fade`, `wipe`, `grow`, `wave`, `pixelate`, `none` (with configurable duration & angle) — smoothly crossfade between images ↔ GIFs ↔ videos.
- **Per-monitor independence & GPU transforms:** independent settings per display plus zero-cost horizontal/vertical flip and 90°/180°/270° rotation.

### 15 Music-Reactive GPU Effects + 5 Live Weather Shaders
- **15 combinable post-processing effects** — each with **4 dedicated fine-tuning sliders** and an individual **`🎵` kick/bass/hi-hat music-reaction toggle** (plus a `0–200%` global reaction slider):
  `bw`, `glitch`, `film`, `stereo` (3D anaglyph), `crt` (edge-to-edge convex glass CRT, no black bars), `bloom`, `pixel`, `sepia`, `neon` (with kick-reactive edge glow great for Ambilight/LED strips), `vaporwave`, `rain`, `matrix`, `thermal`, `ripple` (kick-driven shockwaves + cursor waves), and **`glints`** (4-point diamond starbursts, bokeh & cursor/beat-reactive anamorphic lens flares).
- **Interactive 3D Mouse Parallax:** smooth cursor-driven depth shift & zoom (accessible in both *Wallpaper* and *Effects* tabs), with exact shader-locked alignment for the MPRIS vinyl cover and track label.
- **User Scripting Engine ([SCRIPTING.md](SCRIPTING.md)):**
  - **ShaderToy-style GLSL scripts (`~/.config/rwall/shaders/*.glsl`):** write a short `vec3 rwallMain(vec2 uv, vec3 bg)` with live 16-band FFT (`rwallBand`/`rwallPeak`), `iBass`, `iKick`, `iMouse`, `iAccent1`, and up to 4 `// @param` directives — RWall auto-compiles via `qsb` and generates live UI sliders automatically.
  - **Custom QML / JavaScript User Widgets (`~/.config/rwall/widgets/*.qml`):** opt-in desktop widgets receiving a clean reactive `rwall` API object (audio spectrum, MPRIS, weather, palette, pause state) — works identically on Plasma 6 and `rwall-daemon`, with **one-click starter examples** built right into Settings!
- **5 procedural GPU weather shaders:** `snow`, `fog`, `rain`, `storm` (with sheet lightning), and `sun` (sunbeams / twinkling night stars) — synced automatically with real-world weather via Open-Meteo, plus optional night dimming.
- **Media Overlay Layer:** composite animated `GIF`, `WebP`, `MP4`, `WebM`, or transparent `PNG` effects on top of your wallpaper (`screen`, `add`, `alpha`, `multiply`, `overlay`).

### PipeWire / PulseAudio / ALSA Audio Reactivity (512-pt FFT) & MPRIS
- **512-point Radix-2 FFT + Auto-Gain + Kick/Hi-Hat Transient Detector** (`0% CPU / 0% GPU` in silence):
  - **Default chain (PipeWire / PulseAudio):** clean `parec` → `pw-record` capture (works on PipeWire, `pipewire-pulse`, and classic PulseAudio).
  - **Dedicated ALSA Architecture mode (opt-in toggle in UI or `rwall audio --alsa=true`):** completely isolated ALSA-only chain via `arecord` (auto-detects `snd-aloop` Loopback → `default`, or custom PCM device) and direct raw PCM FIFO (`/tmp/mpd.fifo`) — zero PipeWire/PulseAudio dependencies.
- **25 built-in audio visualizer styles:**
  - **13 Equalizer styles:** `bars`, `classic`, `led`, `wave`, `reflection`, `dots`, `mountain`, `blocks`, `cyber_grid`, `oscilloscope`, `flame`, `needles`, and **`horizon`** (center plasma pulse line `—^—O—^—` that cleanly breaks around the audio circle) — plus a **real-time GPU Shape Constructor** (Arc/Dome, Wedge V, S-Wave, 3D Perspective, Zigzag, ±45° tilt, width, X offset, live miniature preview, and saveable/deletable custom presets alongside protected built-in presets).
  - **12 360° Audio Circle styles:** `wave`, `bars`, `shockwave`, `dual_bars`, `led_ring`, `dots_orbit`, `sunburst`, `polygon`, `helix`, `radar`, `eclipse`, `needles` — plus a **real-time GPU Shape Morphing Constructor** (morph any of the 12 styles into a triangle, square, diamond, pentagon, hexagon, star, or oval with 3–12 vertices, `-100%..+100%` morph, X/Y aspect, rotation, live contour preview, and custom user presets).
- **Optional FX routing:** pass equalizers and circles through active GPU shaders (e.g. CRT, 3D Stereo, Glitch, Bloom).
- **MPRIS Integration** (Spotify, browsers, MPV, Tauon, etc.): spinning vinyl album art & track label synced pixel-for-pixel with the audio circle (including 3D parallax, bass zoom, and CRT curvature), plus optional live palette extraction from album covers.
- **Ambient / Atmosphere Audio Track (with Real-Time FFT Isolation):** loop any custom `.mp3`, `.ogg`, `.opus`, `.flac`, `.wav`, `.m4a`, or `.webm` soundscape (rain, forest, fireplace, etc.) from `~/.config/rwall/ambient/` or any folder — with smooth fade-in/out, multi-monitor echo prevention, automatic pause during fullscreen/games/lockscreen, smart **MPRIS ducking (25%) / auto-pause**, and **real-time 16-band FFT spectral cancellation** so equalizers, audio circles, and music-reactive effects react strictly to external music and never twitch from your ambient track.

### Desktop Widgets (Rendered Behind Desktop Icons — 100% Cross-WM Compatible)
All 6 desktop widgets have **zero KDE Plasma runtime dependencies** (work identically on KDE Plasma 6, Hyprland, Sway, Niri, i3, bspwm, and X11; GNOME is Pre-Alpha) and include **extended per-widget customization** (fine X/Y screen offset, custom system font picker, card backdrop opacity & `#HEX` color, corner radius, border thickness, and independent audio kick reactivity):
- **Clock (9 styles):** Minimal, Glass, Neon, Analog Dial, Cyberpunk HUD, Glitch, Retro LED, Aurora, and **3D Mechanical Flip Clock** (split-flap hours/minutes/seconds with real X-axis folding animation) — plus explicit **Seconds (`HH:MM` / `HH:MM:SS`)** selector, 5 combinable effects, custom font/weight & letter spacing.
- **System Monitor & Disk Storage (6 styles):** Minimal, Glass, Neon, Cyberpunk HUD, Aurora, and 1-line Compact Pill — tracks **CPU, RAM, GPU, VRAM, Temperatures**, and **Disk / Storage partitions** (auto-detects `/`, `/home`, mounted drives, and FUSE/`rclone` mounts like `GoogleDrive`, or custom comma-separated paths) with per-metric toggles and selectable refresh interval (`1/2/5 s`).
- **Live Weather (Open-Meteo, no API key):** 7 widget styles including true GPU Gaussian Neon glow, `°C` / `°F` toggle, per-field toggles (city, condition, wind, humidity), and auto-synced GPU weather shaders.
- **Network Speed Monitor (6 styles):** real-time **Download ↓ / Upload ↑** speeds directly from `/proc/net/dev`, live dual-color **Sparkline graph**, active interface badge (auto or pinned interface), and optional session traffic totals (`GB`).
- **Battery & Wireless Devices (6 styles):** tracks laptop batteries, UPS, Bluetooth headphones, wireless mice, keyboards, gamepads, and styluses via **non-blocking async UPower D-Bus** with automatic **`/sys/class/power_supply` kernel fallback** (works on minimal tiling WMs even without `upowerd`).
- **MPRIS Vinyl Cover & Track Label:** pixel-locked to the 360° audio circle with 3D parallax & CRT dome sync.

### Gallery, Profiles, Theme Packs & Zero-Cost Game Mode
- **Built-in Wallpaper Gallery:** async thumbnail cache (`~/.cache/rwall/thumbs/`), Drag & Drop, Favorites, and **one-click Steam Workshop (Wallpaper Engine) video/image importer**.
- **Playlists, Profiles & Day/Night schedule:** folder slideshows, saved scene profiles (`~/.config/rwall/profiles.json`), and automatic time-of-day switching.
- **Portable `.rwall` theme packs:** export and share complete scenes (wallpaper + effects + overlay + shader + widget settings) as a single `.rwall` archive via GUI or CLI.
- **Auto-palette sync:** sub-millisecond dominant color extraction for visualizers, widgets, **KDE Plasma global accent**, and **Hyprland active window borders** (`general:col.active_border`).
- **Smart Auto-Pause (`0% CPU / 0% GPU`):**
  - **Feral GameMode** (`gamemoded`) via D-Bus
  - **Fullscreen / maximized windows** per monitor (native KWin, **Hyprland**, **Sway**, **Niri**, **i3**, **bspwm** IPC)
  - **Screen lock** (`ScreenSaver`) and **laptop battery** (`UPower`)

### Security & Hardening
- **Opt-in local-only QML user widgets:** disabled by default; when enabled, `UserWidgetsOverlay` validates every path via C++ `canonicalFilePath()` and strictly restricts execution to local `.qml` files inside `~/.config/rwall/widgets/` (blocks remote URLs and symlink traversal).
- **Hardened `.rwall` theme pack importer:** enforces archive & per-entry decompression limits (blocks ZIP bombs), checked offset arithmetic, asset extension allowlists, and strips security-sensitive keys (`CustomWidgetsEnabled`, `CustomWidgetsJson`, `AudioAlsaDevice`, etc.) so imported themes can never silently execute scripts or redirect host devices.
- **Locked-down local IPC & Workshop scanner:** user-only (`0600`) Unix socket with 64 KiB request cap & concurrent client limit; canonical path containment on Steam Workshop `project.json` media & preview files; atomic `QSaveFile` writes for user configs and favorites.

### User Data & Customization Folders

| Path | Purpose |
|---|---|
| `~/.config/rwall/shaders/` | Custom ShaderToy-style `.glsl` / `.frag` / `.qsb` GPU scripts (see [SCRIPTING.md](SCRIPTING.md)) |
| `~/.config/rwall/widgets/` | Custom opt-in `.qml` / JS desktop widgets (see [SCRIPTING.md](SCRIPTING.md)) |
| `~/.config/rwall/ambient/` | Custom background ambient audio loops (`.mp3`, `.ogg`, `.opus`, `.flac`, `.wav`, `.m4a`, `.webm`) |
| `~/.config/rwall/shape_presets.json` | Saved custom Circle & Equalizer shape presets (built-in presets remain protected) |
| `~/.config/rwall/profiles.json` | Saved scene profiles & Day/Night schedule |
| `~/.config/rwall/daemon.json` | Standalone multi-WM `rwall-daemon` per-monitor configuration |

---

## Hardware, Audio & Desktop Support

### Desktops & Window Managers

| Environment | Integration | Auto-Pause on Fullscreen | Accent Sync |
|---|---|---|---|
| **KDE Plasma 6** | Native Wallpaper Plugin (`org.rwall.wallpaper`) | KWin TaskManager | Plasma Accent |
| **Hyprland** | `rwall-daemon` (`wlr-layer-shell`) + `rwall gui` | Direct Hyprland IPC socket | `col.active_border` |
| **Sway / Niri / River / Wayfire** | `rwall-daemon` (`wlr-layer-shell`) + `rwall gui` | `swaymsg` / `niri` IPC | Palette widgets |
| **i3 / bspwm / Awesome / Openbox / X11** | `rwall-daemon` (`_NET_WM_WINDOW_TYPE_DESKTOP` via XCB) | `i3-msg` / `bspc` IPC | Palette widgets |
| **GNOME 45–51 (Wayland)** *(Pre-Alpha)* | `rwall-daemon --gnome` + `rwall@rwall.org` Extension *(Pre-Alpha workaround)* | GNOME Shell Extension *(experimental)* | Palette widgets |

### GPU, CPU & Audio Backends

| Subsystem | Supported Backends | Notes |
|---|---|---|
| **AMD GPU** | FFmpeg **VA-API** + native `amdgpu` sysfs telemetry | Zero extra deps |
| **Intel GPU** | FFmpeg **VA-API** + `i915` / `xe` hwmon telemetry | Integrated & Arc GPUs |
| **NVIDIA GPU** | FFmpeg **NVDEC CUDA** / **VDPAU** + runtime **NVML** (`dlopen`) | Zero link-time CUDA/NVIDIA build deps |
| **CPU & Arch** | `x86_64` & `aarch64` (`k10temp`, `zenpower`, `coretemp`, `acpitz`, `thinkpad`, `dell_smm`, `cpu_thermal`) | Multi-threaded CPU video fallback |
| **Audio** | **PipeWire / PulseAudio** (`parec` → `pw-record`) · opt-in **ALSA Architecture** (`arecord` / `snd-aloop` / FIFO) | Switch cleanly in Settings → Audio or CLI |

---

## Build Dependencies

- **Arch Linux:**
  ```bash
  sudo pacman -S --needed rust cargo cmake ninja qt6-base qt6-declarative qt6-multimedia qt6-shadertools kirigami ffmpeg
  # For KDE Plasma 6 plugin:
  sudo pacman -S --needed libplasma
  # For Hyprland / Sway / Niri (Wayland wlr-layer-shell):
  sudo pacman -S --needed layer-shell-qt qt6-wayland
  # Optional (PipeWire/Pulse audio reactivity, legacy ALSA capture, & Game Mode):
  sudo pacman -S --needed pipewire-pulse alsa-utils gamemode
  ```
- **Fedora:**
  ```bash
  sudo dnf install rust cargo cmake ninja-build qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtmultimedia-devel qt6-qtshadertools-devel kf6-kirigami-devel plasma-workspace-devel layer-shell-qt-devel ffmpeg-free-devel libxcb-devel
  ```
- **Ubuntu / Debian (Qt6 / Plasma 6):**
  ```bash
  sudo apt install cargo rustc cmake ninja-build qt6-base-dev qt6-declarative-dev qt6-multimedia-dev qt6-shadertools-dev libavformat-dev libavcodec-dev libavutil-dev libswscale-dev libxcb1-dev
  ```

---

## Installation

### 1. Local user install (no `sudo` required)
```bash
git clone https://github.com/MTVshadow/RWall.git
cd RWall
./scripts/build_and_install.sh
```

- **KDE Plasma 6:**
  ```bash
  kquitapp6 plasmashell; kstart plasmashell
  ```
  Then **Right-click Desktop → Configure Desktop and Wallpaper → Wallpaper Type → RWall (Rust GPU)**.
- **Hyprland** (`~/.config/hypr/hyprland.conf`):
  ```ini
  exec-once = rwall-daemon
  ```
- **i3 / bspwm (X11):**
  ```ini
  # ~/.config/i3/config
  exec --no-startup-id rwall-daemon
  # ~/.config/bspwm/bspwmrc
  rwall-daemon &
  ```
- **Sway / Niri / Wayfire (or systemd user service):**
  ```bash
  systemctl --user enable --now rwall-daemon
  ```
- **GNOME 45–51 (Pre-Alpha — Wayland workaround; Mutter lacks `wlr-layer-shell`):**
  > **Status: Pre-Alpha / Experimental.** Because GNOME Mutter does not implement `zwlr_layer_shell_v1` and frequently changes internal Shell/Clutter APIs, GNOME support is currently **Pre-Alpha** with known multi-monitor sizing and occlusion-pause quirks (single primary monitor works best). For a rock-solid daily driver, use **KDE Plasma 6**, **Hyprland**, **Sway**, **Niri**, or **i3/bspwm**.

  `./scripts/build_and_install.sh` (or `PKGBUILD`) installs the experimental `rwall@rwall.org` GNOME Shell bridge extension (`gnome-extension/rwall@rwall.org/`), which clones `rwall-daemon --gnome` surfaces onto `_backgroundGroup` and hides them from Overview / Alt+Tab.
  ```bash
  # 1. Log out and log back in once so GNOME Shell discovers the new extension
  # 2. Enable the experimental bridge extension:
  gnome-extensions enable rwall@rwall.org
  # 3. Start the daemon (auto-detects GNOME, or pass --gnome explicitly):
  rwall-daemon --gnome
  # 4. Configure wallpapers, shaders & widgets:
  rwall gui
  ```
- **Open standalone Settings GUI (`RWall Studio`) on any WM:**
  ```bash
  rwall gui          # or: rwall-gui / rwall-daemon --settings
  ```
  All changes are saved per monitor in `~/.config/rwall/daemon.json` and applied live to `rwall-daemon` without restarting.

### 2. Arch Linux Package (`PKGBUILD`)
Installs `rwall`, `rwall-daemon`, `rwall-gui`, `rwall-daemon.service`, shell completions (`bash`/`zsh`/`fish`), and the KDE Plasma 6 plugin system-wide (`x86_64` and `aarch64`):
```bash
makepkg -si
```

---

## CLI Cheatsheet (`rwall`)

```bash
# Set wallpaper (image, GIF, WebP, MP4, WebM) with live GPU transition
rwall img ~/Wallpapers/cyber.mp4 --transition wave --duration 0.8 --angle 45 --fill cover
rwall img ~/Wallpapers/scene.mp4 --speed 0.5 -o HDMI-A-1
rwall speed 1.25

# Slideshow / playlist from folder
rwall playlist ~/Wallpapers --interval 600 --shuffle --transition grow
rwall next
rwall prev
rwall playlist --stop

# GPU effects (combine freely with '+' or ',')
rwall effect glitch+stereo --intensity 0.8
rwall effect crt+bloom+glints --intensity 0.75
rwall effect noir | vhs | 3dglitch | cyberpunk | retro | rainynight | music
rwall effect none

# Media overlay (GIF / MP4 / WebM / transparent PNG)
rwall overlay ~/Effects/snow.mp4 --blend screen --opacity 0.85
rwall overlay --clear

# Audio reactivity (PipeWire/PulseAudio by default, or opt-in ALSA Architecture)
rwall audio on --sensitivity 1.2 --fx-react 1.0 --fx-react-mask neon+bloom+glitch
rwall audio on --eq-opacity 0.85 --circle-opacity 0.9 --apply-effects true
rwall audio on --alsa=true                                      # ALSA auto (snd-aloop -> default)
rwall audio on --alsa=true --alsa-device plughw:Loopback,1,0    # specific ALSA PCM device
rwall audio on --alsa=true --alsa-device /tmp/mpd.fifo          # raw PCM FIFO (e.g. mpd)
rwall viz --color auto --circle-style dual_bars --circle-x 0.5 --circle-y 0.5 --circle-scale 1.1
rwall viz --eq-style horizon --eq-color rainbow --eq-scale 1.15 --eq-mirror true
rwall viz --color "#FF44CC"
rwall palette on                                                # sync Plasma / Hyprland accent color

# Saved profiles & Day/Night schedule
rwall profile save chill
rwall profile load chill
rwall profile list
rwall day-night on --morning chill --day work --evening synth --night noir

# Portable .rwall theme packs
rwall pack export ~/Themes/cyber.rwall --name "Cyber Night"
rwall pack import ~/Themes/cyber.rwall

# Multi-WM daemon & standalone Settings GUI
rwall gui
rwall daemon --windowed

# Shell completions
rwall completions zsh  > ~/.zfunc/_rwall
rwall completions bash > ~/.local/share/bash-completion/completions/rwall
rwall completions fish > ~/.config/fish/completions/rwall.fish

# Pause, solid color clear, and status
rwall pause
rwall resume
rwall clear 121216
rwall status
```

---

## License

RWall is free and open-source software licensed under the **[GNU General Public License v3.0 or later](LICENSE)** (`GPL-3.0-or-later`). Anyone is free to use, study, modify, and share it, and derivative works must remain open-source under the same license.
