use rwall_ipc::{BlendMode, FitMode, VizColorMode, profiles_path};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::fs;
use std::process::{Command, Stdio};

fn default_intensity() -> f32 {
    0.75
}
fn default_speed() -> f32 {
    1.0
}
fn default_opacity() -> f32 {
    0.85
}
fn default_circle_opacity() -> f32 {
    0.90
}
fn default_sensitivity() -> f32 {
    1.0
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

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SavedProfile {
    pub path: Option<String>,
    #[serde(default)]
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
    #[serde(default = "default_opacity")]
    pub overlay_opacity: f32,
    #[serde(default)]
    pub overlay_fit: FitMode,
    #[serde(default)]
    pub audio_reactive: bool,
    #[serde(default = "default_sensitivity")]
    pub audio_sensitivity: f32,
    #[serde(default = "default_opacity")]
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
    pub ui_config: serde_json::Value,
}

fn default_morning_hour() -> u32 {
    6
}
fn default_day_hour() -> u32 {
    12
}
fn default_evening_hour() -> u32 {
    18
}
fn default_night_hour() -> u32 {
    22
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DayNightSchedule {
    #[serde(default)]
    pub enabled: bool,
    /// Morning start hour (0..=23, default 6)
    #[serde(default = "default_morning_hour")]
    pub morning_hour: u32,
    /// Day start hour (0..=23, default 12)
    #[serde(default = "default_day_hour")]
    pub day_hour: u32,
    /// Evening start hour (0..=23, default 18)
    #[serde(default = "default_evening_hour")]
    pub evening_hour: u32,
    /// Night start hour (0..=23, default 22)
    #[serde(default = "default_night_hour")]
    pub night_hour: u32,
    #[serde(default)]
    pub morning: Option<String>,
    #[serde(default)]
    pub day: Option<String>,
    #[serde(default)]
    pub evening: Option<String>,
    #[serde(default)]
    pub night: Option<String>,
}

impl Default for DayNightSchedule {
    fn default() -> Self {
        Self {
            enabled: false,
            morning_hour: 6,
            day_hour: 12,
            evening_hour: 18,
            night_hour: 22,
            morning: None,
            day: None,
            evening: None,
            night: None,
        }
    }
}

impl DayNightSchedule {
    pub fn slot_for_hour(&self, hour: u32) -> Option<&str> {
        let h = hour % 24;
        let mut slots: Vec<(u32, Option<&str>)> = vec![
            (self.morning_hour % 24, self.morning.as_deref()),
            (self.day_hour % 24, self.day.as_deref()),
            (self.evening_hour % 24, self.evening.as_deref()),
            (self.night_hour % 24, self.night.as_deref()),
        ];
        slots.sort_by_key(|(start, _)| *start);
        // Active slot is the latest one with start_hour <= h, wrapping around midnight.
        let mut chosen = slots.last().and_then(|(_, n)| *n);
        for (start, name) in &slots {
            if *start <= h {
                chosen = *name;
            }
        }
        chosen.filter(|s| !s.trim().is_empty())
    }
}

#[derive(Debug, Default, Clone, Serialize, Deserialize)]
pub struct ProfilesStore {
    #[serde(default)]
    pub profiles: BTreeMap<String, SavedProfile>,
    #[serde(default)]
    pub day_night: DayNightSchedule,
}

impl ProfilesStore {
    pub fn load() -> Self {
        let path = profiles_path();
        let Ok(raw) = fs::read_to_string(&path) else {
            return Self::default();
        };
        serde_json::from_str(&raw).unwrap_or_default()
    }

    pub fn save(&self) {
        let path = profiles_path();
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
}

/// Returns the current local wall-clock hour (0..=23) respecting system timezone and DST.
pub fn current_local_hour() -> Option<u32> {
    let out = Command::new("date")
        .arg("+%H")
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let s = String::from_utf8_lossy(&out.stdout);
    s.trim().parse::<u32>().ok().filter(|&h| h < 24)
}
