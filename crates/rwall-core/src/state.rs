use rwall_ipc::{BlendMode, FitMode, TransitionKind, VizColorMode, state_path};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::fs;
use std::path::PathBuf;

fn default_effect_intensity() -> f32 {
    0.75
}

fn default_transition_duration() -> f32 {
    0.7
}

fn default_transition_angle() -> f32 {
    30.0
}

fn default_speed() -> f32 {
    1.0
}

fn default_audio_sensitivity() -> f32 {
    1.0
}

fn default_overlay_opacity() -> f32 {
    0.85
}

fn default_circle_opacity() -> f32 {
    0.90
}

fn default_center() -> f32 {
    0.5
}

fn default_scale() -> f32 {
    1.0
}

fn default_custom_color() -> [f32; 3] {
    [0.35, 0.85, 1.0]
}

fn default_fx_audio_mask() -> u32 {
    0x13FFF // all 15 visual effects enabled for audio reactivity by default
}

fn default_fx_audio_strength() -> f32 {
    0.85
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SavedPlaylist {
    pub dir: String,
    pub interval_sec: u64,
    #[serde(default)]
    pub shuffle: bool,
    #[serde(default)]
    pub transition: TransitionKind,
    #[serde(default = "default_transition_duration")]
    pub duration_sec: f32,
    #[serde(default = "default_transition_angle")]
    pub angle_deg: f32,
    #[serde(default)]
    pub fit: FitMode,
    #[serde(default)]
    pub output: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SavedOutput {
    pub path: String,
    #[serde(default)]
    pub fit: FitMode,
    #[serde(default)]
    pub effects: u32,
    #[serde(default = "default_effect_intensity")]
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
    pub overlay_fit: FitMode,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PersistentState {
    #[serde(default)]
    pub default_wallpaper: Option<SavedOutput>,
    #[serde(default)]
    pub outputs: BTreeMap<String, SavedOutput>,
    #[serde(default)]
    pub playlist: Option<SavedPlaylist>,
    #[serde(default)]
    pub audio_reactive: bool,
    #[serde(default = "default_audio_sensitivity")]
    pub audio_sensitivity: f32,
    #[serde(default = "default_overlay_opacity")]
    pub eq_opacity: f32,
    #[serde(default = "default_circle_opacity")]
    pub circle_opacity: f32,
    #[serde(default)]
    pub viz_apply_effects: bool,
    #[serde(default)]
    pub viz_color_mode: VizColorMode,
    #[serde(default = "default_custom_color")]
    pub viz_custom_color: [f32; 3],
    #[serde(default = "default_center")]
    pub circle_x: f32,
    #[serde(default = "default_center")]
    pub circle_y: f32,
    #[serde(default = "default_scale")]
    pub circle_scale: f32,
    #[serde(default = "default_scale")]
    pub eq_scale: f32,
    #[serde(default)]
    pub circle_style: u32,
    #[serde(default)]
    pub eq_style: u32,
    #[serde(default)]
    pub eq_offset_y: f32,
    #[serde(default)]
    pub eq_mirror: bool,
    #[serde(default)]
    pub eq_color_mode: VizColorMode,
    #[serde(default = "default_custom_color")]
    pub eq_custom_color: [f32; 3],
    #[serde(default)]
    pub palette_sync_plasma: bool,
    #[serde(default = "default_fx_audio_mask")]
    pub fx_audio_mask: u32,
    #[serde(default = "default_fx_audio_strength")]
    pub fx_audio_strength: f32,
    #[serde(default)]
    pub audio_alsa_mode: bool,
    #[serde(default)]
    pub audio_alsa_device: String,
}

impl Default for PersistentState {
    fn default() -> Self {
        Self {
            default_wallpaper: None,
            outputs: BTreeMap::new(),
            playlist: None,
            audio_reactive: false,
            audio_sensitivity: default_audio_sensitivity(),
            eq_opacity: default_overlay_opacity(),
            circle_opacity: default_circle_opacity(),
            viz_apply_effects: false,
            viz_color_mode: VizColorMode::White,
            viz_custom_color: default_custom_color(),
            circle_x: default_center(),
            circle_y: default_center(),
            circle_scale: default_scale(),
            eq_scale: default_scale(),
            circle_style: 0,
            eq_style: 0,
            eq_offset_y: 0.0,
            eq_mirror: false,
            eq_color_mode: VizColorMode::White,
            eq_custom_color: default_custom_color(),
            palette_sync_plasma: false,
            fx_audio_mask: default_fx_audio_mask(),
            fx_audio_strength: default_fx_audio_strength(),
            audio_alsa_mode: false,
            audio_alsa_device: String::new(),
        }
    }
}

impl PersistentState {
    pub fn load() -> Self {
        let path = state_path();
        let Ok(raw) = fs::read_to_string(&path) else {
            return Self::default();
        };
        serde_json::from_str(&raw).unwrap_or_default()
    }

    pub fn save(&self) {
        let path: PathBuf = state_path();
        if let Some(parent) = path.parent() {
            let _ = fs::create_dir_all(parent);
        }
        if let Ok(json) = serde_json::to_string_pretty(self) {
            let tmp = path.with_extension("json.tmp");
            if fs::write(&tmp, json).is_ok() {
                let _ = fs::rename(&tmp, &path);
            }
        }
    }

    pub fn lookup(&self, output: &str) -> Option<&SavedOutput> {
        self.outputs
            .get(output)
            .or(self.default_wallpaper.as_ref())
    }
}
