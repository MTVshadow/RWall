use crate::audio::{AudioState, spawn_audio_worker};
use crate::decoder::{AnimFormat, AnimFrameStream, FrameBuffer, OpenedMedia, open_media};
use crate::palette::{extract_palette, rgb_to_hex, sync_plasma_accent_color};
use crate::playlist::{scan_media_dir, shuffle_paths};
use crate::profiles::{ProfilesStore, SavedProfile, current_local_hour};
use crate::state::{PersistentState, SavedOutput, SavedPlaylist};
use crate::video::{VideoDecoder, VideoStep};
use rwall_ipc::{
    BlendMode, FitMode, OutputStatus, PlaylistStatus, Request, Response, TransitionKind,
    VizColorMode, effects, socket_path,
};
use std::collections::{BTreeSet, HashMap};
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Arc, Condvar, Mutex, OnceLock};
use std::thread;
use std::time::{Duration, Instant};

pub type NotifyCallback = extern "C" fn(user_data: *mut std::ffi::c_void);
pub type DropCallback = extern "C" fn(user_data: *mut std::ffi::c_void);

struct CallbackInner {
    cb: NotifyCallback,
    drop_cb: Option<DropCallback>,
    user_data: usize,
}

impl Drop for CallbackInner {
    fn drop(&mut self) {
        if let Some(drop_cb) = self.drop_cb {
            drop_cb(self.user_data as *mut std::ffi::c_void);
        }
    }
}

#[derive(Clone)]
struct CallbackHandle(Arc<CallbackInner>);

impl CallbackHandle {
    fn new(
        cb: NotifyCallback,
        drop_cb: Option<DropCallback>,
        user_data: *mut std::ffi::c_void,
    ) -> Self {
        Self(Arc::new(CallbackInner {
            cb,
            drop_cb,
            user_data: user_data as usize,
        }))
    }

    fn invoke(&self) {
        (self.0.cb)(self.0.user_data as *mut std::ffi::c_void);
    }
}

#[derive(Debug, Clone, Copy)]
pub struct TransitionSpec {
    pub kind: TransitionKind,
    pub duration_sec: f32,
    pub angle_rad: f32,
}

impl Default for TransitionSpec {
    fn default() -> Self {
        Self {
            kind: TransitionKind::Fade,
            duration_sec: 0.7,
            angle_rad: 30.0_f32.to_radians(),
        }
    }
}

struct AnimControl {
    stop: AtomicBool,
    wake_lock: Mutex<()>,
    wake_cv: Condvar,
}

impl AnimControl {
    fn new() -> Arc<Self> {
        Arc::new(Self {
            stop: AtomicBool::new(false),
            wake_lock: Mutex::new(()),
            wake_cv: Condvar::new(),
        })
    }

    fn signal_stop(&self) {
        self.stop.store(true, Ordering::Release);
        let _g = self.wake_lock.lock().unwrap();
        self.wake_cv.notify_all();
    }

    fn wake(&self) {
        let _g = self.wake_lock.lock().unwrap();
        self.wake_cv.notify_all();
    }

    fn is_stopped(&self) -> bool {
        self.stop.load(Ordering::Acquire)
    }

    fn wait_timeout(&self, dur: Duration) {
        if dur.is_zero() || self.is_stopped() {
            return;
        }
        let guard = self.wake_lock.lock().unwrap();
        if !self.is_stopped() {
            let _ = self.wake_cv.wait_timeout(guard, dur);
        }
    }
}

struct ViewState {
    output_name: String,
    callback: Option<CallbackHandle>,
    path: Option<String>,
    media_kind: String,
    frame: Option<Arc<FrameBuffer>>,
    fit: FitMode,
    effects: u32,
    effect_intensity: f32,
    speed: f32,
    fps_limit: u32,
    transition: TransitionSpec,
    media_id: u64,
    generation: u64,
    is_animated: bool,
    accent1: [f32; 3],
    accent2: [f32; 3],
    eq_opacity: f32,
    circle_opacity: f32,
    viz_apply_effects: bool,
    viz_color_mode: u32,
    viz_custom_color: [f32; 3],
    circle_x: f32,
    circle_y: f32,
    circle_scale: f32,
    eq_scale: f32,
    circle_style: u32,
    eq_style: u32,
    eq_offset_y: f32,
    eq_mirror: bool,
    eq_color_mode: u32,
    eq_custom_color: [f32; 3],
    audio_reactive: bool,
    audio_sensitivity: f32,
    fx_audio_mask: u32,
    fx_audio_strength: f32,
    palette_sync_plasma: bool,
    pause_on_gamemode: bool,
    pause_on_lockscreen: bool,
    pause_on_battery: bool,
    overlay_path: Option<String>,
    overlay_frame: Option<Arc<FrameBuffer>>,
    overlay_fit: FitMode,
    overlay_blend: BlendMode,
    overlay_opacity: f32,
    overlay_media_id: u64,
    overlay_gen: u64,
    overlay_is_animated: bool,
}

impl ViewState {
    fn is_paused_for(&self, reasons: &BTreeSet<String>) -> bool {
        for r in reasons {
            if r == "gamemode" {
                if self.pause_on_gamemode {
                    return true;
                }
            } else if r == "screensaver" {
                if self.pause_on_lockscreen {
                    return true;
                }
            } else if r == "battery" {
                if self.pause_on_battery {
                    return true;
                }
            } else if let Some(out) = r.strip_prefix("fullscreen:") {
                if self.output_name.eq_ignore_ascii_case(out) {
                    return true;
                }
            } else if let Some(out) = r.strip_prefix("maximized:") {
                if self.output_name.eq_ignore_ascii_case(out) {
                    return true;
                }
            } else {
                // Global reasons like "manual"
                return true;
            }
        }
        false
    }
}

/// Snapshot of the active overlay layer handed across FFI to the GPU renderer.
pub struct OverlaySnapshot {
    pub frame: Arc<FrameBuffer>,
    pub generation: u64,
    pub fit: FitMode,
    pub blend: BlendMode,
    pub opacity: f32,
}

/// Snapshot handed across FFI to the GPU renderer.
pub struct FrameSnapshot {
    pub frame: Arc<FrameBuffer>,
    pub media_id: u64,
    pub generation: u64,
    pub fit: FitMode,
    pub effects: u32,
    pub effect_intensity: f32,
    pub audio_bands: [f32; 16],
    pub audio_peaks: [f32; 16],
    pub audio_presence: f32,
    pub audio_enabled: bool,
    pub fx_audio_mask: u32,
    pub fx_audio_strength: f32,
    pub eq_opacity: f32,
    pub circle_opacity: f32,
    pub viz_apply_effects: bool,
    pub viz_color_mode: u32,
    pub viz_custom_color: [f32; 3],
    pub circle_x: f32,
    pub circle_y: f32,
    pub circle_scale: f32,
    pub eq_scale: f32,
    pub circle_style: u32,
    pub eq_style: u32,
    pub eq_offset_y: f32,
    pub eq_mirror: bool,
    pub eq_color_mode: u32,
    pub eq_custom_color: [f32; 3],
    pub accent1: [f32; 3],
    pub accent2: [f32; 3],
    pub transition: TransitionSpec,
    pub paused: bool,
    pub is_animated: bool,
}

struct DecodeJob {
    seq: u64,
    target_view_id: Option<u64>,
    target_output: Option<String>,
    path: PathBuf,
    transition: TransitionSpec,
    fit: FitMode,
    is_overlay: bool,
    overlay_blend: BlendMode,
    overlay_opacity: f32,
    persist: bool,
}

struct JobQueue {
    pending: Vec<DecodeJob>,
}

struct PlaylistRuntime {
    dir: String,
    items: Vec<PathBuf>,
    index: usize,
    interval_sec: u64,
    shuffle: bool,
    transition: TransitionSpec,
    fit: FitMode,
    output: Option<String>,
    ctrl: Arc<AnimControl>,
}

struct InnerState {
    views: HashMap<u64, ViewState>,
    animations: HashMap<u64, Arc<AnimControl>>,
    pause_reasons: BTreeSet<String>,
    persistent: PersistentState,
    profiles: ProfilesStore,
    last_day_night_profile: Option<String>,
    playlists: HashMap<String, PlaylistRuntime>,
    playlist_restored: bool,
}

impl InnerState {
    /// Stops any animation threads that are no longer referenced by any view (main or overlay).
    fn reap_orphan_animations(&mut self) {
        let mut active_media = BTreeSet::new();
        for v in self.views.values() {
            if v.is_animated {
                active_media.insert(v.media_id);
            }
            if v.overlay_is_animated {
                active_media.insert(v.overlay_media_id);
            }
        }

        self.animations.retain(|media_id, ctrl| {
            if active_media.contains(media_id) {
                true
            } else {
                ctrl.signal_stop();
                false
            }
        });
    }
}

pub struct Engine {
    next_view_id: AtomicU64,
    next_media_id: AtomicU64,
    next_gen: AtomicU64,
    next_job_seq: AtomicU64,
    audio: Arc<AudioState>,
    state: Mutex<InnerState>,
    pause_cv: Condvar,
    job_queue: Mutex<JobQueue>,
    job_cv: Condvar,
}

static GLOBAL_ENGINE: OnceLock<Arc<Engine>> = OnceLock::new();

impl Engine {
    pub fn global() -> Arc<Self> {
        GLOBAL_ENGINE
            .get_or_init(|| {
                let loaded = PersistentState::load();
                let profiles = ProfilesStore::load();
                let audio = AudioState::new();
                audio.set_viz_config(
                    loaded.eq_opacity,
                    loaded.circle_opacity,
                    loaded.viz_apply_effects,
                );
                audio.set_fx_audio_config(loaded.fx_audio_mask, loaded.fx_audio_strength);
                audio.set_viz_style(
                    loaded.viz_color_mode.as_u32(),
                    loaded.viz_custom_color,
                    loaded.circle_x,
                    loaded.circle_y,
                    loaded.circle_scale,
                    loaded.eq_scale,
                    loaded.circle_style,
                    loaded.eq_style,
                    loaded.eq_offset_y,
                    loaded.eq_mirror,
                    loaded.eq_color_mode.as_u32(),
                    loaded.eq_custom_color,
                );
                audio.set_backend(loaded.audio_alsa_mode, &loaded.audio_alsa_device);
                if loaded.audio_reactive {
                    audio.set_config(true, loaded.audio_sensitivity);
                }

                let engine = Arc::new(Self {
                    next_view_id: AtomicU64::new(1),
                    next_media_id: AtomicU64::new(1),
                    next_gen: AtomicU64::new(1),
                    next_job_seq: AtomicU64::new(1),
                    audio: Arc::clone(&audio),
                    state: Mutex::new(InnerState {
                        views: HashMap::new(),
                        animations: HashMap::new(),
                        pause_reasons: BTreeSet::new(),
                        persistent: loaded,
                        profiles,
                        last_day_night_profile: None,
                        playlists: HashMap::new(),
                        playlist_restored: false,
                    }),
                    pause_cv: Condvar::new(),
                    job_queue: Mutex::new(JobQueue {
                        pending: Vec::new(),
                    }),
                    job_cv: Condvar::new(),
                });

                let engine_for_audio = Arc::clone(&engine);
                spawn_audio_worker(audio, move || {
                    engine_for_audio.notify_audio_views();
                });

                Self::spawn_decoder_worker(Arc::clone(&engine));
                Self::spawn_ipc_server(Arc::clone(&engine));
                Self::spawn_day_night_worker(Arc::clone(&engine));
                engine
            })
            .clone()
    }

    /// Creates an isolated engine instance (used by unit tests without touching the global socket).
    pub fn new_isolated() -> Arc<Self> {
        let engine = Arc::new(Self {
            next_view_id: AtomicU64::new(1),
            next_media_id: AtomicU64::new(1),
            next_gen: AtomicU64::new(1),
            next_job_seq: AtomicU64::new(1),
            audio: AudioState::new(),
            state: Mutex::new(InnerState {
                views: HashMap::new(),
                animations: HashMap::new(),
                pause_reasons: BTreeSet::new(),
                persistent: PersistentState::default(),
                profiles: ProfilesStore::default(),
                last_day_night_profile: None,
                playlists: HashMap::new(),
                playlist_restored: true,
            }),
            pause_cv: Condvar::new(),
            job_queue: Mutex::new(JobQueue {
                pending: Vec::new(),
            }),
            job_cv: Condvar::new(),
        });
        Self::spawn_decoder_worker(Arc::clone(&engine));
        engine
    }

    pub fn register_view(
        &self,
        output_name: String,
        cb: Option<NotifyCallback>,
        drop_cb: Option<DropCallback>,
        user_data: *mut std::ffi::c_void,
    ) -> u64 {
        let view_id = self.next_view_id.fetch_add(1, Ordering::Relaxed);
        let handle = cb.map(|cb| CallbackHandle::new(cb, drop_cb, user_data));

        let (saved_to_restore, saved_playlist_to_restore) = {
            let mut inner = self.state.lock().unwrap();
            let saved = inner.persistent.lookup(&output_name).cloned();
            let pl = if !inner.playlist_restored {
                inner.playlist_restored = true;
                inner.persistent.playlist.clone()
            } else {
                None
            };
            let def_audio_reactive = inner.persistent.audio_reactive;
            let def_audio_sens = inner.persistent.audio_sensitivity.clamp(0.1, 4.0);
            let def_palette_sync = inner.persistent.palette_sync_plasma;
            inner.views.insert(
                view_id,
                ViewState {
                    output_name: output_name.clone(),
                    callback: handle,
                    path: None,
                    media_kind: "empty".to_string(),
                    frame: None,
                    fit: saved.as_ref().map(|s| s.fit).unwrap_or_default(),
                    effects: saved.as_ref().map(|s| s.effects).unwrap_or(0),
                    effect_intensity: saved.as_ref().map(|s| s.effect_intensity).unwrap_or(0.75),
                    speed: saved.as_ref().map(|s| s.speed).unwrap_or(1.0).clamp(0.1, 4.0),
                    fps_limit: 0,
                    transition: TransitionSpec {
                        kind: TransitionKind::None,
                        duration_sec: 0.0,
                        angle_rad: 0.0,
                    },
                    media_id: 0,
                    generation: 0,
                    is_animated: false,
                    accent1: [0.45, 0.85, 1.0],
                    accent2: [0.85, 0.55, 1.0],
                    eq_opacity: self.audio.eq_opacity(),
                    circle_opacity: self.audio.circle_opacity(),
                    viz_apply_effects: self.audio.viz_apply_effects(),
                    viz_color_mode: self.audio.viz_color_mode(),
                    viz_custom_color: self.audio.viz_custom_color(),
                    circle_x: self.audio.circle_x(),
                    circle_y: self.audio.circle_y(),
                    circle_scale: self.audio.circle_scale(),
                    eq_scale: self.audio.eq_scale(),
                    circle_style: self.audio.circle_style(),
                    eq_style: self.audio.eq_style(),
                    eq_offset_y: self.audio.eq_offset_y(),
                    eq_mirror: self.audio.eq_mirror(),
                    eq_color_mode: self.audio.eq_color_mode(),
                    eq_custom_color: self.audio.eq_custom_color(),
                    audio_reactive: def_audio_reactive,
                    audio_sensitivity: def_audio_sens,
                    fx_audio_mask: self.audio.fx_audio_mask(),
                    fx_audio_strength: self.audio.fx_audio_strength(),
                    palette_sync_plasma: def_palette_sync,
                    pause_on_gamemode: true,
                    pause_on_lockscreen: true,
                    pause_on_battery: false,
                    overlay_path: None,
                    overlay_frame: None,
                    overlay_fit: saved.as_ref().map(|s| s.overlay_fit).unwrap_or_default(),
                    overlay_blend: saved.as_ref().map(|s| s.overlay_blend).unwrap_or_default(),
                    overlay_opacity: saved.as_ref().map(|s| s.overlay_opacity).unwrap_or(0.85),
                    overlay_media_id: 0,
                    overlay_gen: 0,
                    overlay_is_animated: false,
                },
            );
            (saved, pl)
        };

        if let Some(saved) = saved_to_restore {
            let path = PathBuf::from(&saved.path);
            if path.is_file() {
                self.enqueue_decode(DecodeJob {
                    seq: self.next_job_seq.fetch_add(1, Ordering::Relaxed),
                    target_view_id: Some(view_id),
                    target_output: None,
                    path,
                    transition: TransitionSpec {
                        kind: TransitionKind::Fade,
                        duration_sec: 0.35,
                        angle_rad: 0.0,
                    },
                    fit: saved.fit,
                    is_overlay: false,
                    overlay_blend: BlendMode::Screen,
                    overlay_opacity: 0.85,
                    persist: false,
                });
            }
            if let Some(ov_str) = saved.overlay_path {
                let ov_path = PathBuf::from(&ov_str);
                if ov_path.is_file() {
                    self.enqueue_decode(DecodeJob {
                        seq: self.next_job_seq.fetch_add(1, Ordering::Relaxed),
                        target_view_id: Some(view_id),
                        target_output: None,
                        path: ov_path,
                        transition: TransitionSpec {
                            kind: TransitionKind::None,
                            duration_sec: 0.0,
                            angle_rad: 0.0,
                        },
                        fit: saved.overlay_fit,
                        is_overlay: true,
                        overlay_blend: saved.overlay_blend,
                        overlay_opacity: saved.overlay_opacity,
                        persist: false,
                    });
                }
            }
        }

        if let Some(pl) = saved_playlist_to_restore {
            let _ = self.start_playlist(
                PathBuf::from(pl.dir),
                pl.interval_sec,
                pl.shuffle,
                TransitionSpec {
                    kind: pl.transition,
                    duration_sec: pl.duration_sec,
                    angle_rad: pl.angle_deg.to_radians(),
                },
                pl.fit,
                pl.output,
                false,
                false,
            );
        }

        view_id
    }

    pub fn unregister_view(&self, view_id: u64) {
        {
            let mut inner = self.state.lock().unwrap();
            inner.views.remove(&view_id);
            inner.reap_orphan_animations();
            self.pause_cv.notify_all();
        }
        self.sync_audio_capture_state();
    }

    pub fn enqueue_set_wallpaper(
        &self,
        target_view_id: Option<u64>,
        target_output: Option<String>,
        path: PathBuf,
        transition: TransitionSpec,
        fit: FitMode,
        persist: bool,
    ) -> Result<(), String> {
        if !path.is_file() {
            return Err(format!("file not found: {}", path.display()));
        }
        let canonical = path.canonicalize().unwrap_or(path);
        self.enqueue_decode(DecodeJob {
            seq: self.next_job_seq.fetch_add(1, Ordering::Relaxed),
            target_view_id,
            target_output,
            path: canonical,
            transition,
            fit,
            is_overlay: false,
            overlay_blend: BlendMode::Screen,
            overlay_opacity: 0.85,
            persist,
        });
        Ok(())
    }

    #[allow(clippy::too_many_arguments)]
    pub fn enqueue_set_overlay(
        &self,
        target_view_id: Option<u64>,
        target_output: Option<String>,
        path: PathBuf,
        blend: BlendMode,
        opacity: f32,
        fit: FitMode,
        persist: bool,
    ) -> Result<(), String> {
        if !path.is_file() {
            return Err(format!("overlay file not found: {}", path.display()));
        }
        let canonical = path.canonicalize().unwrap_or(path);
        self.enqueue_decode(DecodeJob {
            seq: self.next_job_seq.fetch_add(1, Ordering::Relaxed),
            target_view_id,
            target_output,
            path: canonical,
            transition: TransitionSpec {
                kind: TransitionKind::None,
                duration_sec: 0.0,
                angle_rad: 0.0,
            },
            fit,
            is_overlay: true,
            overlay_blend: blend,
            overlay_opacity: opacity.clamp(0.0, 1.0),
            persist,
        });
        Ok(())
    }

    pub fn set_overlay_params(
        &self,
        target_view_id: Option<u64>,
        target_output: Option<String>,
        blend: BlendMode,
        opacity: f32,
    ) {
        let clamped = opacity.clamp(0.0, 1.0);
        let callbacks = {
            let mut inner = self.state.lock().unwrap();
            let mut cbs = Vec::new();
            for (&vid, view) in inner.views.iter_mut() {
                let matches = if let Some(target_vid) = target_view_id {
                    vid == target_vid
                } else if let Some(ref target_out) = target_output {
                    view.output_name.eq_ignore_ascii_case(target_out)
                } else {
                    true
                };
                if matches {
                    view.overlay_blend = blend;
                    view.overlay_opacity = clamped;
                    if let Some(cb) = &view.callback {
                        cbs.push(cb.clone());
                    }
                }
            }
            cbs
        };
        for cb in callbacks {
            cb.invoke();
        }
    }

    pub fn clear_overlay(
        &self,
        target_view_id: Option<u64>,
        target_output: Option<String>,
        persist: bool,
    ) {
        let (callbacks, state_to_save) = {
            let mut inner = self.state.lock().unwrap();
            let mut cbs = Vec::new();
            for (&vid, view) in inner.views.iter_mut() {
                let matches = if let Some(target_vid) = target_view_id {
                    vid == target_vid
                } else if let Some(ref target_out) = target_output {
                    view.output_name.eq_ignore_ascii_case(target_out)
                } else {
                    true
                };
                if matches {
                    view.overlay_path = None;
                    view.overlay_frame = None;
                    view.overlay_media_id = 0;
                    view.overlay_gen = 0;
                    view.overlay_is_animated = false;
                    if let Some(cb) = &view.callback {
                        cbs.push(cb.clone());
                    }
                }
            }
            inner.reap_orphan_animations();
            self.pause_cv.notify_all();

            let to_save = if persist {
                let mut dirty = false;
                if let Some(ref target_out) = target_output {
                    if let Some(entry) = inner.persistent.outputs.get_mut(target_out) {
                        entry.overlay_path = None;
                        dirty = true;
                    }
                } else if let Some(entry) = inner.persistent.default_wallpaper.as_mut() {
                    entry.overlay_path = None;
                    dirty = true;
                }
                dirty.then(|| inner.persistent.clone())
            } else {
                None
            };
            (cbs, to_save)
        };

        if let Some(snap) = state_to_save {
            snap.save();
        }
        for cb in callbacks {
            cb.invoke();
        }
    }

    fn enqueue_decode(&self, job: DecodeJob) {
        let mut q = self.job_queue.lock().unwrap();
        q.pending.retain(|existing| {
            existing.target_view_id != job.target_view_id
                || existing.target_output != job.target_output
                || existing.is_overlay != job.is_overlay
        });
        q.pending.push(job);
        self.job_cv.notify_one();
    }

    /// Wakes ONLY views that actually have `audio_reactive` enabled and are not paused,
    /// keeping non-audio monitors at 0 extra GPU repaints/sec and zero pulsation!
    fn notify_audio_views(&self) {
        let callbacks: Vec<CallbackHandle> = {
            let inner = self.state.lock().unwrap();
            inner
                .views
                .values()
                .filter(|v| v.audio_reactive && !v.is_paused_for(&inner.pause_reasons))
                .filter_map(|v| v.callback.clone())
                .collect()
        };
        for cb in callbacks {
            cb.invoke();
        }
    }

    fn sync_audio_capture_state(&self) {
        let (any_enabled, any_unpaused, sens) = {
            let inner = self.state.lock().unwrap();
            if inner.views.is_empty() {
                (
                    inner.persistent.audio_reactive,
                    inner.pause_reasons.is_empty(),
                    inner.persistent.audio_sensitivity,
                )
            } else {
                let mut en = false;
                let mut active = false;
                let mut max_s = 1.0_f32;
                for v in inner.views.values() {
                    if v.audio_reactive {
                        en = true;
                        max_s = max_s.max(v.audio_sensitivity);
                        if !v.is_paused_for(&inner.pause_reasons) {
                            active = true;
                        }
                    }
                }
                (en, active, max_s)
            }
        };
        self.audio.set_config(any_enabled, sens);
        self.audio.set_paused(!any_unpaused);
    }

    pub fn set_audio_reactive(
        &self,
        target_view_id: Option<u64>,
        enabled: bool,
        sensitivity: f32,
        persist: bool,
    ) {
        let sens = sensitivity.clamp(0.1, 4.0);
        let (callbacks, state_to_save) = {
            let mut inner = self.state.lock().unwrap();
            let mut cbs = Vec::new();
            for (&vid, view) in inner.views.iter_mut() {
                if target_view_id.is_none_or(|t| t == vid) {
                    view.audio_reactive = enabled;
                    view.audio_sensitivity = sens;
                    if let Some(cb) = &view.callback {
                        cbs.push(cb.clone());
                    }
                }
            }
            let snap = if persist {
                inner.persistent.audio_reactive = enabled;
                inner.persistent.audio_sensitivity = sens;
                Some(inner.persistent.clone())
            } else {
                None
            };
            (cbs, snap)
        };
        if let Some(snap) = state_to_save {
            snap.save();
        }
        self.sync_audio_capture_state();
        for cb in callbacks {
            cb.invoke();
        }
    }

    pub fn set_audio_backend(&self, alsa_mode: bool, alsa_device: &str, persist: bool) {
        let clean_dev = alsa_device.trim().to_string();
        self.audio.set_backend(alsa_mode, &clean_dev);
        if persist {
            let snap = {
                let mut inner = self.state.lock().unwrap();
                inner.persistent.audio_alsa_mode = alsa_mode;
                inner.persistent.audio_alsa_device = clean_dev;
                inner.persistent.clone()
            };
            snap.save();
        }
    }

    pub fn set_ambient_active(&self, active: bool) {
        self.audio.set_ambient_active(active);
    }

    pub fn push_ambient_pcm(&self, mono_samples: &[f32], volume: f32) {
        self.audio.push_ambient_pcm(mono_samples, volume);
    }

    pub fn set_view_pause_policy(
        &self,
        view_id: u64,
        gamemode: bool,
        lockscreen: bool,
        battery: bool,
    ) {
        let cb = {
            let mut inner = self.state.lock().unwrap();
            let Some(view) = inner.views.get_mut(&view_id) else {
                return;
            };
            view.pause_on_gamemode = gamemode;
            view.pause_on_lockscreen = lockscreen;
            view.pause_on_battery = battery;
            self.pause_cv.notify_all();
            view.callback.clone()
        };
        self.sync_audio_capture_state();
        if let Some(cb) = cb {
            cb.invoke();
        }
    }

    pub fn set_fx_audio(
        &self,
        target_view_id: Option<u64>,
        mask: u32,
        strength: f32,
        persist: bool,
    ) {
        let clean_mask = mask & 0x13FFF;
        let clean_str = strength.clamp(0.0, 2.0);
        if target_view_id.is_none() {
            self.audio.set_fx_audio_config(clean_mask, clean_str);
        }
        let (callbacks, state_to_save) = {
            let mut inner = self.state.lock().unwrap();
            let mut cbs = Vec::new();
            for (&vid, view) in inner.views.iter_mut() {
                if target_view_id.is_none_or(|t| t == vid) {
                    view.fx_audio_mask = clean_mask;
                    view.fx_audio_strength = clean_str;
                    if let Some(cb) = &view.callback {
                        cbs.push(cb.clone());
                    }
                }
            }
            let snap = if persist {
                inner.persistent.fx_audio_mask = clean_mask;
                inner.persistent.fx_audio_strength = clean_str;
                Some(inner.persistent.clone())
            } else {
                None
            };
            (cbs, snap)
        };
        if let Some(snap) = state_to_save {
            snap.save();
        }
        for cb in callbacks {
            cb.invoke();
        }
    }

    pub fn set_audio_viz(
        &self,
        target_view_id: Option<u64>,
        eq_opacity: f32,
        circle_opacity: f32,
        apply_effects: bool,
        persist: bool,
    ) {
        let eq_op = eq_opacity.clamp(0.0, 1.0);
        let circ_op = circle_opacity.clamp(0.0, 1.0);
        if target_view_id.is_none() {
            self.audio.set_viz_config(eq_op, circ_op, apply_effects);
        }
        let (callbacks, state_to_save) = {
            let mut inner = self.state.lock().unwrap();
            let mut cbs = Vec::new();
            for (&vid, view) in inner.views.iter_mut() {
                if target_view_id.is_none_or(|t| t == vid) {
                    view.eq_opacity = eq_op;
                    view.circle_opacity = circ_op;
                    view.viz_apply_effects = apply_effects;
                    if let Some(cb) = &view.callback {
                        cbs.push(cb.clone());
                    }
                }
            }
            let snap = if persist {
                inner.persistent.eq_opacity = eq_op;
                inner.persistent.circle_opacity = circ_op;
                inner.persistent.viz_apply_effects = apply_effects;
                Some(inner.persistent.clone())
            } else {
                None
            };
            (cbs, snap)
        };
        if let Some(snap) = state_to_save {
            snap.save();
        }
        for cb in callbacks {
            cb.invoke();
        }
    }

    #[allow(clippy::too_many_arguments)]
    pub fn set_viz_style(
        &self,
        target_view_id: Option<u64>,
        color_mode: VizColorMode,
        custom_color: [f32; 3],
        circle_x: f32,
        circle_y: f32,
        circle_scale: f32,
        eq_scale: f32,
        circle_style: u32,
        eq_style: u32,
        eq_offset_y: f32,
        eq_mirror: bool,
        eq_color_mode: VizColorMode,
        eq_custom_color: [f32; 3],
        persist: bool,
    ) {
        let cc = [
            custom_color[0].clamp(0.0, 1.0),
            custom_color[1].clamp(0.0, 1.0),
            custom_color[2].clamp(0.0, 1.0),
        ];
        let ecc = [
            eq_custom_color[0].clamp(0.0, 1.0),
            eq_custom_color[1].clamp(0.0, 1.0),
            eq_custom_color[2].clamp(0.0, 1.0),
        ];
        let cx = circle_x.clamp(0.05, 0.95);
        let cy = circle_y.clamp(0.05, 0.95);
        let cs = circle_scale.clamp(0.35, 2.2);
        let es = eq_scale.clamp(0.3, 3.0);
        let st = circle_style.min(11);
        let eq_st = eq_style.min(12);
        let eq_off = eq_offset_y.clamp(0.0, 200.0);
        if target_view_id.is_none() {
            self.audio.set_viz_style(
                color_mode.as_u32(),
                cc,
                cx,
                cy,
                cs,
                es,
                st,
                eq_st,
                eq_off,
                eq_mirror,
                eq_color_mode.as_u32(),
                ecc,
            );
        }
        let (callbacks, state_to_save) = {
            let mut inner = self.state.lock().unwrap();
            let mut cbs = Vec::new();
            for (&vid, view) in inner.views.iter_mut() {
                if target_view_id.is_none_or(|t| t == vid) {
                    view.viz_color_mode = color_mode.as_u32();
                    view.viz_custom_color = cc;
                    view.circle_x = cx;
                    view.circle_y = cy;
                    view.circle_scale = cs;
                    view.eq_scale = es;
                    view.circle_style = st;
                    view.eq_style = eq_st;
                    view.eq_offset_y = eq_off;
                    view.eq_mirror = eq_mirror;
                    view.eq_color_mode = eq_color_mode.as_u32();
                    view.eq_custom_color = ecc;
                    if let Some(cb) = &view.callback {
                        cbs.push(cb.clone());
                    }
                }
            }
            let snap = if persist {
                inner.persistent.viz_color_mode = color_mode;
                inner.persistent.viz_custom_color = cc;
                inner.persistent.circle_x = cx;
                inner.persistent.circle_y = cy;
                inner.persistent.circle_scale = cs;
                inner.persistent.eq_scale = es;
                inner.persistent.circle_style = st;
                inner.persistent.eq_style = eq_st;
                inner.persistent.eq_offset_y = eq_off;
                inner.persistent.eq_mirror = eq_mirror;
                inner.persistent.eq_color_mode = eq_color_mode;
                inner.persistent.eq_custom_color = ecc;
                Some(inner.persistent.clone())
            } else {
                None
            };
            (cbs, snap)
        };
        if let Some(snap) = state_to_save {
            snap.save();
        }
        for cb in callbacks {
            cb.invoke();
        }
    }

    pub fn set_palette_sync(&self, target_view_id: Option<u64>, enabled: bool, persist: bool) {
        let (state_to_save, first_accent) = {
            let mut inner = self.state.lock().unwrap();
            let mut accent = None;
            for (&vid, view) in inner.views.iter_mut() {
                if target_view_id.is_none_or(|t| t == vid) {
                    view.palette_sync_plasma = enabled;
                    if enabled && accent.is_none() {
                        accent = Some(view.accent1);
                    }
                }
            }
            let snap = if persist {
                inner.persistent.palette_sync_plasma = enabled;
                Some(inner.persistent.clone())
            } else {
                None
            };
            (snap, accent)
        };
        if let Some(snap) = state_to_save {
            snap.save();
        }
        if let Some(rgb) = first_accent {
            sync_plasma_accent_color(rgb);
        }
    }

    pub fn save_profile(&self, name: String, output: Option<String>) -> Result<String, String> {
        let clean = name.trim().to_string();
        if clean.is_empty() {
            return Err("profile name cannot be empty".to_string());
        }
        let store_snap = {
            let mut inner = self.state.lock().unwrap();
            let view = if let Some(ref out) = output {
                inner
                    .views
                    .values()
                    .find(|v| v.output_name.eq_ignore_ascii_case(out))
            } else {
                inner.views.values().next()
            };
            let profile = if let Some(v) = view {
                SavedProfile {
                    path: v.path.clone(),
                    fit: v.fit,
                    effects: v.effects,
                    effect_intensity: v.effect_intensity,
                    speed: v.speed,
                    overlay_path: v.overlay_path.clone(),
                    overlay_blend: v.overlay_blend,
                    overlay_opacity: v.overlay_opacity,
                    overlay_fit: v.overlay_fit,
                    audio_reactive: v.audio_reactive,
                    audio_sensitivity: v.audio_sensitivity,
                    eq_opacity: v.eq_opacity,
                    circle_opacity: v.circle_opacity,
                    viz_apply_effects: v.viz_apply_effects,
                    viz_color_mode: VizColorMode::from_u32(v.viz_color_mode),
                    viz_custom_color: v.viz_custom_color,
                    circle_x: v.circle_x,
                    circle_y: v.circle_y,
                    circle_scale: v.circle_scale,
                    eq_scale: v.eq_scale,
                    circle_style: v.circle_style,
                    eq_style: v.eq_style,
                    eq_offset_y: v.eq_offset_y,
                    eq_mirror: v.eq_mirror,
                    eq_color_mode: VizColorMode::from_u32(v.eq_color_mode),
                    eq_custom_color: v.eq_custom_color,
                    ui_config: serde_json::Value::Null,
                }
            } else {
                return Err("no active wallpaper view to snapshot".to_string());
            };
            inner.profiles.profiles.insert(clean.clone(), profile);
            inner.profiles.clone()
        };
        store_snap.save();
        Ok(format!("saved profile '{clean}'"))
    }

    pub fn load_profile(&self, name: &str, output: Option<String>) -> Result<String, String> {
        let profile = {
            let inner = self.state.lock().unwrap();
            inner
                .profiles
                .profiles
                .get(name)
                .cloned()
                .ok_or_else(|| format!("profile '{name}' not found"))?
        };
        self.apply_profile(&profile, output);
        Ok(format!("loaded profile '{name}'"))
    }

    fn apply_profile(&self, p: &SavedProfile, output: Option<String>) {
        self.set_speed(None, output.clone(), p.speed, true);
        self.set_effects(None, output.clone(), p.effects, p.effect_intensity, true);
        self.set_audio_reactive(None, p.audio_reactive, p.audio_sensitivity, true);
        self.set_audio_viz(None, p.eq_opacity, p.circle_opacity, p.viz_apply_effects, true);
        self.set_viz_style(
            None,
            p.viz_color_mode,
            p.viz_custom_color,
            p.circle_x,
            p.circle_y,
            p.circle_scale,
            p.eq_scale,
            p.circle_style,
            p.eq_style,
            p.eq_offset_y,
            p.eq_mirror,
            p.eq_color_mode,
            p.eq_custom_color,
            true,
        );
        if let Some(ref wp) = p.path {
            let _ = self.enqueue_set_wallpaper(
                None,
                output.clone(),
                PathBuf::from(wp),
                TransitionSpec::default(),
                p.fit,
                true,
            );
        }
        if let Some(ref ov) = p.overlay_path {
            let _ = self.enqueue_set_overlay(
                None,
                output,
                PathBuf::from(ov),
                p.overlay_blend,
                p.overlay_opacity,
                p.overlay_fit,
                true,
            );
        } else {
            self.clear_overlay(None, output, true);
        }
    }

    pub fn delete_profile(&self, name: &str) -> Result<String, String> {
        let store_snap = {
            let mut inner = self.state.lock().unwrap();
            if inner.profiles.profiles.remove(name).is_none() {
                return Err(format!("profile '{name}' not found"));
            }
            inner.profiles.clone()
        };
        store_snap.save();
        Ok(format!("deleted profile '{name}'"))
    }

    pub fn list_profiles_summary(&self) -> String {
        let inner = self.state.lock().unwrap();
        let mut lines = Vec::new();
        if inner.profiles.profiles.is_empty() {
            lines.push("No saved profiles (create one with `rwall profile save <name>`)".to_string());
        } else {
            lines.push("Saved profiles:".to_string());
            for (name, p) in &inner.profiles.profiles {
                lines.push(format!(
                    "  - {name}: {} (fx={})",
                    p.path.as_deref().unwrap_or("<unchanged>"),
                    effects::format_mask(p.effects)
                ));
            }
        }
        let dn = &inner.profiles.day_night;
        if dn.enabled {
            lines.push(format!(
                "Day/Night schedule: ON (morning={}, day={}, evening={}, night={})",
                dn.morning.as_deref().unwrap_or("-"),
                dn.day.as_deref().unwrap_or("-"),
                dn.evening.as_deref().unwrap_or("-"),
                dn.night.as_deref().unwrap_or("-"),
            ));
        }
        lines.join("\n")
    }

    pub fn set_day_night(
        &self,
        enabled: bool,
        morning: Option<String>,
        day: Option<String>,
        evening: Option<String>,
        night: Option<String>,
    ) -> String {
        let store_snap = {
            let mut inner = self.state.lock().unwrap();
            let dn = &mut inner.profiles.day_night;
            dn.enabled = enabled;
            if morning.is_some() {
                dn.morning = morning;
            }
            if day.is_some() {
                dn.day = day;
            }
            if evening.is_some() {
                dn.evening = evening;
            }
            if night.is_some() {
                dn.night = night;
            }
            inner.last_day_night_profile = None;
            inner.profiles.clone()
        };
        store_snap.save();
        if enabled {
            self.check_day_night_once();
        }
        format!(
            "day/night schedule: {}",
            if enabled { "enabled" } else { "disabled" }
        )
    }

    pub fn profiles_store_json(&self) -> String {
        let inner = self.state.lock().unwrap();
        serde_json::to_string(&inner.profiles).unwrap_or_else(|_| "{}".to_string())
    }

    pub fn save_profile_data(&self, name: String, profile: SavedProfile) -> Result<String, String> {
        let clean = name.trim().to_string();
        if clean.is_empty() {
            return Err("profile name cannot be empty".to_string());
        }
        let store_snap = {
            let mut inner = self.state.lock().unwrap();
            inner.profiles.profiles.insert(clean.clone(), profile);
            inner.profiles.clone()
        };
        store_snap.save();
        Ok(format!("saved profile '{clean}'"))
    }

    pub fn set_day_night_schedule(&self, sched: crate::profiles::DayNightSchedule) -> String {
        let enabled = sched.enabled;
        let store_snap = {
            let mut inner = self.state.lock().unwrap();
            inner.profiles.day_night = sched;
            inner.last_day_night_profile = None;
            inner.profiles.clone()
        };
        store_snap.save();
        if enabled {
            self.check_day_night_once();
        }
        format!(
            "day/night schedule: {}",
            if enabled { "enabled" } else { "disabled" }
        )
    }

    pub fn snapshot_profile(&self, output: Option<&str>) -> Result<SavedProfile, String> {
        let inner = self.state.lock().unwrap();
        let view = if let Some(out) = output {
            inner
                .views
                .values()
                .find(|v| v.output_name.eq_ignore_ascii_case(out))
        } else {
            inner.views.values().next()
        };
        let Some(v) = view else {
            return Err("no active wallpaper view to snapshot".to_string());
        };
        Ok(SavedProfile {
            path: v.path.clone(),
            fit: v.fit,
            effects: v.effects,
            effect_intensity: v.effect_intensity,
            speed: v.speed,
            overlay_path: v.overlay_path.clone(),
            overlay_blend: v.overlay_blend,
            overlay_opacity: v.overlay_opacity,
            overlay_fit: v.overlay_fit,
            audio_reactive: v.audio_reactive,
            audio_sensitivity: v.audio_sensitivity,
            eq_opacity: v.eq_opacity,
            circle_opacity: v.circle_opacity,
            viz_apply_effects: v.viz_apply_effects,
            viz_color_mode: VizColorMode::from_u32(v.viz_color_mode),
            viz_custom_color: v.viz_custom_color,
            circle_x: v.circle_x,
            circle_y: v.circle_y,
            circle_scale: v.circle_scale,
            eq_scale: v.eq_scale,
            circle_style: v.circle_style,
            eq_style: v.eq_style,
            eq_offset_y: v.eq_offset_y,
            eq_mirror: v.eq_mirror,
            eq_color_mode: VizColorMode::from_u32(v.eq_color_mode),
            eq_custom_color: v.eq_custom_color,
            ui_config: serde_json::Value::Null,
        })
    }

    pub fn export_pack(
        &self,
        dest_path: &Path,
        name: Option<&str>,
        output: Option<&str>,
        override_profile: Option<SavedProfile>,
        custom_shader: Option<&str>,
        ui_config: serde_json::Value,
    ) -> Result<PathBuf, String> {
        let profile = match override_profile {
            Some(p) => p,
            None => self.snapshot_profile(output)?,
        };
        crate::pack::export_pack(dest_path, name.unwrap_or(""), profile, custom_shader, ui_config)
    }

    pub fn import_pack(
        &self,
        src_path: &Path,
        output: Option<String>,
        apply_now: bool,
    ) -> Result<crate::pack::ImportedPack, String> {
        let imported = crate::pack::import_pack(src_path, None)?;
        let mut prof_to_store = imported.profile.clone();
        prof_to_store.ui_config = imported.ui_config.clone();
        let _ = self.save_profile_data(imported.name.clone(), prof_to_store);
        if apply_now {
            self.apply_profile(&imported.profile, output);
        }
        Ok(imported)
    }

    fn check_day_night_once(&self) {
        let Some(hour) = current_local_hour() else {
            return;
        };
        let to_apply = {
            let mut inner = self.state.lock().unwrap();
            if !inner.profiles.day_night.enabled {
                return;
            }
            let Some(slot_name) = inner.profiles.day_night.slot_for_hour(hour).map(str::to_string)
            else {
                return;
            };
            if inner.last_day_night_profile.as_deref() == Some(slot_name.as_str()) {
                return;
            }
            if let Some(prof) = inner.profiles.profiles.get(&slot_name).cloned() {
                inner.last_day_night_profile = Some(slot_name);
                Some(prof)
            } else {
                None
            }
        };
        if let Some(prof) = to_apply {
            self.apply_profile(&prof, None);
        }
    }

    fn spawn_day_night_worker(engine: Arc<Self>) {
        let _ = thread::Builder::new()
            .name("rwall-daynight".to_string())
            .spawn(move || {
                thread::sleep(Duration::from_secs(3));
                loop {
                    engine.check_day_night_once();
                    thread::sleep(Duration::from_secs(60));
                }
            });
    }

    pub fn set_speed(
        &self,
        target_view_id: Option<u64>,
        target_output: Option<String>,
        speed: f32,
        persist: bool,
    ) {
        let clamped = speed.clamp(0.1, 4.0);
        let state_to_save = {
            let mut inner = self.state.lock().unwrap();
            for (&vid, view) in inner.views.iter_mut() {
                let matches = if let Some(target_vid) = target_view_id {
                    vid == target_vid
                } else if let Some(ref target_out) = target_output {
                    view.output_name.eq_ignore_ascii_case(target_out)
                } else {
                    true
                };
                if matches {
                    view.speed = clamped;
                }
            }
            if persist {
                if let Some(ref target_out) = target_output {
                    if let Some(entry) = inner.persistent.outputs.get_mut(target_out) {
                        entry.speed = clamped;
                    }
                } else if let Some(entry) = inner.persistent.default_wallpaper.as_mut() {
                    entry.speed = clamped;
                }
                Some(inner.persistent.clone())
            } else {
                None
            }
        };
        if let Some(snap) = state_to_save {
            snap.save();
        }
    }

    fn media_speed(&self, media_id: u64) -> f32 {
        let inner = self.state.lock().unwrap();
        inner
            .views
            .values()
            .find(|v| v.media_id == media_id)
            .map(|v| v.speed.clamp(0.1, 4.0))
            .unwrap_or(1.0)
    }

    pub fn set_fps_limit(&self, target_view_id: Option<u64>, fps_limit: u32) {
        let clamped = if fps_limit == 0 {
            0
        } else {
            fps_limit.clamp(10, 240)
        };
        let mut inner = self.state.lock().unwrap();
        for (&vid, view) in inner.views.iter_mut() {
            if target_view_id.is_none_or(|t| t == vid) {
                view.fps_limit = clamped;
            }
        }
    }

    /// Returns the minimum publish interval when ALL views showing `media_id` have an explicit FPS cap.
    /// Keeps exact 1.0x real-time playback speed while avoiding redundant GPU uploads & render passes.
    fn media_min_frame_interval(&self, media_id: u64) -> Option<Duration> {
        let inner = self.state.lock().unwrap();
        let mut max_fps: u32 = 0;
        let mut found = false;
        for v in inner.views.values() {
            if v.media_id == media_id || v.overlay_media_id == media_id {
                found = true;
                if v.fps_limit == 0 {
                    return None;
                }
                max_fps = max_fps.max(v.fps_limit);
            }
        }
        if found && max_fps > 0 {
            // 95% tolerance avoids beating/jitter against integer frame durations (e.g. 60Hz -> 30Hz)
            Some(Duration::from_secs_f64((0.95 / f64::from(max_fps)).max(0.004)))
        } else {
            None
        }
    }

    pub fn set_paused(&self, paused: bool, reason: String) {
        let (callbacks, anims) = {
            let mut inner = self.state.lock().unwrap();
            let changed = if paused {
                inner.pause_reasons.insert(reason)
            } else if reason == "all" {
                let was_non_empty = !inner.pause_reasons.is_empty();
                inner.pause_reasons.clear();
                was_non_empty
            } else {
                inner.pause_reasons.remove(&reason)
            };
            if !changed {
                return;
            }
            self.pause_cv.notify_all();
            let cbs = inner
                .views
                .values()
                .filter_map(|v| v.callback.clone())
                .collect::<Vec<_>>();
            let anims = inner.animations.values().cloned().collect::<Vec<_>>();
            (cbs, anims)
        };

        self.sync_audio_capture_state();
        for anim in anims {
            anim.wake();
        }
        for cb in callbacks {
            cb.invoke();
        }
    }

    pub fn view_output_name(&self, view_id: u64) -> Option<String> {
        self.state
            .lock()
            .unwrap()
            .views
            .get(&view_id)
            .map(|v| v.output_name.clone())
    }

    #[allow(clippy::too_many_arguments)]
    pub fn start_playlist(
        &self,
        dir: PathBuf,
        interval_sec: u64,
        shuffle: bool,
        transition: TransitionSpec,
        fit: FitMode,
        output: Option<String>,
        apply_immediately: bool,
        persist: bool,
    ) -> Result<usize, String> {
        let canonical_dir = dir.canonicalize().unwrap_or(dir);
        let mut items = scan_media_dir(&canonical_dir)?;
        if shuffle {
            shuffle_paths(&mut items);
        }
        let count = items.len();
        let first_item = items[0].clone();
        let dir_str = canonical_dir.to_string_lossy().into_owned();
        let ctrl = AnimControl::new();
        let slot_key = output
            .as_deref()
            .map(|s| s.to_ascii_lowercase())
            .unwrap_or_else(|| "*".to_string());

        let state_to_save = {
            let mut inner = self.state.lock().unwrap();
            if let Some(old) = inner.playlists.remove(&slot_key) {
                old.ctrl.signal_stop();
            }
            inner.playlists.insert(
                slot_key.clone(),
                PlaylistRuntime {
                    dir: dir_str.clone(),
                    items,
                    index: 0,
                    interval_sec,
                    shuffle,
                    transition,
                    fit,
                    output: output.clone(),
                    ctrl: Arc::clone(&ctrl),
                },
            );

            if persist {
                inner.persistent.playlist = Some(SavedPlaylist {
                    dir: dir_str,
                    interval_sec,
                    shuffle,
                    transition: transition.kind,
                    duration_sec: transition.duration_sec,
                    angle_deg: transition.angle_rad.to_degrees(),
                    fit,
                    output: output.clone(),
                });
                Some(inner.persistent.clone())
            } else {
                None
            }
        };

        if let Some(snap) = state_to_save {
            snap.save();
        }

        if apply_immediately {
            let _ = self.enqueue_set_wallpaper(None, output, first_item, transition, fit, persist);
        }

        if interval_sec > 0 {
            let engine_ref = Self::global_or_skip(self);
            if let Some(engine_arc) = engine_ref {
                Self::spawn_playlist_timer(engine_arc, slot_key, interval_sec, ctrl);
            }
        }

        Ok(count)
    }

    fn global_or_skip(&self) -> Option<Arc<Self>> {
        GLOBAL_ENGINE.get().and_then(|g| {
            if std::ptr::eq(Arc::as_ptr(g), self) {
                Some(Arc::clone(g))
            } else {
                None
            }
        })
    }

    fn spawn_playlist_timer(
        engine: Arc<Self>,
        slot_key: String,
        interval_sec: u64,
        ctrl: Arc<AnimControl>,
    ) {
        let dur = Duration::from_secs(interval_sec.max(1));
        let _ = thread::Builder::new()
            .name("rwall-playlist".to_string())
            .spawn(move || {
                loop {
                    ctrl.wait_timeout(dur);
                    if ctrl.is_stopped() {
                        return;
                    }
                    if !engine.wait_while_all_paused(&ctrl) {
                        return;
                    }
                    if ctrl.is_stopped() {
                        return;
                    }
                    let _ = engine.step_playlist_slot(Some(&slot_key), 1);
                }
            });
    }

    pub fn stop_playlist(&self, output: Option<String>, persist: bool) {
        let state_to_save = {
            let mut inner = self.state.lock().unwrap();
            if let Some(ref out) = output {
                let key = out.to_ascii_lowercase();
                if let Some(old) = inner.playlists.remove(&key) {
                    old.ctrl.signal_stop();
                }
            } else {
                for (_, old) in inner.playlists.drain() {
                    old.ctrl.signal_stop();
                }
            }
            if persist && inner.persistent.playlist.is_some() {
                inner.persistent.playlist = None;
                Some(inner.persistent.clone())
            } else {
                None
            }
        };
        if let Some(snap) = state_to_save {
            snap.save();
        }
    }

    pub fn step_playlist(&self, delta: isize) -> Result<String, String> {
        self.step_playlist_slot(None, delta)
    }

    fn step_playlist_slot(&self, slot_key: Option<&str>, delta: isize) -> Result<String, String> {
        let (path, transition, fit, output) = {
            let mut inner = self.state.lock().unwrap();
            let pl = if let Some(key) = slot_key {
                inner.playlists.get_mut(key)
            } else {
                inner.playlists.values_mut().next()
            };
            let Some(pl) = pl else {
                return Err("no active playlist (start one with `rwall playlist <dir>`)".to_string());
            };
            if pl.items.is_empty() {
                return Err("playlist is empty".to_string());
            }
            let len = pl.items.len() as isize;
            let next_idx = ((pl.index as isize + delta).rem_euclid(len)) as usize;
            pl.index = next_idx;
            (
                pl.items[next_idx].clone(),
                pl.transition,
                pl.fit,
                pl.output.clone(),
            )
        };

        let display = path.to_string_lossy().into_owned();
        self.enqueue_set_wallpaper(None, output, path, transition, fit, true)?;
        Ok(display)
    }

    pub fn set_effects(
        &self,
        target_view_id: Option<u64>,
        target_output: Option<String>,
        effects_mask: u32,
        intensity: f32,
        persist: bool,
    ) {
        let clamped_intensity = intensity.clamp(0.0, 1.0);
        let (callbacks, state_to_save) = {
            let mut inner = self.state.lock().unwrap();
            let mut cbs = Vec::new();
            for (&vid, view) in inner.views.iter_mut() {
                let matches = if let Some(target_vid) = target_view_id {
                    vid == target_vid
                } else if let Some(ref target_out) = target_output {
                    view.output_name.eq_ignore_ascii_case(target_out)
                } else {
                    true
                };
                if matches {
                    view.effects = effects_mask;
                    view.effect_intensity = clamped_intensity;
                    if let Some(cb) = &view.callback {
                        cbs.push(cb.clone());
                    }
                }
            }

            let mut to_save = None;
            if persist {
                let mut dirty = false;
                if let Some(ref target_out) = target_output {
                    if let Some(entry) = inner.persistent.outputs.get_mut(target_out) {
                        entry.effects = effects_mask;
                        entry.effect_intensity = clamped_intensity;
                        dirty = true;
                    } else if let Some(def) = inner.persistent.default_wallpaper.clone() {
                        inner.persistent.outputs.insert(
                            target_out.clone(),
                            SavedOutput {
                                path: def.path,
                                fit: def.fit,
                                effects: effects_mask,
                                effect_intensity: clamped_intensity,
                                speed: def.speed,
                                overlay_path: def.overlay_path,
                                overlay_blend: def.overlay_blend,
                                overlay_opacity: def.overlay_opacity,
                                overlay_fit: def.overlay_fit,
                            },
                        );
                        dirty = true;
                    }
                } else if let Some(entry) = inner.persistent.default_wallpaper.as_mut() {
                    entry.effects = effects_mask;
                    entry.effect_intensity = clamped_intensity;
                    dirty = true;
                }
                if dirty {
                    to_save = Some(inner.persistent.clone());
                }
            }

            (cbs, to_save)
        };

        if let Some(snapshot) = state_to_save {
            snapshot.save();
        }
        for cb in callbacks {
            cb.invoke();
        }
    }

    pub fn clear(&self, target_output: Option<String>, rgba: [u8; 4]) {
        let frame = FrameBuffer::solid_color(rgba);
        let media_id = self.next_media_id.fetch_add(1, Ordering::Relaxed);
        let generation = self.next_gen.fetch_add(1, Ordering::Relaxed);
        let callbacks = {
            let mut inner = self.state.lock().unwrap();
            let mut cbs = Vec::new();
            for view in inner.views.values_mut() {
                let matches = match &target_output {
                    Some(out) => view.output_name.eq_ignore_ascii_case(out),
                    None => true,
                };
                if matches {
                    view.frame = Some(Arc::clone(&frame));
                    view.path = None;
                    view.media_kind = "clear".to_string();
                    view.media_id = media_id;
                    view.generation = generation;
                    view.fit = FitMode::Stretch;
                    view.transition = TransitionSpec {
                        kind: TransitionKind::Fade,
                        duration_sec: 0.3,
                        angle_rad: 0.0,
                    };
                    view.is_animated = false;
                    if let Some(cb) = &view.callback {
                        cbs.push(cb.clone());
                    }
                }
            }
            inner.reap_orphan_animations();
            self.pause_cv.notify_all();
            cbs
        };
        for cb in callbacks {
            cb.invoke();
        }
    }

    pub fn acquire_frame(&self, view_id: u64) -> Option<FrameSnapshot> {
        let inner = self.state.lock().unwrap();
        let view = inner.views.get(&view_id)?;
        let paused = view.is_paused_for(&inner.pause_reasons);
        let frame = view.frame.as_ref()?.clone();
        let audio_enabled = view.audio_reactive;
        let (audio_bands, audio_peaks, audio_presence) = if audio_enabled && !paused {
            let raw = self.audio.bands();
            let raw_peaks = self.audio.peaks();
            let gain = view.audio_sensitivity.clamp(0.1, 4.0).powf(0.75);
            let scaled = std::array::from_fn(|i| (raw[i] * gain).min(1.4));
            let scaled_peaks = std::array::from_fn(|i| (raw_peaks[i] * gain).min(1.4));
            (scaled, scaled_peaks, self.audio.presence())
        } else {
            ([0.0; 16], [0.0; 16], 0.0)
        };
        Some(FrameSnapshot {
            frame,
            media_id: view.media_id,
            generation: view.generation,
            fit: view.fit,
            effects: view.effects,
            effect_intensity: view.effect_intensity,
            audio_bands,
            audio_peaks,
            audio_presence,
            audio_enabled,
            fx_audio_mask: view.fx_audio_mask,
            fx_audio_strength: view.fx_audio_strength,
            eq_opacity: view.eq_opacity,
            circle_opacity: view.circle_opacity,
            viz_apply_effects: view.viz_apply_effects,
            viz_color_mode: view.viz_color_mode,
            viz_custom_color: view.viz_custom_color,
            circle_x: view.circle_x,
            circle_y: view.circle_y,
            circle_scale: view.circle_scale,
            eq_scale: view.eq_scale,
            circle_style: view.circle_style,
            eq_style: view.eq_style,
            eq_offset_y: view.eq_offset_y,
            eq_mirror: view.eq_mirror,
            eq_color_mode: view.eq_color_mode,
            eq_custom_color: view.eq_custom_color,
            accent1: view.accent1,
            accent2: view.accent2,
            transition: view.transition,
            paused,
            is_animated: view.is_animated,
        })
    }

    pub fn acquire_overlay(&self, view_id: u64) -> Option<OverlaySnapshot> {
        let inner = self.state.lock().unwrap();
        let view = inner.views.get(&view_id)?;
        let frame = view.overlay_frame.as_ref()?.clone();
        Some(OverlaySnapshot {
            frame,
            generation: view.overlay_gen,
            fit: view.overlay_fit,
            blend: view.overlay_blend,
            opacity: view.overlay_opacity,
        })
    }

    pub fn status(&self) -> Response {
        let inner = self.state.lock().unwrap();
        let mut outputs: Vec<OutputStatus> = inner
            .views
            .iter()
            .map(|(&view_id, v)| {
                let (width, height) = v
                    .frame
                    .as_ref()
                    .map(|f| (f.width, f.height))
                    .unwrap_or((0, 0));
                OutputStatus {
                    view_id,
                    output: v.output_name.clone(),
                    path: v.path.clone(),
                    media_kind: v.media_kind.clone(),
                    width,
                    height,
                    fit: v.fit,
                    effects: v.effects,
                    effect_intensity: v.effect_intensity,
                    speed: v.speed,
                    overlay_path: v.overlay_path.clone(),
                    overlay_blend: v.overlay_blend,
                    overlay_opacity: v.overlay_opacity,
                    accent_hex: rgb_to_hex(v.accent1),
                    generation: v.generation,
                }
            })
            .collect();
        outputs.sort_by_key(|o| o.view_id);

        let playlist = inner.playlists.values().next().map(|pl| PlaylistStatus {
            dir: pl.dir.clone(),
            count: pl.items.len(),
            index: pl.index,
            interval_sec: pl.interval_sec,
            shuffle: pl.shuffle,
        });

        Response::Status {
            paused: !inner.pause_reasons.is_empty(),
            pause_reasons: inner.pause_reasons.iter().cloned().collect(),
            audio_reactive: self.audio.is_enabled(),
            audio_sensitivity: self.audio.sensitivity(),
            eq_opacity: self.audio.eq_opacity(),
            circle_opacity: self.audio.circle_opacity(),
            viz_apply_effects: self.audio.viz_apply_effects(),
            viz_color_mode: VizColorMode::from_u32(self.audio.viz_color_mode()),
            palette_sync_plasma: inner.persistent.palette_sync_plasma,
            playlist,
            outputs,
        }
    }

    pub fn handle_request(&self, req: Request) -> Response {
        match req {
            Request::SetWallpaper {
                path,
                output,
                transition,
                duration_sec,
                angle_deg,
                fit,
                speed,
            } => {
                if (speed - 1.0).abs() > 0.001 {
                    self.set_speed(None, output.clone(), speed, true);
                }
                let spec = TransitionSpec {
                    kind: transition,
                    duration_sec: duration_sec.clamp(0.0, 30.0),
                    angle_rad: angle_deg.to_radians(),
                };
                match self.enqueue_set_wallpaper(
                    None,
                    output,
                    PathBuf::from(&path),
                    spec,
                    fit,
                    true,
                ) {
                    Ok(()) => Response::Ok {
                        message: format!("queued wallpaper: {path}"),
                    },
                    Err(message) => Response::Error { message },
                }
            }
            Request::SetSpeed { speed, output } => {
                let s = speed.clamp(0.1, 4.0);
                self.set_speed(None, output, s, true);
                Response::Ok {
                    message: format!("playback speed: {s:.2}x"),
                }
            }
            Request::SetAudio {
                enabled,
                sensitivity,
                eq_opacity,
                circle_opacity,
                apply_effects,
                fx_audio_mask,
                fx_audio_strength,
                alsa_mode,
                alsa_device,
            } => {
                let new_enabled = enabled.unwrap_or_else(|| self.audio.is_enabled());
                let new_sens = sensitivity
                    .unwrap_or_else(|| self.audio.sensitivity())
                    .clamp(0.1, 4.0);
                let new_eq_op = eq_opacity
                    .unwrap_or_else(|| self.audio.eq_opacity())
                    .clamp(0.0, 1.0);
                let new_circ_op = circle_opacity
                    .unwrap_or_else(|| self.audio.circle_opacity())
                    .clamp(0.0, 1.0);
                let new_apply_fx = apply_effects.unwrap_or_else(|| self.audio.viz_apply_effects());
                let new_fx_mask = fx_audio_mask
                    .unwrap_or_else(|| self.audio.fx_audio_mask())
                    & 0x13FFF;
                let new_fx_str = fx_audio_strength
                    .unwrap_or_else(|| self.audio.fx_audio_strength())
                    .clamp(0.0, 2.0);
                let new_alsa_mode = alsa_mode.unwrap_or_else(|| self.audio.alsa_mode());
                let new_alsa_dev = alsa_device
                    .clone()
                    .unwrap_or_else(|| self.audio.alsa_device());

                if alsa_mode.is_some() || alsa_device.is_some() {
                    self.set_audio_backend(new_alsa_mode, &new_alsa_dev, true);
                }
                self.set_audio_reactive(None, new_enabled, new_sens, true);
                self.set_audio_viz(None, new_eq_op, new_circ_op, new_apply_fx, true);
                if fx_audio_mask.is_some() || fx_audio_strength.is_some() {
                    self.set_fx_audio(None, new_fx_mask, new_fx_str, true);
                }

                Response::Ok {
                    message: format!(
                        "audio: {} (backend={}, sens={new_sens:.2}, eq={:.0}%, circle={:.0}%, apply_fx={new_apply_fx}, fx_react={:.0}%)",
                        if new_enabled { "on" } else { "off" },
                        if new_alsa_mode { "alsa" } else { "pipewire/pulse" },
                        new_eq_op * 100.0,
                        new_circ_op * 100.0,
                        new_fx_str * 100.0
                    ),
                }
            }
            Request::SetVizStyle {
                color_mode,
                custom_color,
                circle_x,
                circle_y,
                circle_scale,
                eq_scale,
                circle_style,
                eq_style,
                eq_offset_y,
                eq_mirror,
                eq_color_mode,
                eq_custom_color,
            } => {
                let cm = color_mode.unwrap_or_else(|| VizColorMode::from_u32(self.audio.viz_color_mode()));
                let cc = custom_color.unwrap_or_else(|| self.audio.viz_custom_color());
                let cx = circle_x.unwrap_or_else(|| self.audio.circle_x());
                let cy = circle_y.unwrap_or_else(|| self.audio.circle_y());
                let cs = circle_scale.unwrap_or_else(|| self.audio.circle_scale());
                let es = eq_scale.unwrap_or_else(|| self.audio.eq_scale());
                let st = circle_style.unwrap_or_else(|| self.audio.circle_style());
                let eq_st = eq_style.unwrap_or_else(|| self.audio.eq_style());
                let eq_off = eq_offset_y.unwrap_or_else(|| self.audio.eq_offset_y());
                let eq_mir = eq_mirror.unwrap_or_else(|| self.audio.eq_mirror());
                let ecm = eq_color_mode.unwrap_or_else(|| VizColorMode::from_u32(self.audio.eq_color_mode()));
                let ecc = eq_custom_color.unwrap_or_else(|| self.audio.eq_custom_color());
                self.set_viz_style(
                    None, cm, cc, cx, cy, cs, es, st, eq_st, eq_off, eq_mir, ecm, ecc, true,
                );
                Response::Ok {
                    message: format!(
                        "viz style: circle=({cm:?}, {cx:.2},{cy:.2}, {cs:.2}x, style={st}), eq=({ecm:?}, {es:.2}x, style={eq_st}, offset={eq_off:.0}px, mirror={eq_mir})"
                    ),
                }
            }
            Request::SetPaletteSync { enabled } => {
                self.set_palette_sync(None, enabled, true);
                Response::Ok {
                    message: format!(
                        "Plasma accent sync: {}",
                        if enabled { "on" } else { "off" }
                    ),
                }
            }
            Request::SaveProfile { name, output } => match self.save_profile(name, output) {
                Ok(message) => Response::Ok { message },
                Err(message) => Response::Error { message },
            },
            Request::LoadProfile { name, output } => match self.load_profile(&name, output) {
                Ok(message) => Response::Ok { message },
                Err(message) => Response::Error { message },
            },
            Request::DeleteProfile { name } => match self.delete_profile(&name) {
                Ok(message) => Response::Ok { message },
                Err(message) => Response::Error { message },
            },
            Request::ListProfiles => Response::Ok {
                message: self.list_profiles_summary(),
            },
            Request::SetDayNight {
                enabled,
                morning,
                day,
                evening,
                night,
            } => Response::Ok {
                message: self.set_day_night(enabled, morning, day, evening, night),
            },
            Request::ExportPack { path, name, output } => {
                match self.export_pack(
                    Path::new(&path),
                    name.as_deref(),
                    output.as_deref(),
                    None,
                    None,
                    serde_json::Value::Null,
                ) {
                    Ok(saved) => Response::Ok {
                        message: format!("exported theme pack: {}", saved.display()),
                    },
                    Err(message) => Response::Error { message },
                }
            }
            Request::ImportPack { path, output } => {
                match self.import_pack(Path::new(&path), output, true) {
                    Ok(imp) => Response::Ok {
                        message: format!(
                            "imported theme pack '{}' into {} (saved as profile)",
                            imp.name, imp.extract_dir
                        ),
                    },
                    Err(message) => Response::Error { message },
                }
            }
            Request::SetEffect {
                output,
                effects: mask,
                intensity,
            } => {
                // Auto-enable PipeWire audio capture if user selects eq/circle visualizer.
                if (mask & (effects::VISUALIZER | effects::CIRCLE)) != 0 && !self.audio.is_enabled() {
                    self.set_audio_reactive(None, true, self.audio.sensitivity(), true);
                }
                self.set_effects(None, output, mask, intensity, true);
                Response::Ok {
                    message: format!(
                        "effects: {} ({:.0}%)",
                        effects::format_mask(mask),
                        intensity.clamp(0.0, 1.0) * 100.0
                    ),
                }
            }
            Request::SetOverlay {
                path,
                blend,
                opacity,
                fit,
                output,
            } => match self.enqueue_set_overlay(
                None,
                output,
                PathBuf::from(&path),
                blend,
                opacity,
                fit,
                true,
            ) {
                Ok(()) => Response::Ok {
                    message: format!(
                        "queued overlay: {path} ({blend:?} {:.0}%)",
                        opacity.clamp(0.0, 1.0) * 100.0
                    ),
                },
                Err(message) => Response::Error { message },
            },
            Request::ClearOverlay { output } => {
                self.clear_overlay(None, output, true);
                Response::Ok {
                    message: "overlay cleared".to_string(),
                }
            }
            Request::SetPlaylist {
                dir,
                interval_sec,
                shuffle,
                transition,
                duration_sec,
                angle_deg,
                fit,
                output,
            } => {
                let spec = TransitionSpec {
                    kind: transition,
                    duration_sec: duration_sec.clamp(0.0, 30.0),
                    angle_rad: angle_deg.to_radians(),
                };
                match self.start_playlist(
                    PathBuf::from(&dir),
                    interval_sec,
                    shuffle,
                    spec,
                    fit,
                    output,
                    true,
                    true,
                ) {
                    Ok(count) => Response::Ok {
                        message: format!(
                            "playlist started: {count} items from {dir} (interval={interval_sec}s, shuffle={shuffle})"
                        ),
                    },
                    Err(message) => Response::Error { message },
                }
            }
            Request::StopPlaylist => {
                self.stop_playlist(None, true);
                Response::Ok {
                    message: "playlist stopped".to_string(),
                }
            }
            Request::Next => match self.step_playlist(1) {
                Ok(p) => Response::Ok {
                    message: format!("next wallpaper: {p}"),
                },
                Err(message) => Response::Error { message },
            },
            Request::Prev => match self.step_playlist(-1) {
                Ok(p) => Response::Ok {
                    message: format!("previous wallpaper: {p}"),
                },
                Err(message) => Response::Error { message },
            },
            Request::Pause { reason } => {
                let r = reason.unwrap_or_else(|| "manual".to_string());
                self.set_paused(true, r.clone());
                Response::Ok {
                    message: format!("paused ({r})"),
                }
            }
            Request::Resume { reason } => {
                let r = reason.unwrap_or_else(|| "manual".to_string());
                self.set_paused(false, r.clone());
                Response::Ok {
                    message: format!("resumed ({r})"),
                }
            }
            Request::Status => self.status(),
            Request::Clear { output, color } => {
                let rgba = color.unwrap_or([18, 18, 22, 255]);
                self.clear(output, rgba);
                Response::Ok {
                    message: "cleared".to_string(),
                }
            }
        }
    }

    pub fn is_paused(&self) -> bool {
        !self.state.lock().unwrap().pause_reasons.is_empty()
    }

    pub fn is_view_paused(&self, view_id: u64) -> bool {
        let inner = self.state.lock().unwrap();
        if view_id == 0 {
            return !inner.pause_reasons.is_empty();
        }
        inner
            .views
            .get(&view_id)
            .is_some_and(|v| v.is_paused_for(&inner.pause_reasons))
    }

    fn is_media_paused_locked(inner: &InnerState, media_id: u64) -> bool {
        let mut any_using = false;
        for v in inner.views.values() {
            if v.media_id == media_id || v.overlay_media_id == media_id {
                any_using = true;
                if !v.is_paused_for(&inner.pause_reasons) {
                    return false;
                }
            }
        }
        any_using
    }

    fn is_media_paused(&self, media_id: u64) -> bool {
        let inner = self.state.lock().unwrap();
        Self::is_media_paused_locked(&inner, media_id)
    }

    /// Blocks with 0% CPU while all views using `media_id` are paused; returns `false` if stopped.
    fn wait_while_media_paused(&self, media_id: u64, ctrl: &AnimControl) -> bool {
        let mut inner = self.state.lock().unwrap();
        while Self::is_media_paused_locked(&inner, media_id) && !ctrl.is_stopped() {
            inner = self.pause_cv.wait(inner).unwrap();
        }
        !ctrl.is_stopped()
    }

    fn wait_while_all_paused(&self, ctrl: &AnimControl) -> bool {
        let mut inner = self.state.lock().unwrap();
        while !inner.pause_reasons.is_empty() && !ctrl.is_stopped() {
            inner = self.pause_cv.wait(inner).unwrap();
        }
        !ctrl.is_stopped()
    }

    fn remove_animation_entry(&self, media_id: u64) {
        if let Ok(mut inner) = self.state.lock() {
            inner.animations.remove(&media_id);
        }
    }

    fn publish_anim_frame(&self, media_id: u64, frame: Arc<FrameBuffer>) -> bool {
        let generation = self.next_gen.fetch_add(1, Ordering::Relaxed);
        let callbacks = {
            let mut inner = self.state.lock().unwrap();
            let mut cbs = Vec::new();
            let mut any_view = false;
            for view in inner.views.values_mut() {
                let mut touched = false;
                if view.media_id == media_id {
                    any_view = true;
                    touched = true;
                    view.frame = Some(Arc::clone(&frame));
                    view.generation = generation;
                }
                if view.overlay_media_id == media_id {
                    any_view = true;
                    touched = true;
                    view.overlay_frame = Some(Arc::clone(&frame));
                    view.overlay_gen = generation;
                }
                if touched && let Some(cb) = &view.callback {
                    cbs.push(cb.clone());
                }
            }
            if !any_view {
                return false;
            }
            cbs
        };

        for cb in callbacks {
            cb.invoke();
        }
        true
    }

    fn spawn_animation_player(
        engine: Arc<Self>,
        media_id: u64,
        format: AnimFormat,
        bytes: Arc<Vec<u8>>,
        first_delay: Duration,
        ctrl: Arc<AnimControl>,
    ) {
        let _ = thread::Builder::new()
            .name(format!("rwall-anim-{media_id}"))
            .spawn(move || {
                struct AnimExitGuard {
                    engine: Arc<Engine>,
                    media_id: u64,
                }
                impl Drop for AnimExitGuard {
                    fn drop(&mut self) {
                        self.engine.remove_animation_entry(self.media_id);
                    }
                }
                let _exit_guard = AnimExitGuard {
                    engine: Arc::clone(&engine),
                    media_id,
                };

                let mut skip_first = true;
                let mut current_delay = first_delay;
                let mut frame_shown_at = Instant::now();
                let mut last_published_at = Instant::now();
                let mut empty_passes: u32 = 0;

                loop {
                    if ctrl.is_stopped() {
                        break;
                    }

                    let mut stream = match AnimFrameStream::open(format, Arc::clone(&bytes)) {
                        Ok(s) => s,
                        Err(err) => {
                            eprintln!("[rwall-core] animation stream error: {err}");
                            break;
                        }
                    };

                    if skip_first {
                        // Frame 0 was already pushed synchronously for instant start.
                        let _ = stream.next();
                        skip_first = false;
                    }

                    let mut decoded_this_pass = false;
                    for item in stream {
                        if ctrl.is_stopped() {
                            return;
                        }

                        // Pause BEFORE decoding the next frame so CPU stays at 0.0% in Game Mode.
                        let was_paused = engine.is_media_paused(media_id);
                        if !engine.wait_while_media_paused(media_id, &ctrl) {
                            return;
                        }
                        if was_paused {
                            frame_shown_at = Instant::now();
                        }

                        // Pre-decode the next frame while the current frame is on screen!
                        let (next_frame, next_delay) = match item {
                            Ok(pair) => {
                                decoded_this_pass = true;
                                pair
                            }
                            Err(err) => {
                                eprintln!("[rwall-core] animation frame decode error: {err}");
                                break;
                            }
                        };

                        // Sleep remaining time for the currently visible frame (scaled by playback speed).
                        let speed = f64::from(engine.media_speed(media_id));
                        let scaled_delay = Duration::from_secs_f64(
                            (current_delay.as_secs_f64() / speed).clamp(0.008, 2.0),
                        );
                        let elapsed = frame_shown_at.elapsed();
                        if let Some(rem) = scaled_delay.checked_sub(elapsed) {
                            ctrl.wait_timeout(rem);
                        }

                        // Re-check pause after sleeping.
                        if !engine.wait_while_media_paused(media_id, &ctrl) {
                            return;
                        }

                        let min_dt = engine.media_min_frame_interval(media_id);
                        if min_dt.is_none_or(|dt| last_published_at.elapsed() >= dt) {
                            if !engine.publish_anim_frame(media_id, next_frame) {
                                return;
                            }
                            last_published_at = Instant::now();
                        }
                        frame_shown_at = Instant::now();
                        current_delay = next_delay;
                    }

                    if decoded_this_pass {
                        empty_passes = 0;
                    } else {
                        empty_passes += 1;
                        if empty_passes >= 2 {
                            // Avoid 100% CPU busy-spin on truncated or corrupt animations.
                            break;
                        }
                        ctrl.wait_timeout(Duration::from_millis(100));
                    }
                }
            });
    }

    fn spawn_video_player(
        engine: Arc<Self>,
        media_id: u64,
        mut decoder: VideoDecoder,
        first_delay: Duration,
        ctrl: Arc<AnimControl>,
    ) {
        let _ = thread::Builder::new()
            .name(format!("rwall-video-{media_id}"))
            .spawn(move || {
                struct VideoExitGuard {
                    engine: Arc<Engine>,
                    media_id: u64,
                }
                impl Drop for VideoExitGuard {
                    fn drop(&mut self) {
                        self.engine.remove_animation_entry(self.media_id);
                    }
                }
                let _exit_guard = VideoExitGuard {
                    engine: Arc::clone(&engine),
                    media_id,
                };

                let mut current_delay = first_delay;
                let mut frame_shown_at = Instant::now();
                let mut last_published_at = Instant::now();

                loop {
                    if ctrl.is_stopped() {
                        return;
                    }

                    // If paused (Game Mode / fullscreen / manual), sleep BEFORE decoding
                    // the next frame so CPU + VA-API UVD stay at 0.0%.
                    if !engine.wait_while_media_paused(media_id, &ctrl) {
                        return;
                    }

                    let (next_frame, next_delay) = match decoder.next_frame() {
                        Ok(VideoStep::Frame(fb, dur)) => (fb, dur),
                        Ok(VideoStep::Eof) => {
                            if decoder.rewind().is_err() {
                                return;
                            }
                            match decoder.next_frame() {
                                Ok(VideoStep::Frame(fb, dur)) => (fb, dur),
                                _ => return,
                            }
                        }
                        Err(err) => {
                            eprintln!("[rwall-core] video decode error: {err}");
                            return;
                        }
                    };

                    let speed = f64::from(engine.media_speed(media_id));
                    let scaled_delay = Duration::from_secs_f64(
                        (current_delay.as_secs_f64() / speed).clamp(0.008, 2.0),
                    );
                    let elapsed = frame_shown_at.elapsed();
                    if let Some(rem) = scaled_delay.checked_sub(elapsed) {
                        ctrl.wait_timeout(rem);
                    }

                    if !engine.wait_while_media_paused(media_id, &ctrl) {
                        return;
                    }

                    let min_dt = engine.media_min_frame_interval(media_id);
                    if min_dt.is_none_or(|dt| last_published_at.elapsed() >= dt) {
                        if !engine.publish_anim_frame(media_id, next_frame) {
                            return;
                        }
                        last_published_at = Instant::now();
                    }
                    frame_shown_at = Instant::now();
                    current_delay = next_delay;
                }
            });
    }

    fn spawn_decoder_worker(engine: Arc<Self>) {
        let _ = thread::Builder::new()
            .name("rwall-decoder".to_string())
            .spawn(move || {
                enum PlaybackLaunch {
                    None,
                    Anim {
                        format: AnimFormat,
                        bytes: Arc<Vec<u8>>,
                        first_delay: Duration,
                    },
                    Video {
                        decoder: VideoDecoder,
                        first_delay: Duration,
                    },
                }

                loop {
                    let job = {
                        let mut q = engine.job_queue.lock().unwrap();
                        while q.pending.is_empty() {
                            q = engine.job_cv.wait(q).unwrap();
                        }
                        q.pending.remove(0)
                    };

                    let path_str = job.path.to_string_lossy().into_owned();

                    // Shared Media Pool: if another view is ALREADY playing this exact canonical file
                    // (e.g., Settings preview or multi-monitor mirror), reuse its FrameBuffer & media_id
                    // with ZERO duplicate FFmpeg/VA-API decoders and ZERO extra RAM!
                    let reused = {
                        let inner = engine.state.lock().unwrap();
                        inner.views.values().find_map(|v| {
                            if v.path.as_deref() == Some(path_str.as_str())
                                && v.media_id != 0
                                && let Some(ref f) = v.frame
                            {
                                return Some((
                                    Arc::clone(f),
                                    v.media_kind.clone(),
                                    v.media_id,
                                    v.is_animated,
                                    v.accent1,
                                    v.accent2,
                                ));
                            }
                            if v.overlay_path.as_deref() == Some(path_str.as_str())
                                && v.overlay_media_id != 0
                                && let Some(ref f) = v.overlay_frame
                            {
                                let (a1, a2) = extract_palette(f);
                                return Some((
                                    Arc::clone(f),
                                    "shared".to_string(),
                                    v.overlay_media_id,
                                    v.overlay_is_animated,
                                    a1,
                                    a2,
                                ));
                            }
                            None
                        })
                    };

                    let generation = engine.next_gen.fetch_add(1, Ordering::Relaxed);
                    let (first_frame, media_kind, media_id, is_animated, launch, anim_ctrl, accent1, accent2) =
                        if let Some((fb, kind, mid, anim, a1, a2)) = reused {
                            (fb, kind, mid, anim, PlaybackLaunch::None, None, a1, a2)
                        } else {
                            let opened = match open_media(&job.path) {
                                Ok(media) => media,
                                Err(err) => {
                                    eprintln!("[rwall-core] decode error (job {}): {err}", job.seq);
                                    continue;
                                }
                            };
                            let mid = engine.next_media_id.fetch_add(1, Ordering::Relaxed);
                            let (fb, kind, lnch) = match opened {
                                OpenedMedia::Static(fb) => (fb, "static".to_string(), PlaybackLaunch::None),
                                OpenedMedia::Animated {
                                    first_frame,
                                    first_delay,
                                    format,
                                    bytes,
                                } => (
                                    first_frame,
                                    format!("anim ({format:?})"),
                                    PlaybackLaunch::Anim {
                                        format,
                                        bytes,
                                        first_delay,
                                    },
                                ),
                                OpenedMedia::Video {
                                    first_frame,
                                    first_delay,
                                    decoder,
                                } => {
                                    let label = if decoder.is_hwaccel() {
                                        "video (VA-API)".to_string()
                                    } else {
                                        "video (CPU)".to_string()
                                    };
                                    (
                                        first_frame,
                                        label,
                                        PlaybackLaunch::Video {
                                            decoder,
                                            first_delay,
                                        },
                                    )
                                }
                            };
                            let (a1, a2) = if job.is_overlay {
                                ([0.45, 0.85, 1.0], [0.85, 0.55, 1.0])
                            } else {
                                extract_palette(&fb)
                            };
                            let anim = !matches!(lnch, PlaybackLaunch::None);
                            let ctrl = if anim { Some(AnimControl::new()) } else { None };
                            (fb, kind, mid, anim, lnch, ctrl, a1, a2)
                        };

                    let (callbacks, matched_any, state_to_save, sync_accent) = {
                        let mut inner = engine.state.lock().unwrap();
                        let mut cbs = Vec::new();
                        let mut matched = false;
                        let mut want_accent_sync = false;
                        for (&vid, view) in inner.views.iter_mut() {
                            let matches = if let Some(target_vid) = job.target_view_id {
                                vid == target_vid
                            } else if let Some(ref target_out) = job.target_output {
                                view.output_name.eq_ignore_ascii_case(target_out)
                            } else {
                                true
                            };

                            if matches {
                                matched = true;
                                if job.is_overlay {
                                    view.overlay_frame = Some(Arc::clone(&first_frame));
                                    view.overlay_path = Some(path_str.clone());
                                    view.overlay_fit = job.fit;
                                    view.overlay_blend = job.overlay_blend;
                                    view.overlay_opacity = job.overlay_opacity;
                                    view.overlay_media_id = media_id;
                                    view.overlay_gen = generation;
                                    view.overlay_is_animated = is_animated;
                                } else {
                                    view.frame = Some(Arc::clone(&first_frame));
                                    view.path = Some(path_str.clone());
                                    view.media_kind = media_kind.clone();
                                    view.fit = job.fit;
                                    view.transition = job.transition;
                                    view.media_id = media_id;
                                    view.generation = generation;
                                    view.is_animated = is_animated;
                                    view.accent1 = accent1;
                                    view.accent2 = accent2;
                                    if view.palette_sync_plasma && job.persist {
                                        want_accent_sync = true;
                                    }
                                }
                                if let Some(cb) = &view.callback {
                                    cbs.push(cb.clone());
                                }
                            }
                        }

                        if matched
                            && let Some(ctrl) = &anim_ctrl
                        {
                            inner.animations.insert(media_id, Arc::clone(ctrl));
                        }
                        inner.reap_orphan_animations();
                        engine.pause_cv.notify_all();

                        let to_save = if job.persist {
                            if job.is_overlay {
                                let mut dirty = false;
                                if let Some(ref target_out) = job.target_output {
                                    if let Some(entry) = inner.persistent.outputs.get_mut(target_out) {
                                        entry.overlay_path = Some(path_str);
                                        entry.overlay_blend = job.overlay_blend;
                                        entry.overlay_opacity = job.overlay_opacity;
                                        entry.overlay_fit = job.fit;
                                        dirty = true;
                                    }
                                } else if let Some(entry) = inner.persistent.default_wallpaper.as_mut() {
                                    entry.overlay_path = Some(path_str);
                                    entry.overlay_blend = job.overlay_blend;
                                    entry.overlay_opacity = job.overlay_opacity;
                                    entry.overlay_fit = job.fit;
                                    dirty = true;
                                }
                                dirty.then(|| inner.persistent.clone())
                            } else {
                                let prev = if let Some(ref target_out) = job.target_output {
                                    inner.persistent.outputs.get(target_out).cloned()
                                } else {
                                    inner.persistent.default_wallpaper.clone()
                                };
                                let saved = SavedOutput {
                                    path: path_str,
                                    fit: job.fit,
                                    effects: prev.as_ref().map(|s| s.effects).unwrap_or(0),
                                    effect_intensity: prev
                                        .as_ref()
                                        .map(|s| s.effect_intensity)
                                        .unwrap_or(0.75),
                                    speed: prev.as_ref().map(|s| s.speed).unwrap_or(1.0),
                                    overlay_path: prev.as_ref().and_then(|s| s.overlay_path.clone()),
                                    overlay_blend: prev
                                        .as_ref()
                                        .map(|s| s.overlay_blend)
                                        .unwrap_or_default(),
                                    overlay_opacity: prev
                                        .as_ref()
                                        .map(|s| s.overlay_opacity)
                                        .unwrap_or(0.85),
                                    overlay_fit: prev
                                        .as_ref()
                                        .map(|s| s.overlay_fit)
                                        .unwrap_or_default(),
                                };
                                if let Some(ref target_out) = job.target_output {
                                    inner.persistent.outputs.insert(target_out.clone(), saved);
                                } else {
                                    inner.persistent.default_wallpaper = Some(saved);
                                }
                                Some(inner.persistent.clone())
                            }
                        } else {
                            None
                        };

                        (cbs, matched, to_save, want_accent_sync.then_some(accent1))
                    };

                    if let Some(snapshot) = state_to_save {
                        snapshot.save();
                    }
                    if let Some(rgb) = sync_accent {
                        sync_plasma_accent_color(rgb);
                    }
                    for cb in callbacks {
                        cb.invoke();
                    }

                    if matched_any && let Some(ctrl) = anim_ctrl {
                        match launch {
                            PlaybackLaunch::None => {}
                            PlaybackLaunch::Anim {
                                format,
                                bytes,
                                first_delay,
                            } => {
                                Self::spawn_animation_player(
                                    Arc::clone(&engine),
                                    media_id,
                                    format,
                                    bytes,
                                    first_delay,
                                    ctrl,
                                );
                            }
                            PlaybackLaunch::Video {
                                decoder,
                                first_delay,
                            } => {
                                Self::spawn_video_player(
                                    Arc::clone(&engine),
                                    media_id,
                                    decoder,
                                    first_delay,
                                    ctrl,
                                );
                            }
                        }
                    }
                }
            });
    }

    fn spawn_ipc_server(engine: Arc<Self>) {
        let _ = thread::Builder::new()
            .name("rwall-ipc".to_string())
            .spawn(move || {
                let path = socket_path();
                if let Some(parent) = path.parent() {
                    use std::os::unix::fs::{DirBuilderExt, MetadataExt};
                    if !parent.exists() {
                        let _ = std::fs::DirBuilder::new()
                            .recursive(true)
                            .mode(0o700)
                            .create(parent);
                    }
                    if let Ok(meta) = std::fs::symlink_metadata(parent) {
                        let my_uid = rwall_ipc::current_uid();
                        if !meta.file_type().is_dir() || (my_uid != 0 && meta.uid() != my_uid) {
                            eprintln!(
                                "[rwall-core] refusing unsafe IPC socket directory {}",
                                parent.display()
                            );
                            return;
                        }
                    }
                }
                let mut warned_busy = false;

                let listener = loop {
                    if path.exists() {
                        if UnixStream::connect(&path).is_err() {
                            let _ = std::fs::remove_file(&path);
                        } else {
                            if !warned_busy {
                                eprintln!(
                                    "[rwall-core] waiting for existing instance on {} to exit...",
                                    path.display()
                                );
                                warned_busy = true;
                            }
                            thread::sleep(Duration::from_millis(500));
                            continue;
                        }
                    }

                    match UnixListener::bind(&path) {
                        Ok(l) => {
                            // Restrict IPC socket to current user only (0600)
                            let _ = std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600));
                            break l;
                        }
                        Err(e) => {
                            eprintln!("[rwall-core] failed to bind {}: {e}", path.display());
                            thread::sleep(Duration::from_secs(1));
                        }
                    }
                };

                let active_clients = Arc::new(AtomicUsize::new(0));
                const MAX_CONCURRENT_IPC_CLIENTS: usize = 8;

                for stream in listener.incoming() {
                    let Ok(stream) = stream else {
                        continue;
                    };
                    if active_clients.fetch_add(1, Ordering::AcqRel) >= MAX_CONCURRENT_IPC_CLIENTS {
                        active_clients.fetch_sub(1, Ordering::AcqRel);
                        drop(stream);
                        continue;
                    }
                    let engine_ref = Arc::clone(&engine);
                    let clients_ref = Arc::clone(&active_clients);
                    if thread::Builder::new()
                        .name("rwall-ipc-conn".to_string())
                        .spawn(move || {
                            handle_client(stream, &engine_ref);
                            clients_ref.fetch_sub(1, Ordering::AcqRel);
                        })
                        .is_err()
                    {
                        active_clients.fetch_sub(1, Ordering::AcqRel);
                    }
                }
            });
    }
}

fn handle_client(stream: UnixStream, engine: &Engine) {
    const MAX_IPC_LINE_BYTES: u64 = 64 * 1024;
    let _ = stream.set_read_timeout(Some(Duration::from_secs(5)));
    let _ = stream.set_write_timeout(Some(Duration::from_secs(5)));
    let Ok(mut writer) = stream.try_clone() else {
        return;
    };
    let mut reader = BufReader::new(stream);
    let mut buf = Vec::with_capacity(1024);
    loop {
        buf.clear();
        let read_res = reader
            .by_ref()
            .take(MAX_IPC_LINE_BYTES + 1)
            .read_until(b'\n', &mut buf);
        let Ok(n) = read_res else {
            break;
        };
        if n == 0 {
            break;
        }
        if (buf.len() as u64) > MAX_IPC_LINE_BYTES {
            let err_resp = Response::Error {
                message: "IPC request exceeds 64 KiB limit".to_string(),
            };
            if let Ok(mut json) = serde_json::to_string(&err_resp) {
                json.push('\n');
                let _ = writer.write_all(json.as_bytes());
                let _ = writer.flush();
            }
            break;
        }
        let line = String::from_utf8_lossy(&buf);
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        let resp = match serde_json::from_str::<Request>(trimmed) {
            Ok(req) => engine.handle_request(req),
            Err(e) => Response::Error {
                message: format!("invalid request: {e}"),
            },
        };
        if let Ok(mut json) = serde_json::to_string(&resp) {
            json.push('\n');
            if writer.write_all(json.as_bytes()).is_err() {
                break;
            }
            let _ = writer.flush();
        }
    }
}
