pub mod audio;
pub mod decoder;
pub mod engine;
pub mod ffi;
pub mod pack;
pub mod palette;
pub mod playlist;
pub mod profiles;
pub mod state;
pub mod video;

#[cfg(test)]
mod tests {
    use crate::decoder::{FrameBuffer, PixelFormat, decode_static_image};
    use crate::engine::{Engine, TransitionSpec};
    use image::codecs::gif::GifEncoder;
    use image::{Delay, Frame, ImageBuffer, Rgba};
    use rwall_ipc::{FitMode, Request, Response, TransitionKind};
    use std::fs::File;
    use std::sync::Arc;
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::time::{Duration, Instant};

    #[test]
    fn decode_and_deliver_static_png() {
        let tmp = std::env::temp_dir().join("rwall_test_wall.png");
        let img = ImageBuffer::from_fn(64, 32, |x, y| {
            Rgba([(x * 4) as u8, (y * 8) as u8, 128, 255])
        });
        img.save(&tmp).expect("save test png");

        let fb: Arc<FrameBuffer> = decode_static_image(&tmp).expect("decode test png");
        assert_eq!(fb.width, 64);
        assert_eq!(fb.height, 32);
        assert_eq!(fb.format, PixelFormat::Rgba8);
        assert_eq!(fb.data.len(), 64 * 32 * 4);

        let engine = Engine::new_isolated();
        let hits = Box::new(AtomicUsize::new(0));
        let hits_ptr = Box::into_raw(hits);

        extern "C" fn on_notify(ptr: *mut std::ffi::c_void) {
            let counter = unsafe { &*(ptr as *const AtomicUsize) };
            counter.fetch_add(1, Ordering::SeqCst);
        }

        let vid = engine.register_view(
            "DP-1".to_string(),
            Some(on_notify),
            None,
            hits_ptr as *mut std::ffi::c_void,
        );

        engine
            .enqueue_set_wallpaper(
                Some(vid),
                None,
                tmp.clone(),
                TransitionSpec {
                    kind: TransitionKind::Wave,
                    duration_sec: 0.6,
                    angle_rad: 0.5,
                },
                FitMode::Cover,
                false,
            )
            .expect("enqueue");

        let deadline = Instant::now() + Duration::from_secs(3);
        while unsafe { &*hits_ptr }.load(Ordering::SeqCst) == 0 {
            assert!(Instant::now() < deadline, "timed out waiting for decode");
            std::thread::sleep(Duration::from_millis(5));
        }

        let snap = engine.acquire_frame(vid).expect("frame should exist");
        assert_eq!(snap.frame.width, 64);
        assert_eq!(snap.frame.height, 32);
        assert_eq!(snap.transition.kind, TransitionKind::Wave);
        assert!(!snap.paused);
        assert!(!snap.is_animated);

        let _ = engine.handle_request(Request::Pause {
            reason: Some("gamemode".into()),
        });
        let snap2 = engine.acquire_frame(vid).expect("frame paused");
        assert!(snap2.paused);

        let status = engine.handle_request(Request::Status);
        match status {
            Response::Status {
                paused,
                pause_reasons,
                outputs,
                ..
            } => {
                assert!(paused);
                assert_eq!(pause_reasons, vec!["gamemode".to_string()]);
                assert_eq!(outputs.len(), 1);
                assert_eq!(outputs[0].output, "DP-1");
            }
            other => panic!("unexpected status: {other:?}"),
        }

        let _ = engine.handle_request(Request::Resume {
            reason: Some("gamemode".into()),
        });
        assert!(!engine.acquire_frame(vid).unwrap().paused);

        engine.unregister_view(vid);
        unsafe {
            drop(Box::from_raw(hits_ptr));
        }
        let _ = std::fs::remove_file(&tmp);
    }

    #[test]
    fn animated_gif_streams_and_respects_pause() {
        let tmp = std::env::temp_dir().join("rwall_test_anim.gif");
        {
            let file = File::create(&tmp).expect("create test gif");
            let mut enc = GifEncoder::new(file);
            for i in 0..4u8 {
                let buf = ImageBuffer::from_pixel(32, 32, Rgba([i * 60, 40, 200 - i * 40, 255]));
                let frame = Frame::from_parts(buf, 0, 0, Delay::from_numer_denom_ms(25, 1));
                enc.encode_frame(frame).expect("encode gif frame");
            }
        }

        let engine = Engine::new_isolated();
        let vid = engine.register_view("HDMI-A-1".to_string(), None, None, std::ptr::null_mut());

        engine
            .enqueue_set_wallpaper(
                Some(vid),
                None,
                tmp.clone(),
                TransitionSpec::default(),
                FitMode::Cover,
                false,
            )
            .expect("enqueue gif");

        // Wait for frame 0
        let deadline = Instant::now() + Duration::from_secs(3);
        let first_snap = loop {
            if let Some(s) = engine.acquire_frame(vid) {
                break s;
            }
            assert!(Instant::now() < deadline, "timed out waiting for first GIF frame");
            std::thread::sleep(Duration::from_millis(5));
        };
        assert!(first_snap.is_animated);
        let media_id = first_snap.media_id;
        let gen0 = first_snap.generation;

        // Wait for subsequent animation frames (same media_id, higher generation)
        let deadline = Instant::now() + Duration::from_secs(2);
        let later_gen = loop {
            let s = engine.acquire_frame(vid).unwrap();
            assert_eq!(s.media_id, media_id);
            if s.generation >= gen0 + 3 {
                break s.generation;
            }
            assert!(Instant::now() < deadline, "GIF did not advance frames");
            std::thread::sleep(Duration::from_millis(10));
        };
        assert!(later_gen >= gen0 + 3);

        // Pause (Game Mode): animation thread must freeze cleanly
        engine.set_paused(true, "gamemode".to_string());
        std::thread::sleep(Duration::from_millis(40));
        let gen_while_paused = engine.acquire_frame(vid).unwrap().generation;
        std::thread::sleep(Duration::from_millis(120));
        let gen_still_paused = engine.acquire_frame(vid).unwrap().generation;
        assert_eq!(
            gen_while_paused, gen_still_paused,
            "GIF frames must not advance while paused"
        );

        // Resume: frames must advance again immediately
        engine.set_paused(false, "gamemode".to_string());
        let deadline = Instant::now() + Duration::from_secs(2);
        loop {
            let s = engine.acquire_frame(vid).unwrap();
            if s.generation > gen_still_paused {
                break;
            }
            assert!(Instant::now() < deadline, "GIF did not resume after unpause");
            std::thread::sleep(Duration::from_millis(10));
        }

        engine.unregister_view(vid);
        let _ = std::fs::remove_file(&tmp);
    }

    #[test]
    fn mp4_video_streams_loops_and_pauses() {
        let tmp = std::env::temp_dir().join("rwall_test_video.mp4");
        let gen_ok = std::process::Command::new("ffmpeg")
            .args([
                "-y",
                "-loglevel",
                "error",
                "-f",
                "lavfi",
                "-i",
                "testsrc=duration=0.35:size=128x64:rate=25",
                "-c:v",
                "libx264",
                "-pix_fmt",
                "yuv420p",
            ])
            .arg(&tmp)
            .status()
            .map(|s| s.success())
            .unwrap_or(false);
        assert!(gen_ok, "failed to generate test mp4 via ffmpeg");

        let engine = Engine::new_isolated();
        let vid = engine.register_view("DP-1".to_string(), None, None, std::ptr::null_mut());
        engine
            .enqueue_set_wallpaper(
                Some(vid),
                None,
                tmp.clone(),
                TransitionSpec::default(),
                FitMode::Cover,
                false,
            )
            .expect("enqueue mp4");

        let deadline = Instant::now() + Duration::from_secs(4);
        let first = loop {
            if let Some(s) = engine.acquire_frame(vid) {
                break s;
            }
            assert!(Instant::now() < deadline, "timed out waiting for mp4 frame 0");
            std::thread::sleep(Duration::from_millis(10));
        };
        assert_eq!(first.frame.width, 128);
        assert_eq!(first.frame.height, 64);
        assert!(matches!(first.frame.format, PixelFormat::Yuv420p | PixelFormat::Nv12));
        assert_eq!(first.frame.data.len(), 128 * 64 * 3 / 2);
        assert!(first.is_animated);

        // Wait for >10 frames (proves decoding + looping over 0.35s video!)
        let deadline = Instant::now() + Duration::from_secs(3);
        loop {
            let s = engine.acquire_frame(vid).unwrap();
            if s.generation >= first.generation + 10 {
                break;
            }
            assert!(Instant::now() < deadline, "mp4 did not advance/loop");
            std::thread::sleep(Duration::from_millis(15));
        }

        // Pause must freeze generation completely
        engine.set_paused(true, "gamemode".to_string());
        std::thread::sleep(Duration::from_millis(60));
        let gp1 = engine.acquire_frame(vid).unwrap().generation;
        std::thread::sleep(Duration::from_millis(140));
        let gp2 = engine.acquire_frame(vid).unwrap().generation;
        assert_eq!(gp1, gp2, "mp4 kept decoding while paused!");

        // Resume must continue advancing
        engine.set_paused(false, "gamemode".to_string());
        let deadline = Instant::now() + Duration::from_secs(2);
        loop {
            if engine.acquire_frame(vid).unwrap().generation > gp2 {
                break;
            }
            assert!(Instant::now() < deadline, "mp4 did not resume");
            std::thread::sleep(Duration::from_millis(15));
        }

        engine.unregister_view(vid);
        let _ = std::fs::remove_file(&tmp);
    }

    #[test]
    fn effects_parsing_and_combinations() {
        use rwall_ipc::effects;

        assert_eq!(effects::parse_spec("none").unwrap(), effects::NONE);
        assert_eq!(effects::parse_spec("bw").unwrap(), effects::BW);
        assert_eq!(
            effects::parse_spec("glitch+stereo").unwrap(),
            effects::GLITCH | effects::STEREO
        );
        assert_eq!(
            effects::parse_spec("bw,film,3d").unwrap(),
            effects::BW | effects::FILM | effects::STEREO
        );
        assert_eq!(
            effects::parse_spec("noir").unwrap(),
            effects::BW | effects::FILM
        );
        assert_eq!(
            effects::parse_spec("3dglitch").unwrap(),
            effects::GLITCH | effects::STEREO
        );
        assert_eq!(
            effects::parse_spec("cyberpunk").unwrap(),
            effects::NEON | effects::BLOOM | effects::GLITCH
        );
        assert_eq!(
            effects::parse_spec("rain+bloom+crt+thermal+ripple+matrix+sepia+pixel+vaporwave")
                .unwrap(),
            effects::RAIN
                | effects::BLOOM
                | effects::CRT
                | effects::THERMAL
                | effects::RIPPLE
                | effects::MATRIX
                | effects::SEPIA
                | effects::PIXEL
                | effects::VAPORWAVE
        );
        assert!(!effects::is_animated(
            effects::BW | effects::STEREO | effects::CRT | effects::NEON | effects::THERMAL
        ));
        assert!(effects::is_animated(effects::RAIN));
        assert!(effects::is_animated(effects::MATRIX));
        assert!(effects::is_animated(effects::RIPPLE));
        assert_eq!(
            effects::format_mask(effects::GLITCH | effects::STEREO),
            "glitch+stereo"
        );
        assert_eq!(
            effects::parse_spec("music").unwrap(),
            effects::VISUALIZER | effects::CIRCLE | effects::BLOOM
        );
        assert_eq!(
            effects::parse_spec("eq+circle").unwrap(),
            effects::VISUALIZER | effects::CIRCLE
        );
    }

    #[test]
    fn audio_fft_distinguishes_bass_and_treble() {
        use crate::audio::analyze_spectrum;
        use std::f32::consts::PI;

        let sr = 22050.0_f32;
        let bass_sine: Vec<f32> = (0..512)
            .map(|i| (2.0 * PI * 85.0 * (i as f32) / sr).sin())
            .collect();
        let (b1, _m1, h1) = analyze_spectrum(&bass_sine, 1.0);
        assert!(b1 > 0.3 && b1 > h1 * 4.0, "expected bass dominance: b={b1}, h={h1}");

        let treble_sine: Vec<f32> = (0..512)
            .map(|i| (2.0 * PI * 3200.0 * (i as f32) / sr).sin())
            .collect();
        let (b2, _m2, h2) = analyze_spectrum(&treble_sine, 1.0);
        assert!(h2 > 0.3 && h2 > b2 * 4.0, "expected treble dominance: b={b2}, h={h2}");
    }

    #[test]
    fn playlist_scans_and_steps_next_prev() {
        let dir = std::env::temp_dir().join("rwall_test_playlist");
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();

        for name in ["a.png", "b.png", "c.png"] {
            let img = ImageBuffer::from_pixel(16, 16, Rgba([20u8, 80, 160, 255]));
            img.save(dir.join(name)).unwrap();
        }

        let engine = Engine::new_isolated();
        let vid = engine.register_view("DP-1".to_string(), None, None, std::ptr::null_mut());

        let count = engine
            .start_playlist(
                dir.clone(),
                0,
                false,
                TransitionSpec::default(),
                FitMode::Cover,
                None,
                true,
                false,
            )
            .expect("start playlist");
        assert_eq!(count, 3);

        let p_next = engine.step_playlist(1).expect("next");
        assert!(p_next.ends_with("b.png"), "got {p_next}");
        let p_prev = engine.step_playlist(-1).expect("prev");
        assert!(p_prev.ends_with("a.png"), "got {p_prev}");
        let p_wrap = engine.step_playlist(-1).expect("wrap prev");
        assert!(p_wrap.ends_with("c.png"), "got {p_wrap}");

        engine.stop_playlist(None, false);
        engine.unregister_view(vid);
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn multi_monitor_settings_are_strictly_isolated() {
        let tmp = std::env::temp_dir().join("rwall_test_multi_iso.png");
        ImageBuffer::from_pixel(32, 32, Rgba([40u8, 120, 220, 255]))
            .save(&tmp)
            .unwrap();

        let engine = Engine::new_isolated();
        let v1 = engine.register_view("DVI-D-1".to_string(), None, None, std::ptr::null_mut());
        let v2 = engine.register_view("HDMI-A-1".to_string(), None, None, std::ptr::null_mut());

        engine
            .enqueue_set_wallpaper(Some(v1), None, tmp.clone(), TransitionSpec::default(), FitMode::Cover, false)
            .unwrap();
        engine
            .enqueue_set_wallpaper(Some(v2), None, tmp.clone(), TransitionSpec::default(), FitMode::Cover, false)
            .unwrap();

        let deadline = Instant::now() + Duration::from_secs(3);
        loop {
            if engine.acquire_frame(v1).is_some() && engine.acquire_frame(v2).is_some() {
                break;
            }
            assert!(Instant::now() < deadline);
            std::thread::sleep(Duration::from_millis(10));
        }

        // Enable audio & vizApplyEffects ONLY on monitor 1; keep disabled on monitor 2
        engine.set_audio_reactive(Some(v1), true, 2.5, false);
        engine.set_audio_reactive(Some(v2), false, 1.0, false);
        engine.set_audio_viz(Some(v1), 0.7, 0.8, true, false);
        engine.set_audio_viz(Some(v2), 0.85, 0.9, false, false);
        engine.set_view_pause_policy(v1, true, true, false);
        engine.set_view_pause_policy(v2, false, false, true);

        // Fullscreen window on HDMI-A-1 must pause ONLY v2, NOT v1!
        engine.set_paused(true, "fullscreen:HDMI-A-1".to_string());
        let s1 = engine.acquire_frame(v1).unwrap();
        let s2 = engine.acquire_frame(v2).unwrap();
        assert!(s1.audio_enabled && s1.viz_apply_effects && !s1.paused);
        assert!(!s2.audio_enabled && !s2.viz_apply_effects && s2.paused);

        // GameMode must pause ONLY v1 (enabled), NOT v2 (disabled)!
        engine.set_paused(false, "fullscreen:HDMI-A-1".to_string());
        engine.set_paused(true, "gamemode".to_string());
        assert!(engine.acquire_frame(v1).unwrap().paused);
        assert!(!engine.acquire_frame(v2).unwrap().paused);

        engine.unregister_view(v1);
        engine.unregister_view(v2);
        let _ = std::fs::remove_file(&tmp);
    }

    #[test]
    fn overlay_streams_alongside_main_wallpaper_and_clears() {
        use rwall_ipc::BlendMode;

        let base_png = std::env::temp_dir().join("rwall_ov_base.png");
        let ov_gif = std::env::temp_dir().join("rwall_ov_anim.gif");
        ImageBuffer::from_pixel(32, 32, Rgba([10u8, 20, 40, 255]))
            .save(&base_png)
            .unwrap();
        {
            let file = File::create(&ov_gif).unwrap();
            let mut enc = GifEncoder::new(file);
            for i in 0..3u8 {
                let buf = ImageBuffer::from_pixel(16, 16, Rgba([255, i * 80, 0, 180]));
                enc.encode_frame(Frame::from_parts(
                    buf,
                    0,
                    0,
                    Delay::from_numer_denom_ms(25, 1),
                ))
                .unwrap();
            }
        }

        let engine = Engine::new_isolated();
        let vid = engine.register_view("DP-1".to_string(), None, None, std::ptr::null_mut());

        engine
            .enqueue_set_wallpaper(
                Some(vid),
                None,
                base_png.clone(),
                TransitionSpec::default(),
                FitMode::Cover,
                false,
            )
            .unwrap();
        engine
            .enqueue_set_overlay(
                Some(vid),
                None,
                ov_gif.clone(),
                BlendMode::Screen,
                0.9,
                FitMode::Cover,
                false,
            )
            .unwrap();

        let deadline = Instant::now() + Duration::from_secs(3);
        let ov0 = loop {
            if let (Some(_base), Some(ov)) = (engine.acquire_frame(vid), engine.acquire_overlay(vid))
            {
                break ov;
            }
            assert!(Instant::now() < deadline, "timed out waiting for base + overlay");
            std::thread::sleep(Duration::from_millis(10));
        };
        assert_eq!(ov0.blend, BlendMode::Screen);
        assert_eq!(ov0.frame.width, 16);

        // Verify overlay animates independently while main wallpaper stays static!
        let base_gen = engine.acquire_frame(vid).unwrap().generation;
        let deadline = Instant::now() + Duration::from_secs(2);
        loop {
            let ov = engine.acquire_overlay(vid).unwrap();
            if ov.generation >= ov0.generation + 2 {
                break;
            }
            assert!(Instant::now() < deadline, "overlay GIF did not advance");
            std::thread::sleep(Duration::from_millis(10));
        }
        assert_eq!(engine.acquire_frame(vid).unwrap().generation, base_gen);

        // Clear overlay cleanly
        engine.clear_overlay(Some(vid), None, false);
        assert!(engine.acquire_overlay(vid).is_none());

        engine.unregister_view(vid);
        let _ = std::fs::remove_file(&base_png);
        let _ = std::fs::remove_file(&ov_gif);
    }

    #[test]
    fn palette_extractor_finds_vivid_accent() {
        use crate::palette::{extract_palette, rgb_to_hex};

        let mut data = Vec::with_capacity(64 * 64 * 4);
        for y in 0..64 {
            for _x in 0..64 {
                if y < 48 {
                    // Vivid teal/cyan majority
                    data.extend_from_slice(&[20, 210, 235, 255]);
                } else {
                    // Warm magenta secondary strip
                    data.extend_from_slice(&[235, 40, 170, 255]);
                }
            }
        }
        let fb = FrameBuffer {
            width: 64,
            height: 64,
            format: PixelFormat::Rgba8,
            color_flags: 0,
            data,
        };
        let (c1, c2) = extract_palette(&fb);
        assert!(c1[2] > 0.6 && c1[1] > 0.6 && c1[0] < 0.4, "expected cyan primary, got {c1:?}");
        assert!(c2[0] > 0.6 && c2[2] > 0.4, "expected magenta secondary, got {c2:?}");
        assert!(rgb_to_hex(c1).starts_with('#') && rgb_to_hex(c1).len() == 7);
    }

    #[test]
    fn shared_media_pool_reuses_same_media_across_views() {
        let tmp = std::env::temp_dir().join("rwall_test_shared_pool.gif");
        {
            let file = File::create(&tmp).unwrap();
            let mut enc = GifEncoder::new(file);
            for i in 0..3u8 {
                let buf = ImageBuffer::from_pixel(16, 16, Rgba([50 + i * 60, 120, 220, 255]));
                enc.encode_frame(Frame::from_parts(buf, 0, 0, Delay::from_numer_denom_ms(30, 1)))
                    .unwrap();
            }
        }

        let engine = Engine::new_isolated();
        let v1 = engine.register_view("DP-1".to_string(), None, None, std::ptr::null_mut());
        let v2 = engine.register_view("preview".to_string(), None, None, std::ptr::null_mut());

        engine
            .enqueue_set_wallpaper(Some(v1), None, tmp.clone(), TransitionSpec::default(), FitMode::Cover, false)
            .unwrap();
        let deadline = Instant::now() + Duration::from_secs(3);
        let s1 = loop {
            if let Some(s) = engine.acquire_frame(v1) {
                break s;
            }
            assert!(Instant::now() < deadline);
            std::thread::sleep(Duration::from_millis(10));
        };

        // Load exact same file on second view: MUST reuse s1.media_id without spawning a second decoder!
        engine
            .enqueue_set_wallpaper(Some(v2), None, tmp.clone(), TransitionSpec::default(), FitMode::Cover, false)
            .unwrap();
        let deadline = Instant::now() + Duration::from_secs(3);
        let s2 = loop {
            if let Some(s) = engine.acquire_frame(v2) {
                break s;
            }
            assert!(Instant::now() < deadline);
            std::thread::sleep(Duration::from_millis(10));
        };
        assert_eq!(s1.media_id, s2.media_id, "shared media pool must reuse media_id");

        // Unregistering preview v2 must keep v1 streaming!
        engine.unregister_view(v2);
        let gen_before = engine.acquire_frame(v1).unwrap().generation;
        let deadline = Instant::now() + Duration::from_secs(2);
        loop {
            if engine.acquire_frame(v1).unwrap().generation > gen_before {
                break;
            }
            assert!(Instant::now() < deadline, "v1 stopped advancing after v2 closed");
            std::thread::sleep(Duration::from_millis(15));
        }

        engine.unregister_view(v1);
        let _ = std::fs::remove_file(&tmp);
    }

    #[test]
    fn day_night_schedule_picks_correct_slot() {
        use crate::profiles::DayNightSchedule;

        let sched = DayNightSchedule {
            enabled: true,
            morning_hour: 7,
            day_hour: 13,
            evening_hour: 19,
            night_hour: 23,
            morning: Some("morning_p".into()),
            day: Some("day_p".into()),
            evening: Some("evening_p".into()),
            night: Some("night_p".into()),
        };
        assert_eq!(sched.slot_for_hour(7), Some("morning_p"));
        assert_eq!(sched.slot_for_hour(14), Some("day_p"));
        assert_eq!(sched.slot_for_hour(20), Some("evening_p"));
        assert_eq!(sched.slot_for_hour(23), Some("night_p"));
        assert_eq!(sched.slot_for_hour(3), Some("night_p"));
        assert_eq!(sched.slot_for_hour(6), Some("night_p"));
    }

    #[test]
    fn rwall_pack_export_and_import_roundtrip() {
        use crate::pack::{export_pack, import_pack};
        use crate::profiles::SavedProfile;
        use rwall_ipc::{BlendMode, VizColorMode};

        let work = std::env::temp_dir().join("rwall_test_pack_rt");
        let _ = std::fs::remove_dir_all(&work);
        std::fs::create_dir_all(&work).unwrap();

        let wp = work.join("wall.png");
        let ov = work.join("fx.png");
        let sh = work.join("custom.frag");
        let pack_file = work.join("cyber.rwall");
        ImageBuffer::from_pixel(32, 32, Rgba([10u8, 200, 250, 255])).save(&wp).unwrap();
        ImageBuffer::from_pixel(16, 16, Rgba([255u8, 80, 120, 180])).save(&ov).unwrap();
        std::fs::write(&sh, "// test glsl shader\n").unwrap();

        let profile = SavedProfile {
            path: Some(wp.to_string_lossy().into_owned()),
            fit: FitMode::Cover,
            effects: 16384 | 32768 | 16,
            effect_intensity: 0.65,
            speed: 1.25,
            overlay_path: Some(ov.to_string_lossy().into_owned()),
            overlay_blend: BlendMode::Screen,
            overlay_opacity: 0.7,
            overlay_fit: FitMode::Cover,
            audio_reactive: true,
            audio_sensitivity: 1.8,
            eq_opacity: 0.9,
            circle_opacity: 0.85,
            viz_apply_effects: true,
            viz_color_mode: VizColorMode::Auto,
            viz_custom_color: [0.1, 0.9, 0.8],
            circle_x: 0.5,
            circle_y: 0.45,
            circle_scale: 1.1,
            eq_scale: 1.3,
            circle_style: 4,
            eq_style: 2,
            eq_offset_y: 44.0,
            eq_mirror: true,
            eq_color_mode: VizColorMode::Custom,
            eq_custom_color: [1.0, 0.2, 0.6],
            ui_config: serde_json::json!({ "ClockEnabled": true, "ClockStyle": "neon" }),
        };

        let out_pack = export_pack(
            &pack_file,
            "Cyber Neon",
            profile.clone(),
            Some(&sh.to_string_lossy()),
            profile.ui_config.clone(),
        )
        .expect("export pack");
        assert!(out_pack.is_file());

        let extract_dir = work.join("extracted");
        let imported = import_pack(&out_pack, Some(&extract_dir)).expect("import pack");
        assert_eq!(imported.name, "Cyber Neon");
        assert_eq!(imported.profile.effects, profile.effects);
        assert_eq!(imported.profile.eq_style, 2);
        assert_eq!(imported.profile.eq_color_mode, VizColorMode::Custom);
        assert_eq!(imported.ui_config["ClockStyle"], "neon");
        assert!(std::path::Path::new(imported.profile.path.as_deref().unwrap()).is_file());
        assert!(std::path::Path::new(imported.profile.overlay_path.as_deref().unwrap()).is_file());
        assert!(std::path::Path::new(imported.custom_shader.as_deref().unwrap()).is_file());

        let _ = std::fs::remove_dir_all(&work);
    }

    #[test]
    fn thumbnail_generation_for_png_and_mp4() {
        use crate::decoder::generate_thumbnail;

        let work = std::env::temp_dir().join("rwall_test_thumbs");
        let _ = std::fs::remove_dir_all(&work);
        std::fs::create_dir_all(&work).unwrap();

        let src_png = work.join("src.png");
        let dst_png_thumb = work.join("src_thumb.jpg");
        ImageBuffer::from_pixel(640, 360, Rgba([40u8, 140, 240, 255])).save(&src_png).unwrap();
        generate_thumbnail(&src_png, &dst_png_thumb, 200).expect("png thumb");
        let t_img = image::open(&dst_png_thumb).expect("open png thumb");
        assert!(t_img.width() <= 200 && t_img.height() <= 200);

        let src_mp4 = work.join("src.mp4");
        let dst_mp4_thumb = work.join("vid_thumb.jpg");
        let ok = std::process::Command::new("ffmpeg")
            .args([
                "-y", "-loglevel", "error", "-f", "lavfi",
                "-i", "testsrc=duration=0.4:size=320x180:rate=25",
                "-c:v", "libx264", "-pix_fmt", "yuv420p",
            ])
            .arg(&src_mp4)
            .status()
            .map(|s| s.success())
            .unwrap_or(false);
        assert!(ok);
        generate_thumbnail(&src_mp4, &dst_mp4_thumb, 160).expect("mp4 thumb");
        let v_img = image::open(&dst_mp4_thumb).expect("open mp4 thumb");
        assert!(v_img.width() <= 160 && v_img.height() <= 160);

        let _ = std::fs::remove_dir_all(&work);
    }
}
