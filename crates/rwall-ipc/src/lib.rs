use serde::{Deserialize, Serialize};
use std::path::PathBuf;

/// Bitmask flags for GPU post-processing effects (can be freely combined).
pub mod effects {
    pub const NONE: u32 = 0;
    pub const BW: u32 = 1 << 0;
    pub const GLITCH: u32 = 1 << 1;
    pub const FILM: u32 = 1 << 2;
    pub const STEREO: u32 = 1 << 3;
    pub const CRT: u32 = 1 << 4;
    pub const BLOOM: u32 = 1 << 5;
    pub const PIXEL: u32 = 1 << 6;
    pub const SEPIA: u32 = 1 << 7;
    pub const NEON: u32 = 1 << 8;
    pub const VAPORWAVE: u32 = 1 << 9;
    pub const RAIN: u32 = 1 << 10;
    pub const MATRIX: u32 = 1 << 11;
    pub const THERMAL: u32 = 1 << 12;
    pub const RIPPLE: u32 = 1 << 13;
    pub const VISUALIZER: u32 = 1 << 14;
    pub const CIRCLE: u32 = 1 << 15;
    pub const GLINTS: u32 = 1 << 16;

    /// Bitmask of all non-visualizer visual GPU effects (bits 0..13 + bit 16).
    pub const VISUAL_MASK: u32 = 0x13FFF;

    /// Effects that require continuous time-driven GPU animation.
    pub const ANIMATED_MASK: u32 =
        GLITCH | FILM | RAIN | MATRIX | RIPPLE | VISUALIZER | CIRCLE | GLINTS;

    pub fn is_animated(mask: u32) -> bool {
        (mask & ANIMATED_MASK) != 0
    }

    /// Parses comma- or plus-separated effect names and built-in presets.
    pub fn parse_spec(spec: &str) -> Result<u32, String> {
        let trimmed = spec.trim();
        if trimmed.is_empty() {
            return Ok(NONE);
        }

        let mut mask = 0u32;
        for token in trimmed.split([',', '+']) {
            let t = token.trim().to_ascii_lowercase();
            if t.is_empty() {
                continue;
            }
            match t.as_str() {
                "none" | "off" | "clear" => return Ok(NONE),
                "bw" | "mono" | "grayscale" | "greyscale" => mask |= BW,
                "glitch" | "digital" => mask |= GLITCH,
                "film" | "grain" | "analog" => mask |= FILM,
                "stereo" | "3d" | "anaglyph" => mask |= STEREO,
                "crt" | "tv" => mask |= CRT,
                "bloom" | "glow" => mask |= BLOOM,
                "pixel" | "pixelate" | "8bit" => mask |= PIXEL,
                "sepia" | "vintage" => mask |= SEPIA,
                "neon" | "edges" | "outline" => mask |= NEON,
                "vaporwave" | "synthwave" | "vapor" => mask |= VAPORWAVE,
                "rain" | "drops" => mask |= RAIN,
                "matrix" | "code" => mask |= MATRIX,
                "thermal" | "heat" | "infrared" => mask |= THERMAL,
                "ripple" | "water" | "wave" => mask |= RIPPLE,
                "visualizer" | "spectrum" | "bars" | "eq" | "equalizer" => mask |= VISUALIZER,
                "circle" | "ring" | "pulse" => mask |= CIRCLE,
                "glints" | "glint" | "flare" | "flares" | "lensflare" | "bokeh" => mask |= GLINTS,
                // Built-in presets (combinations)
                "noir" => mask |= BW | FILM,
                "vhs" => mask |= FILM | GLITCH | CRT,
                "3dglitch" | "cyber3d" | "stereo-glitch" => mask |= GLITCH | STEREO,
                "cyberpunk" => mask |= NEON | BLOOM | GLITCH,
                "retro" => mask |= CRT | PIXEL,
                "rainynight" => mask |= RAIN | BLOOM,
                "music" => mask |= VISUALIZER | CIRCLE | BLOOM,
                other => {
                    return Err(format!(
                        "unknown effect '{other}'\nAvailable: none, bw, glitch, film, stereo, crt, bloom, pixel, sepia, neon, vaporwave, rain, matrix, thermal, ripple, glints, eq (visualizer), circle\nPresets: noir, vhs, 3dglitch, cyberpunk, retro, rainynight, music (combine with '+' or ',')"
                    ));
                }
            }
        }
        Ok(mask)
    }

    pub fn format_mask(mask: u32) -> String {
        if mask == NONE {
            return "none".to_string();
        }
        let entries: &[(u32, &str)] = &[
            (BW, "bw"),
            (GLITCH, "glitch"),
            (FILM, "film"),
            (STEREO, "stereo"),
            (CRT, "crt"),
            (BLOOM, "bloom"),
            (PIXEL, "pixel"),
            (SEPIA, "sepia"),
            (NEON, "neon"),
            (VAPORWAVE, "vaporwave"),
            (RAIN, "rain"),
            (MATRIX, "matrix"),
            (THERMAL, "thermal"),
            (RIPPLE, "ripple"),
            (VISUALIZER, "eq"),
            (CIRCLE, "circle"),
            (GLINTS, "glints"),
        ];
        let parts: Vec<&str> = entries
            .iter()
            .filter_map(|&(bit, name)| ((mask & bit) != 0).then_some(name))
            .collect();
        parts.join("+")
    }
}

/// Returns the effective UID of the current process on Unix without external crates.
#[cfg(unix)]
pub fn current_uid() -> u32 {
    use std::os::unix::fs::MetadataExt;
    std::fs::metadata("/proc/self")
        .map(|m| m.uid())
        .unwrap_or(0)
}

/// Returns the default Unix domain socket path for `rwall`.
/// When `XDG_RUNTIME_DIR` is unavailable, isolates the socket inside a per-UID
/// `0700` directory (`/tmp/rwall-<uid>/rwall.sock`) instead of shared `/tmp/`.
pub fn socket_path() -> PathBuf {
    if let Ok(runtime_dir) = std::env::var("XDG_RUNTIME_DIR")
        && !runtime_dir.is_empty()
    {
        return PathBuf::from(runtime_dir).join("rwall.sock");
    }
    #[cfg(unix)]
    {
        PathBuf::from(format!("/tmp/rwall-{}", current_uid())).join("rwall.sock")
    }
    #[cfg(not(unix))]
    {
        PathBuf::from("/tmp/rwall.sock")
    }
}

/// Returns the user config directory (`~/.config/rwall`).
pub fn config_dir() -> PathBuf {
    if let Ok(cfg) = std::env::var("XDG_CONFIG_HOME")
        && !cfg.is_empty()
    {
        return PathBuf::from(cfg).join("rwall");
    }
    if let Ok(home) = std::env::var("HOME")
        && !home.is_empty()
    {
        return PathBuf::from(home).join(".config").join("rwall");
    }
    PathBuf::from("/tmp/rwall-config")
}

/// Returns the saved profiles file path (`~/.config/rwall/profiles.json`).
pub fn profiles_path() -> PathBuf {
    config_dir().join("profiles.json")
}

/// Returns the user custom shaders directory (`~/.config/rwall/shaders`).
pub fn shaders_dir() -> PathBuf {
    config_dir().join("shaders")
}

/// Returns the persistent state file path (`~/.cache/rwall/state.json`).
pub fn state_path() -> PathBuf {
    if let Ok(cache_dir) = std::env::var("XDG_CACHE_HOME")
        && !cache_dir.is_empty()
    {
        return PathBuf::from(cache_dir).join("rwall").join("state.json");
    }
    if let Ok(home) = std::env::var("HOME")
        && !home.is_empty()
    {
        return PathBuf::from(home)
            .join(".cache")
            .join("rwall")
            .join("state.json");
    }
    PathBuf::from("/tmp/rwall-state.json")
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum TransitionKind {
    None = 0,
    #[default]
    Fade = 1,
    Wipe = 2,
    Grow = 3,
    Wave = 4,
    Pixelate = 5,
}

impl TransitionKind {
    pub fn as_u32(self) -> u32 {
        self as u32
    }

    pub fn from_str_name(s: &str) -> Option<Self> {
        match s.to_ascii_lowercase().as_str() {
            "none" | "simple" => Some(Self::None),
            "fade" => Some(Self::Fade),
            "wipe" => Some(Self::Wipe),
            "grow" | "outer" => Some(Self::Grow),
            "wave" => Some(Self::Wave),
            "pixelate" | "pixel" => Some(Self::Pixelate),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum FitMode {
    #[default]
    Cover = 0,
    Contain = 1,
    Stretch = 2,
    Center = 3,
}

impl FitMode {
    pub fn as_u32(self) -> u32 {
        self as u32
    }

    pub fn from_str_name(s: &str) -> Option<Self> {
        match s.to_ascii_lowercase().as_str() {
            "cover" | "crop" | "fill" => Some(Self::Cover),
            "contain" | "fit" => Some(Self::Contain),
            "stretch" => Some(Self::Stretch),
            "center" | "no" => Some(Self::Center),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum BlendMode {
    #[default]
    Screen = 0,
    Add = 1,
    Alpha = 2,
    Multiply = 3,
    Overlay = 4,
}

impl BlendMode {
    pub fn as_u32(self) -> u32 {
        self as u32
    }

    pub fn from_u32(v: u32) -> Self {
        match v {
            0 => Self::Screen,
            1 => Self::Add,
            2 => Self::Alpha,
            3 => Self::Multiply,
            4 => Self::Overlay,
            _ => Self::Screen,
        }
    }

    pub fn from_str_name(s: &str) -> Option<Self> {
        match s.to_ascii_lowercase().as_str() {
            "screen" => Some(Self::Screen),
            "add" | "lighten" | "glow" => Some(Self::Add),
            "alpha" | "normal" => Some(Self::Alpha),
            "multiply" | "mult" => Some(Self::Multiply),
            "overlay" => Some(Self::Overlay),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum VizColorMode {
    #[default]
    White = 0,
    Auto = 1,
    Custom = 2,
    Rainbow = 3,
}

impl VizColorMode {
    pub fn as_u32(self) -> u32 {
        self as u32
    }

    pub fn from_u32(v: u32) -> Self {
        match v {
            0 => Self::White,
            1 => Self::Auto,
            2 => Self::Custom,
            3 => Self::Rainbow,
            _ => Self::White,
        }
    }

    pub fn from_str_name(s: &str) -> Option<Self> {
        match s.to_ascii_lowercase().as_str() {
            "white" | "default" => Some(Self::White),
            "auto" | "wallpaper" | "palette" => Some(Self::Auto),
            "custom" | "hex" => Some(Self::Custom),
            "rainbow" | "rgb" | "spectrum" => Some(Self::Rainbow),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "cmd", rename_all = "snake_case")]
pub enum Request {
    SetWallpaper {
        path: String,
        #[serde(default)]
        output: Option<String>,
        #[serde(default)]
        transition: TransitionKind,
        #[serde(default = "default_duration")]
        duration_sec: f32,
        #[serde(default = "default_angle")]
        angle_deg: f32,
        #[serde(default)]
        fit: FitMode,
        #[serde(default = "default_speed")]
        speed: f32,
    },
    SetSpeed {
        speed: f32,
        #[serde(default)]
        output: Option<String>,
    },
    SetAudio {
        #[serde(default)]
        enabled: Option<bool>,
        #[serde(default)]
        sensitivity: Option<f32>,
        #[serde(default)]
        eq_opacity: Option<f32>,
        #[serde(default)]
        circle_opacity: Option<f32>,
        #[serde(default)]
        apply_effects: Option<bool>,
        #[serde(default)]
        fx_audio_mask: Option<u32>,
        #[serde(default)]
        fx_audio_strength: Option<f32>,
        #[serde(default)]
        alsa_mode: Option<bool>,
        #[serde(default)]
        alsa_device: Option<String>,
    },
    SetVizStyle {
        #[serde(default)]
        color_mode: Option<VizColorMode>,
        #[serde(default)]
        custom_color: Option<[f32; 3]>,
        #[serde(default)]
        circle_x: Option<f32>,
        #[serde(default)]
        circle_y: Option<f32>,
        #[serde(default)]
        circle_scale: Option<f32>,
        #[serde(default)]
        eq_scale: Option<f32>,
        #[serde(default)]
        circle_style: Option<u32>,
        #[serde(default)]
        eq_style: Option<u32>,
        #[serde(default)]
        eq_offset_y: Option<f32>,
        #[serde(default)]
        eq_mirror: Option<bool>,
        #[serde(default)]
        eq_color_mode: Option<VizColorMode>,
        #[serde(default)]
        eq_custom_color: Option<[f32; 3]>,
    },
    SetPaletteSync {
        enabled: bool,
    },
    SaveProfile {
        name: String,
        #[serde(default)]
        output: Option<String>,
    },
    LoadProfile {
        name: String,
        #[serde(default)]
        output: Option<String>,
    },
    DeleteProfile {
        name: String,
    },
    ListProfiles,
    SetDayNight {
        enabled: bool,
        #[serde(default)]
        morning: Option<String>,
        #[serde(default)]
        day: Option<String>,
        #[serde(default)]
        evening: Option<String>,
        #[serde(default)]
        night: Option<String>,
    },
    ExportPack {
        path: String,
        #[serde(default)]
        name: Option<String>,
        #[serde(default)]
        output: Option<String>,
    },
    ImportPack {
        path: String,
        #[serde(default)]
        output: Option<String>,
    },
    SetEffect {
        #[serde(default)]
        output: Option<String>,
        effects: u32,
        #[serde(default = "default_intensity")]
        intensity: f32,
    },
    SetOverlay {
        path: String,
        #[serde(default)]
        blend: BlendMode,
        #[serde(default = "default_overlay_opacity")]
        opacity: f32,
        #[serde(default)]
        fit: FitMode,
        #[serde(default)]
        output: Option<String>,
    },
    ClearOverlay {
        #[serde(default)]
        output: Option<String>,
    },
    SetPlaylist {
        dir: String,
        #[serde(default = "default_interval")]
        interval_sec: u64,
        #[serde(default)]
        shuffle: bool,
        #[serde(default)]
        transition: TransitionKind,
        #[serde(default = "default_duration")]
        duration_sec: f32,
        #[serde(default = "default_angle")]
        angle_deg: f32,
        #[serde(default)]
        fit: FitMode,
        #[serde(default)]
        output: Option<String>,
    },
    StopPlaylist,
    Next,
    Prev,
    Pause {
        #[serde(default)]
        reason: Option<String>,
    },
    Resume {
        #[serde(default)]
        reason: Option<String>,
    },
    Status,
    Clear {
        #[serde(default)]
        output: Option<String>,
        #[serde(default)]
        color: Option<[u8; 4]>,
    },
}

fn default_duration() -> f32 {
    0.7
}

fn default_angle() -> f32 {
    30.0
}

fn default_intensity() -> f32 {
    0.75
}

fn default_interval() -> u64 {
    600
}

fn default_speed() -> f32 {
    1.0
}

fn default_sensitivity() -> f32 {
    1.0
}

fn default_overlay_opacity() -> f32 {
    0.85
}

fn default_circle_opacity() -> f32 {
    0.90
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PlaylistStatus {
    pub dir: String,
    pub count: usize,
    pub index: usize,
    pub interval_sec: u64,
    pub shuffle: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OutputStatus {
    pub view_id: u64,
    pub output: String,
    pub path: Option<String>,
    #[serde(default)]
    pub media_kind: String,
    pub width: u32,
    pub height: u32,
    pub fit: FitMode,
    #[serde(default)]
    pub effects: u32,
    #[serde(default = "default_intensity")]
    pub effect_intensity: f32,
    #[serde(default = "default_speed")]
    pub speed: f32,
    #[serde(default)]
    pub overlay_path: Option<String>,
    #[serde(default)]
    pub overlay_blend: BlendMode,
    #[serde(default = "default_overlay_opacity")]
    pub overlay_opacity: f32,
    #[serde(default)]
    pub accent_hex: String,
    pub generation: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "status", rename_all = "snake_case")]
pub enum Response {
    Ok {
        #[serde(default)]
        message: String,
    },
    Status {
        paused: bool,
        pause_reasons: Vec<String>,
        #[serde(default)]
        audio_reactive: bool,
        #[serde(default = "default_sensitivity")]
        audio_sensitivity: f32,
        #[serde(default = "default_overlay_opacity")]
        eq_opacity: f32,
        #[serde(default = "default_circle_opacity")]
        circle_opacity: f32,
        #[serde(default)]
        viz_apply_effects: bool,
        #[serde(default)]
        viz_color_mode: VizColorMode,
        #[serde(default)]
        palette_sync_plasma: bool,
        #[serde(default)]
        playlist: Option<PlaylistStatus>,
        outputs: Vec<OutputStatus>,
    },
    Error {
        message: String,
    },
}
