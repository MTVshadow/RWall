# RWall Scripting Guide (GLSL Shaders & QML/JS Widgets)

RWall lets anyone write, customize, and share their own **GPU visualizers/effects** (equalizers, audio rings, retro filters, particles) and **custom desktop widgets** (HUDs, custom clocks, music cards, interactive overlays) with zero C++ compilation.

Click **"Встановити приклади" (Install Examples)** inside RWall Settings to drop 3 ready-to-use starter scripts into your config folder:

- **Shader scripts:** `~/.config/rwall/shaders/*.glsl` (or `*.frag`)
- **Widget scripts:** `~/.config/rwall/widgets/*.qml`

---

## 1. ShaderToy-Style GLSL Scripts (Equalizers, Circles & Effects)

Drop any `.glsl` or `.frag` file into `~/.config/rwall/shaders/`. You only need to write a single `vec3 rwallMain(vec2 uv, vec3 bg)` function — RWall automatically wraps it with the live wallpaper texture, 16-band FFT audio spectrum, cursor coordinates, palette colors, and compiles it on the fly via Qt6 `qsb` (with SHA-1 caching).

### Minimal Example

```glsl
// @name My Neon Pulse
// @description Simple bass-reactive vignette glow
// @param glow 0.1 2.0 0.85 Glow Strength
// @param hue 0.0 1.0 0.55 Color Hue

vec3 rwallMain(vec2 uv, vec3 bg) {
    vec2 p = uv - 0.5;
    p.x *= iAspect;
    float ring = exp(-abs(length(p) - (0.24 + iBass * 0.08)) * 50.0);
    return bg + rwallHue(p_hue) * ring * p_glow;
}
```

### Metadata Directives & Auto-Generated UI Sliders

Add comment directives at the top of your `.glsl` file and RWall will automatically show its name, description, and **up to 4 live sliders** in the Settings UI:

```glsl
// @name Display Name
// @description Short description shown in Settings
// @param <key> <min> <max> <default> <Label text...>
```

Each `@param <key>` becomes a GLSL macro `p_<key>` (as well as `iParam0`..`iParam3`).

### Built-in Uniforms & Helper Functions

| Symbol | Type | Description |
|---|---|---|
| `uv` | `vec2` | Normalized screen coordinates (`0..1`, top-left is `(0, 0)`) |
| `bg` | `vec3` | Current video/image wallpaper RGB at `uv` |
| `rwallBg(vec2 uv)` | `vec3` | Sample wallpaper at any UV (for distortion / refraction / blur) |
| `iTime` | `float` | Elapsed animation time in seconds (freezes cleanly on auto-pause) |
| `iResolution` | `vec2` | Wallpaper surface resolution in pixels |
| `iAspect` | `float` | Aspect ratio (`iResolution.x / iResolution.y`) |
| `iMouse` | `vec2` | Normalized cursor position (`0..1`) |
| `iMouseVel` | `float` | Cursor movement speed |
| `iIntensity` | `float` | Global Effect Intensity slider (`0..1`) |
| `iAudioPresence` | `float` | `1.0` when audio capture is active, `0.0` when silent/off |
| `iBass` / `iMid` / `iHigh` | `float` | Smoothed bass, mid, and treble energy (`0..1`) |
| `iKick` / `iHighPulse` | `float` | Beat onset punch for bass kicks and hi-hats (`0..1.5`) |
| `rwallBand(float x01)` | `float` | Interpolated 16-band FFT spectrum at `x01` (`0.0` bass → `1.0` treble) |
| `rwallPeak(float x01)` | `float` | Falling peak-hold value at `x01` (`0..1`) |
| `iAccent1` / `iAccent2` | `vec3` | Live dominant colors extracted from wallpaper or MPRIS album art |
| `rwallHue(float h)` | `vec3` | Fast HSV-to-RGB rainbow helper (`h` in `0..1`) |
| `rwallHash(vec2 p)` | `float` | Fast deterministic 2D pseudo-random hash (`0..1`) |

> **Tip for cross-platform compatibility:** Always use explicit float literals (`1.0`, not `1` or `1.0f`) and constant loop bounds (`for (int i = 0; i < 32; ++i)`) so Qt6 `qsb` compiles cleanly for OpenGL, OpenGL ES, and Vulkan.

> **Advanced mode:** If your `.frag` file already begins with `#version 440`, RWall compiles it verbatim without adding the wrapper.

---

## 2. Custom QML / JavaScript User Widgets

Drop any `.qml` file into `~/.config/rwall/widgets/` and enable **"Дозволити користувацькі QML-віджети"** in **Settings → Віджети**. Custom widgets work identically on **KDE Plasma 6** and standalone **`rwall-daemon`** (Hyprland, Sway, Niri, i3, GNOME, etc.).

> **Security note:** QML scripts can run JavaScript and Qt Quick modules. Custom widgets are **disabled by default** — only enable scripts you wrote yourself or trust.

### Minimal Example

```qml
// @name My Mini Bass Pill
// @description Minimal audio-reactive pill widget
import QtQuick

Item {
    anchors.fill: parent
    property var rwall: null

    Rectangle {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: 24
        width: 220; height: 42; radius: 21
        color: Qt.rgba(0.06, 0.08, 0.14, 0.6)
        scale: 1.0 + (rwall ? Math.min(0.06, rwall.audioKick * 0.04) : 0)

        Text {
            anchors.centerIn: parent
            color: rwall ? rwall.accentColor : "#59D9FF"
            text: (rwall && rwall.mprisTitle) ? rwall.mprisTitle : "RWall Script"
        }
    }
}
```

### The `rwall` API Object

Declare `property var rwall: null` on the root `Item` of your widget to receive live reactive bindings:

| Property | Type | Description |
|---|---|---|
| `rwall.audioBass` | `real` | Smoothed bass level (`0..1`) |
| `rwall.audioKick` | `real` | Beat onset impulse (`0..1.5`) |
| `rwall.audioBands` | `list<real>` | 16-element live FFT spectrum (`0..1`), notifies `onAudioBandsChanged` |
| `rwall.accentColor` | `color` | Primary accent color from wallpaper / album art |
| `rwall.accentColor2` | `color` | Secondary accent color |
| `rwall.mouseX` / `rwall.mouseY` | `real` | Normalized cursor position (`0..1`) |
| `rwall.mprisPlaying` | `bool` | Whether a media player is currently playing |
| `rwall.mprisTitle` / `rwall.mprisArtist` / `rwall.mprisArtUrl` | `string` | Current MPRIS track metadata & cover art URL |
| `rwall.weather` | `RWallWeather` | Live Open-Meteo weather object (`valid`, `temperatureC`, `windKmh`, `humidity`, `isDay`, `conditionText`) |
| `rwall.outputName` | `string` | Active monitor name (e.g. `DP-1`, `eDP-1`) |
| `rwall.paused` | `bool` | `true` when RWall is auto-paused (fullscreen/game/lockscreen) — stop your timers when `true`! |
| `rwall.width` / `rwall.height` | `real` | Wallpaper surface dimensions in pixels |

You can also `import org.rwall 1.0` inside custom widgets to instantiate RWall's native lightweight C++ telemetry providers (`RWallSystemStats`, `RWallNetworkStats`, `RWallDevicesStats`, `RWallWeather`).

---

## 3. Sharing Scripts with the Community

- Share a single `.glsl` shader or `.qml` widget file — anyone just drops it into `~/.config/rwall/shaders/` or `~/.config/rwall/widgets/` and picks it in Settings!
- Or bundle your wallpaper + shader + full configuration into a portable **`.rwall` Theme Pack** via **Settings → Профілі та теми → Експортувати .rwall**.
