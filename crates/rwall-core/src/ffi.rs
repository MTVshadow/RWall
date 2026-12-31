use crate::decoder::{FrameBuffer, generate_thumbnail};
use crate::engine::{DropCallback, Engine, NotifyCallback, TransitionSpec};
use crate::profiles::{DayNightSchedule, SavedProfile};
use rwall_ipc::{BlendMode, FitMode, TransitionKind, VizColorMode};
use std::ffi::{CStr, CString, c_char, c_void};
use std::panic::catch_unwind;
use std::path::{Path, PathBuf};
use std::sync::Arc;

fn into_c_string(s: String) -> *mut c_char {
    CString::new(s.replace('\0', ""))
        .map(CString::into_raw)
        .unwrap_or(std::ptr::null_mut())
}

#[repr(C)]
pub struct RWallRenderState {
    pub media_id: u64,
    pub generation: u64,
    pub data: *const u8,
    pub width: u32,
    pub height: u32,
    pub format: u32,
    pub color_flags: u32,
    pub fit_mode: u32,
    pub effect_mask: u32,
    pub effect_intensity: f32,
    pub audio_bands: [f32; 16],
    pub audio_peaks: [f32; 16],
    pub audio_presence: f32,
    pub audio_enabled: u8,
    pub fx_audio_mask: u32,
    pub fx_audio_strength: f32,
    pub eq_opacity: f32,
    pub circle_opacity: f32,
    pub viz_apply_effects: u8,
    pub viz_color_mode: u32,
    pub viz_custom_color: [f32; 3],
    pub circle_x: f32,
    pub circle_y: f32,
    pub circle_scale: f32,
    pub eq_scale: f32,
    pub circle_style: u32,
    pub eq_style: u32,
    pub eq_offset_y: f32,
    pub eq_mirror: u8,
    pub eq_color_mode: u32,
    pub eq_custom_color: [f32; 3],
    pub accent1: [f32; 3],
    pub accent2: [f32; 3],
    pub transition_type: u32,
    pub transition_duration_sec: f32,
    pub transition_angle_rad: f32,
    pub paused: u8,
    pub is_animated: u8,
    pub handle: *mut c_void,
}

#[repr(C)]
pub struct RWallOverlayState {
    pub generation: u64,
    pub data: *const u8,
    pub width: u32,
    pub height: u32,
    pub format: u32,
    pub color_flags: u32,
    pub fit_mode: u32,
    pub blend_mode: u32,
    pub opacity: f32,
    pub handle: *mut c_void,
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_register_view(
    output_name: *const c_char,
    notify_cb: Option<NotifyCallback>,
    drop_cb: Option<DropCallback>,
    user_data: *mut c_void,
) -> u64 {
    catch_unwind(|| {
        let name = if output_name.is_null() {
            "default".to_string()
        } else {
            unsafe { CStr::from_ptr(output_name) }
                .to_string_lossy()
                .into_owned()
        };
        Engine::global().register_view(name, notify_cb, drop_cb, user_data)
    })
    .unwrap_or(0)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_unregister_view(view_id: u64) {
    let _ = catch_unwind(|| {
        Engine::global().unregister_view(view_id);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_wallpaper(
    view_id: u64,
    path: *const c_char,
    transition_type: u32,
    duration_sec: f32,
    angle_deg: f32,
    fit_mode: u32,
) -> i32 {
    rwall_set_wallpaper_ex(view_id, path, transition_type, duration_sec, angle_deg, fit_mode, 1)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_wallpaper_ex(
    view_id: u64,
    path: *const c_char,
    transition_type: u32,
    duration_sec: f32,
    angle_deg: f32,
    fit_mode: u32,
    persist: u8,
) -> i32 {
    catch_unwind(|| {
        if path.is_null() {
            return -1;
        }
        let path_str = unsafe { CStr::from_ptr(path) }
            .to_string_lossy()
            .into_owned();
        if path_str.is_empty() {
            return -1;
        }
        let kind = match transition_type {
            0 => TransitionKind::None,
            1 => TransitionKind::Fade,
            2 => TransitionKind::Wipe,
            3 => TransitionKind::Grow,
            4 => TransitionKind::Wave,
            5 => TransitionKind::Pixelate,
            _ => TransitionKind::Fade,
        };
        let fit = match fit_mode {
            0 => FitMode::Cover,
            1 => FitMode::Contain,
            2 => FitMode::Stretch,
            3 => FitMode::Center,
            _ => FitMode::Cover,
        };
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        let spec = TransitionSpec {
            kind,
            duration_sec: duration_sec.clamp(0.0, 30.0),
            angle_rad: angle_deg.to_radians(),
        };
        match Engine::global().enqueue_set_wallpaper(
            target_view,
            None,
            PathBuf::from(path_str),
            spec,
            fit,
            persist != 0,
        ) {
            Ok(()) => 0,
            Err(_) => -2,
        }
    })
    .unwrap_or(-3)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_effects(view_id: u64, effects_mask: u32, intensity: f32) {
    let _ = catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        Engine::global().set_effects(target_view, None, effects_mask, intensity, false);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_playlist(
    view_id: u64,
    dir: *const c_char,
    interval_sec: u64,
    shuffle: u8,
    transition_type: u32,
    duration_sec: f32,
    angle_deg: f32,
    fit_mode: u32,
) -> i32 {
    catch_unwind(|| {
        let engine = Engine::global();
        let output = if view_id == 0 {
            None
        } else {
            engine.view_output_name(view_id)
        };
        if dir.is_null() {
            engine.stop_playlist(output, false);
            return 0;
        }
        let dir_str = unsafe { CStr::from_ptr(dir) }.to_string_lossy().into_owned();
        if dir_str.is_empty() {
            engine.stop_playlist(output, false);
            return 0;
        }
        let kind = match transition_type {
            0 => TransitionKind::None,
            1 => TransitionKind::Fade,
            2 => TransitionKind::Wipe,
            3 => TransitionKind::Grow,
            4 => TransitionKind::Wave,
            5 => TransitionKind::Pixelate,
            _ => TransitionKind::Fade,
        };
        let fit = match fit_mode {
            0 => FitMode::Cover,
            1 => FitMode::Contain,
            2 => FitMode::Stretch,
            3 => FitMode::Center,
            _ => FitMode::Cover,
        };
        let spec = TransitionSpec {
            kind,
            duration_sec: duration_sec.clamp(0.0, 30.0),
            angle_rad: angle_deg.to_radians(),
        };
        match engine.start_playlist(
            PathBuf::from(dir_str),
            interval_sec,
            shuffle != 0,
            spec,
            fit,
            output,
            true,
            false,
        ) {
            Ok(_) => 0,
            Err(_) => -2,
        }
    })
    .unwrap_or(-3)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_playlist_step(delta: i32) -> i32 {
    catch_unwind(|| match Engine::global().step_playlist(delta as isize) {
        Ok(_) => 0,
        Err(_) => -1,
    })
    .unwrap_or(-2)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_audio(view_id: u64, enabled: u8, sensitivity: f32) {
    let _ = catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        Engine::global().set_audio_reactive(target_view, enabled != 0, sensitivity, false);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_audio_backend(alsa_mode: u8, alsa_device: *const c_char) {
    let _ = catch_unwind(|| {
        let dev = if alsa_device.is_null() {
            String::new()
        } else {
            unsafe { CStr::from_ptr(alsa_device) }
                .to_string_lossy()
                .into_owned()
        };
        Engine::global().set_audio_backend(alsa_mode != 0, &dev, false);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_ambient_active(active: u8) {
    let _ = catch_unwind(|| {
        Engine::global().set_ambient_active(active != 0);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_push_ambient_audio(
    mono_samples: *const f32,
    sample_count: u32,
    volume: f32,
) {
    let _ = catch_unwind(|| {
        if mono_samples.is_null() || sample_count == 0 {
            return;
        }
        let len = (sample_count as usize).min(65536);
        let slice = unsafe { std::slice::from_raw_parts(mono_samples, len) };
        Engine::global().push_ambient_pcm(slice, volume);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_fx_audio(view_id: u64, mask: u32, strength: f32) {
    let _ = catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        Engine::global().set_fx_audio(target_view, mask, strength, false);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_audio_viz(
    view_id: u64,
    eq_opacity: f32,
    circle_opacity: f32,
    apply_effects: u8,
) {
    let _ = catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        Engine::global().set_audio_viz(
            target_view,
            eq_opacity,
            circle_opacity,
            apply_effects != 0,
            false,
        );
    });
}

#[unsafe(no_mangle)]
#[allow(clippy::too_many_arguments)]
pub extern "C" fn rwall_set_viz_style(
    view_id: u64,
    color_mode: u32,
    r: f32,
    g: f32,
    b: f32,
    circle_x: f32,
    circle_y: f32,
    circle_scale: f32,
    eq_scale: f32,
    circle_style: u32,
    eq_style: u32,
    eq_offset_y: f32,
    eq_mirror: u8,
    eq_color_mode: u32,
    eq_r: f32,
    eq_g: f32,
    eq_b: f32,
) {
    let _ = catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        Engine::global().set_viz_style(
            target_view,
            VizColorMode::from_u32(color_mode),
            [r, g, b],
            circle_x,
            circle_y,
            circle_scale,
            eq_scale,
            circle_style,
            eq_style,
            eq_offset_y,
            eq_mirror != 0,
            VizColorMode::from_u32(eq_color_mode),
            [eq_r, eq_g, eq_b],
            false,
        );
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_palette_sync(view_id: u64, enabled: u8) {
    let _ = catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        Engine::global().set_palette_sync(target_view, enabled != 0, false);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_view_pause_policy(
    view_id: u64,
    gamemode: u8,
    lockscreen: u8,
    battery: u8,
) {
    let _ = catch_unwind(|| {
        if view_id != 0 {
            Engine::global().set_view_pause_policy(
                view_id,
                gamemode != 0,
                lockscreen != 0,
                battery != 0,
            );
        }
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_speed(view_id: u64, speed: f32) {
    let _ = catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        Engine::global().set_speed(target_view, None, speed, false);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_fps_limit(view_id: u64, fps_limit: u32) {
    let _ = catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        Engine::global().set_fps_limit(target_view, fps_limit);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_paused(paused: u8, reason: *const c_char) {
    let _ = catch_unwind(|| {
        let reason_str = if reason.is_null() {
            "manual".to_string()
        } else {
            unsafe { CStr::from_ptr(reason) }
                .to_string_lossy()
                .into_owned()
        };
        Engine::global().set_paused(paused != 0, reason_str);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_is_paused(view_id: u64) -> u8 {
    catch_unwind(|| u8::from(Engine::global().is_view_paused(view_id))).unwrap_or(0)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_acquire_frame(view_id: u64, out_state: *mut RWallRenderState) -> u8 {
    catch_unwind(|| {
        if out_state.is_null() {
            return 0;
        }
        let Some(snap) = Engine::global().acquire_frame(view_id) else {
            return 0;
        };
        let raw_ptr = snap.frame.data.as_ptr();
        let width = snap.frame.width;
        let height = snap.frame.height;
        let format = snap.frame.format as u32;
        let color_flags = snap.frame.color_flags;
        let handle = Arc::into_raw(snap.frame) as *mut c_void;

        unsafe {
            *out_state = RWallRenderState {
                media_id: snap.media_id,
                generation: snap.generation,
                data: raw_ptr,
                width,
                height,
                format,
                color_flags,
                fit_mode: snap.fit.as_u32(),
                effect_mask: snap.effects,
                effect_intensity: snap.effect_intensity,
                audio_bands: snap.audio_bands,
                audio_peaks: snap.audio_peaks,
                audio_presence: snap.audio_presence,
                audio_enabled: u8::from(snap.audio_enabled),
                fx_audio_mask: snap.fx_audio_mask,
                fx_audio_strength: snap.fx_audio_strength,
                eq_opacity: snap.eq_opacity,
                circle_opacity: snap.circle_opacity,
                viz_apply_effects: u8::from(snap.viz_apply_effects),
                viz_color_mode: snap.viz_color_mode,
                viz_custom_color: snap.viz_custom_color,
                circle_x: snap.circle_x,
                circle_y: snap.circle_y,
                circle_scale: snap.circle_scale,
                eq_scale: snap.eq_scale,
                circle_style: snap.circle_style,
                eq_style: snap.eq_style,
                eq_offset_y: snap.eq_offset_y,
                eq_mirror: u8::from(snap.eq_mirror),
                eq_color_mode: snap.eq_color_mode,
                eq_custom_color: snap.eq_custom_color,
                accent1: snap.accent1,
                accent2: snap.accent2,
                transition_type: snap.transition.kind.as_u32(),
                transition_duration_sec: snap.transition.duration_sec,
                transition_angle_rad: snap.transition.angle_rad,
                paused: u8::from(snap.paused),
                is_animated: u8::from(snap.is_animated),
                handle,
            };
        }
        1
    })
    .unwrap_or(0)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_overlay(
    view_id: u64,
    path: *const c_char,
    blend_mode: u32,
    opacity: f32,
    fit_mode: u32,
) -> i32 {
    catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        if path.is_null() {
            Engine::global().clear_overlay(target_view, None, false);
            return 0;
        }
        let path_str = unsafe { CStr::from_ptr(path) }.to_string_lossy().into_owned();
        if path_str.is_empty() {
            Engine::global().clear_overlay(target_view, None, false);
            return 0;
        }
        let blend = BlendMode::from_u32(blend_mode);
        let fit = match fit_mode {
            0 => FitMode::Cover,
            1 => FitMode::Contain,
            2 => FitMode::Stretch,
            3 => FitMode::Center,
            _ => FitMode::Cover,
        };
        match Engine::global().enqueue_set_overlay(
            target_view,
            None,
            PathBuf::from(path_str),
            blend,
            opacity,
            fit,
            false,
        ) {
            Ok(()) => 0,
            Err(_) => -2,
        }
    })
    .unwrap_or(-3)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_overlay_params(view_id: u64, blend_mode: u32, opacity: f32) {
    let _ = catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        Engine::global().set_overlay_params(target_view, None, BlendMode::from_u32(blend_mode), opacity);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_clear_overlay(view_id: u64) {
    let _ = catch_unwind(|| {
        let target_view = if view_id == 0 { None } else { Some(view_id) };
        Engine::global().clear_overlay(target_view, None, false);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_acquire_overlay(view_id: u64, out_state: *mut RWallOverlayState) -> u8 {
    catch_unwind(|| {
        if out_state.is_null() {
            return 0;
        }
        let Some(snap) = Engine::global().acquire_overlay(view_id) else {
            return 0;
        };
        let raw_ptr = snap.frame.data.as_ptr();
        let width = snap.frame.width;
        let height = snap.frame.height;
        let format = snap.frame.format as u32;
        let color_flags = snap.frame.color_flags;
        let handle = Arc::into_raw(snap.frame) as *mut c_void;

        unsafe {
            *out_state = RWallOverlayState {
                generation: snap.generation,
                data: raw_ptr,
                width,
                height,
                format,
                color_flags,
                fit_mode: snap.fit.as_u32(),
                blend_mode: snap.blend.as_u32(),
                opacity: snap.opacity,
                handle,
            };
        }
        1
    })
    .unwrap_or(0)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_release_frame(handle: *mut c_void) {
    let _ = catch_unwind(|| {
        if !handle.is_null() {
            unsafe {
                let _ = Arc::from_raw(handle as *const FrameBuffer);
            }
        }
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_free_string(ptr: *mut c_char) {
    let _ = catch_unwind(|| {
        if !ptr.is_null() {
            unsafe {
                let _ = CString::from_raw(ptr);
            }
        }
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_profiles_get_json() -> *mut c_char {
    catch_unwind(|| into_c_string(Engine::global().profiles_store_json()))
        .unwrap_or(std::ptr::null_mut())
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_profile_save_json(
    name: *const c_char,
    profile_json: *const c_char,
) -> i32 {
    catch_unwind(|| {
        if name.is_null() || profile_json.is_null() {
            return -1;
        }
        let name_str = unsafe { CStr::from_ptr(name) }.to_string_lossy().into_owned();
        let json_str = unsafe { CStr::from_ptr(profile_json) }.to_string_lossy();
        let Ok(profile) = serde_json::from_str::<SavedProfile>(&json_str) else {
            return -2;
        };
        match Engine::global().save_profile_data(name_str, profile) {
            Ok(_) => 0,
            Err(_) => -3,
        }
    })
    .unwrap_or(-4)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_profile_load(name: *const c_char, output: *const c_char) -> i32 {
    catch_unwind(|| {
        if name.is_null() {
            return -1;
        }
        let name_str = unsafe { CStr::from_ptr(name) }.to_string_lossy();
        let out_opt = if output.is_null() {
            None
        } else {
            let s = unsafe { CStr::from_ptr(output) }.to_string_lossy().into_owned();
            if s.is_empty() { None } else { Some(s) }
        };
        match Engine::global().load_profile(&name_str, out_opt) {
            Ok(_) => 0,
            Err(_) => -2,
        }
    })
    .unwrap_or(-3)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_profile_delete(name: *const c_char) -> i32 {
    catch_unwind(|| {
        if name.is_null() {
            return -1;
        }
        let name_str = unsafe { CStr::from_ptr(name) }.to_string_lossy();
        match Engine::global().delete_profile(&name_str) {
            Ok(_) => 0,
            Err(_) => -2,
        }
    })
    .unwrap_or(-3)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_day_night_set_json(schedule_json: *const c_char) -> i32 {
    catch_unwind(|| {
        if schedule_json.is_null() {
            return -1;
        }
        let json_str = unsafe { CStr::from_ptr(schedule_json) }.to_string_lossy();
        let Ok(sched) = serde_json::from_str::<DayNightSchedule>(&json_str) else {
            return -2;
        };
        let _ = Engine::global().set_day_night_schedule(sched);
        0
    })
    .unwrap_or(-3)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_pack_export_json(
    dest_path: *const c_char,
    name: *const c_char,
    profile_json: *const c_char,
    custom_shader: *const c_char,
    ui_config_json: *const c_char,
) -> *mut c_char {
    catch_unwind(|| {
        if dest_path.is_null() {
            return into_c_string(serde_json::json!({"ok": false, "error": "missing path"}).to_string());
        }
        let dest = unsafe { CStr::from_ptr(dest_path) }.to_string_lossy();
        let name_opt = if name.is_null() {
            None
        } else {
            let s = unsafe { CStr::from_ptr(name) }.to_string_lossy().into_owned();
            if s.trim().is_empty() { None } else { Some(s) }
        };
        let prof_opt = if profile_json.is_null() {
            None
        } else {
            let s = unsafe { CStr::from_ptr(profile_json) }.to_string_lossy();
            serde_json::from_str::<SavedProfile>(&s).ok()
        };
        let shader_opt = if custom_shader.is_null() {
            None
        } else {
            let s = unsafe { CStr::from_ptr(custom_shader) }.to_string_lossy().into_owned();
            if s.trim().is_empty() { None } else { Some(s) }
        };
        let ui_val = if ui_config_json.is_null() {
            serde_json::Value::Null
        } else {
            let s = unsafe { CStr::from_ptr(ui_config_json) }.to_string_lossy();
            serde_json::from_str::<serde_json::Value>(&s).unwrap_or(serde_json::Value::Null)
        };
        match Engine::global().export_pack(
            Path::new(dest.as_ref()),
            name_opt.as_deref(),
            None,
            prof_opt,
            shader_opt.as_deref(),
            ui_val,
        ) {
            Ok(saved) => into_c_string(
                serde_json::json!({"ok": true, "path": saved.to_string_lossy()}).to_string(),
            ),
            Err(e) => into_c_string(serde_json::json!({"ok": false, "error": e}).to_string()),
        }
    })
    .unwrap_or(std::ptr::null_mut())
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_pack_import_json(src_path: *const c_char, apply_now: u8) -> *mut c_char {
    catch_unwind(|| {
        if src_path.is_null() {
            return into_c_string(serde_json::json!({"ok": false, "error": "missing path"}).to_string());
        }
        let src = unsafe { CStr::from_ptr(src_path) }.to_string_lossy();
        match Engine::global().import_pack(Path::new(src.as_ref()), None, apply_now != 0) {
            Ok(imp) => into_c_string(
                serde_json::json!({
                    "ok": true,
                    "name": imp.name,
                    "profile": imp.profile,
                    "custom_shader": imp.custom_shader,
                    "ui_config": imp.ui_config,
                    "extract_dir": imp.extract_dir,
                })
                .to_string(),
            ),
            Err(e) => into_c_string(serde_json::json!({"ok": false, "error": e}).to_string()),
        }
    })
    .unwrap_or(std::ptr::null_mut())
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_generate_thumbnail(
    src_path: *const c_char,
    dst_jpg_path: *const c_char,
    max_dim: u32,
) -> i32 {
    catch_unwind(|| {
        if src_path.is_null() || dst_jpg_path.is_null() {
            return -1;
        }
        let src = unsafe { CStr::from_ptr(src_path) }.to_string_lossy();
        let dst = unsafe { CStr::from_ptr(dst_jpg_path) }.to_string_lossy();
        match generate_thumbnail(Path::new(src.as_ref()), Path::new(dst.as_ref()), max_dim) {
            Ok(()) => 0,
            Err(_) => -2,
        }
    })
    .unwrap_or(-3)
}

#[unsafe(no_mangle)]
pub extern "C" fn rwall_set_hwaccel(enabled: u8) {
    let _ = catch_unwind(|| {
        crate::video::set_hwaccel_enabled(enabled != 0);
    });
}
