#pragma once

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void (*RWallNotifyCallback)(void *user_data);
typedef void (*RWallDropCallback)(void *user_data);

typedef struct RWallRenderState {
    uint64_t media_id;
    uint64_t generation;
    const uint8_t *data;
    uint32_t width;
    uint32_t height;
    uint32_t format;                 /* 0 = RGBA8, 1 = YUV420P (Y+U+V), 2 = NV12 (Y+UV) */
    uint32_t color_flags;            /* bit0: full_range, bit1: bt601 (0 = bt709) */
    uint32_t fit_mode;               /* 0 = Cover, 1 = Contain, 2 = Stretch, 3 = Center */
    uint32_t effect_mask;            /* bit0..15 combinable GPU effects */
    float effect_intensity;          /* 0.0 .. 1.0 */
    float audio_bands[16];           /* 16-band logarithmic FFT (0.0 .. 1.5) */
    float audio_peaks[16];           /* 16-band gravity peak-hold levels */
    float audio_presence;            /* 0.0 .. 1.0 smooth music presence fade */
    uint8_t audio_enabled;
    uint32_t fx_audio_mask;          /* bits 0..13: which visual effects react to music */
    float fx_audio_strength;         /* 0.0 .. 2.0 effect audio reactivity strength */
    float eq_opacity;                /* 0.0 .. 1.0 */
    float circle_opacity;            /* 0.0 .. 1.0 */
    uint8_t viz_apply_effects;       /* 0 = overlay after FX, 1 = processed by GPU FX */
    uint32_t viz_color_mode;         /* 0 = white, 1 = auto palette, 2 = custom, 3 = rainbow */
    float viz_custom_color[3];       /* RGB 0.0 .. 1.0 */
    float circle_x;                  /* 0.05 .. 0.95 */
    float circle_y;                  /* 0.05 .. 0.95 */
    float circle_scale;              /* 0.35 .. 2.2 */
    float eq_scale;                  /* 0.3 .. 3.0 */
    uint32_t circle_style;           /* 0 = wave, 1 = radial bars, 2 = wave + shockwave */
    uint32_t eq_style;               /* 0 = bars+peaks, 1 = retro LED, 2 = smooth wave */
    float eq_offset_y;               /* 0 .. 200 px bottom offset (above taskbar) */
    uint8_t eq_mirror;               /* 0 = left-to-right, 1 = symmetric mirrored */
    uint32_t eq_color_mode;          /* 0 = white, 1 = auto palette, 2 = custom, 3 = rainbow */
    float eq_custom_color[3];        /* RGB 0.0 .. 1.0 */
    float accent1[3];                /* Dominant wallpaper accent RGB */
    float accent2[3];                /* Secondary wallpaper accent RGB */
    uint32_t transition_type;        /* 0 = None, 1 = Fade, 2 = Wipe, 3 = Grow, 4 = Wave, 5 = Pixelate */
    float transition_duration_sec;
    float transition_angle_rad;
    uint8_t paused;
    uint8_t is_animated;
    void *handle;                    /* Pass to rwall_release_frame() */
} RWallRenderState;

typedef struct RWallOverlayState {
    uint64_t generation;
    const uint8_t *data;
    uint32_t width;
    uint32_t height;
    uint32_t format;                 /* 0 = RGBA8, 1 = YUV420P, 2 = NV12 */
    uint32_t color_flags;
    uint32_t fit_mode;
    uint32_t blend_mode;             /* 0 = Screen, 1 = Add, 2 = Alpha, 3 = Multiply, 4 = Overlay */
    float opacity;                   /* 0.0 .. 1.0 */
    void *handle;                    /* Pass to rwall_release_frame() */
} RWallOverlayState;

uint64_t rwall_register_view(
    const char *output_name,
    RWallNotifyCallback notify_cb,
    RWallDropCallback drop_cb,
    void *user_data
);

void rwall_unregister_view(uint64_t view_id);

int32_t rwall_set_wallpaper(
    uint64_t view_id,
    const char *path,
    uint32_t transition_type,
    float duration_sec,
    float angle_deg,
    uint32_t fit_mode
);

int32_t rwall_set_wallpaper_ex(
    uint64_t view_id,
    const char *path,
    uint32_t transition_type,
    float duration_sec,
    float angle_deg,
    uint32_t fit_mode,
    uint8_t persist
);

void rwall_set_effects(uint64_t view_id, uint32_t effects_mask, float intensity);

int32_t rwall_set_overlay(
    uint64_t view_id,
    const char *path,
    uint32_t blend_mode,
    float opacity,
    uint32_t fit_mode
);

void rwall_set_overlay_params(uint64_t view_id, uint32_t blend_mode, float opacity);

void rwall_clear_overlay(uint64_t view_id);

uint8_t rwall_acquire_overlay(uint64_t view_id, RWallOverlayState *out_state);

int32_t rwall_set_playlist(
    uint64_t view_id,
    const char *dir,
    uint64_t interval_sec,
    uint8_t shuffle,
    uint32_t transition_type,
    float duration_sec,
    float angle_deg,
    uint32_t fit_mode
);

int32_t rwall_playlist_step(int32_t delta);

void rwall_set_audio(uint64_t view_id, uint8_t enabled, float sensitivity);

void rwall_set_audio_backend(uint8_t alsa_mode, const char *alsa_device);

void rwall_set_ambient_active(uint8_t active);

void rwall_push_ambient_audio(const float *mono_samples, uint32_t sample_count, float volume);

void rwall_set_fx_audio(uint64_t view_id, uint32_t mask, float strength);

void rwall_set_audio_viz(uint64_t view_id, float eq_opacity, float circle_opacity, uint8_t apply_effects);

void rwall_set_viz_style(
    uint64_t view_id,
    uint32_t color_mode,
    float r,
    float g,
    float b,
    float circle_x,
    float circle_y,
    float circle_scale,
    float eq_scale,
    uint32_t circle_style,
    uint32_t eq_style,
    float eq_offset_y,
    uint8_t eq_mirror,
    uint32_t eq_color_mode,
    float eq_r,
    float eq_g,
    float eq_b
);

void rwall_set_palette_sync(uint64_t view_id, uint8_t enabled);

void rwall_set_view_pause_policy(uint64_t view_id, uint8_t gamemode, uint8_t lockscreen, uint8_t battery);

void rwall_set_speed(uint64_t view_id, float speed);

void rwall_set_fps_limit(uint64_t view_id, uint32_t fps_limit);

void rwall_set_paused(uint8_t paused, const char *reason);

uint8_t rwall_is_paused(uint64_t view_id);

uint8_t rwall_acquire_frame(uint64_t view_id, RWallRenderState *out_state);

void rwall_release_frame(void *handle);

void rwall_free_string(char *ptr);
char *rwall_profiles_get_json(void);
int32_t rwall_profile_save_json(const char *name, const char *profile_json);
int32_t rwall_profile_load(const char *name, const char *output);
int32_t rwall_profile_delete(const char *name);
int32_t rwall_day_night_set_json(const char *schedule_json);
char *rwall_pack_export_json(
    const char *dest_path,
    const char *name,
    const char *profile_json,
    const char *custom_shader,
    const char *ui_config_json
);
char *rwall_pack_import_json(const char *src_path, uint8_t apply_now);
int32_t rwall_generate_thumbnail(const char *src_path, const char *dst_jpg_path, uint32_t max_dim);
void rwall_set_hwaccel(uint8_t enabled);

#ifdef __cplusplus
}
#endif
