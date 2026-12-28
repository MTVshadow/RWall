use std::f32::consts::PI;
use std::io::Read;
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::sync::{Arc, Condvar, Mutex};
use std::thread;
use std::time::{Duration, Instant};

const SAMPLE_RATE: f32 = 22050.0;
const WINDOW_SAMPLES: usize = 512;

/// Lock-free 8-band FFT levels + smooth music presence (`0.0..1.0`) shared with the GPU thread.
pub struct AudioState {
    enabled: AtomicBool,
    paused: AtomicBool,
    sensitivity_bits: AtomicU32,
    eq_opacity_bits: AtomicU32,
    circle_opacity_bits: AtomicU32,
    viz_apply_effects: AtomicBool,
    viz_color_mode: AtomicU32,
    viz_custom_color_bits: [AtomicU32; 3],
    circle_x_bits: AtomicU32,
    circle_y_bits: AtomicU32,
    circle_scale_bits: AtomicU32,
    eq_scale_bits: AtomicU32,
    circle_style: AtomicU32,
    eq_style: AtomicU32,
    eq_offset_y_bits: AtomicU32,
    eq_mirror: AtomicBool,
    eq_color_mode: AtomicU32,
    eq_custom_color_bits: [AtomicU32; 3],
    fx_audio_mask: AtomicU32,
    fx_audio_strength_bits: AtomicU32,
    bands_bits: [AtomicU32; 16],
    peaks_bits: [AtomicU32; 16],
    presence_bits: AtomicU32,
    active_child: Mutex<Option<Child>>,
    wake_lock: Mutex<()>,
    wake_cv: Condvar,
}

impl AudioState {
    pub fn new() -> Arc<Self> {
        Arc::new(Self {
            enabled: AtomicBool::new(false),
            paused: AtomicBool::new(false),
            sensitivity_bits: AtomicU32::new(1.0_f32.to_bits()),
            eq_opacity_bits: AtomicU32::new(0.85_f32.to_bits()),
            circle_opacity_bits: AtomicU32::new(0.90_f32.to_bits()),
            viz_apply_effects: AtomicBool::new(false),
            viz_color_mode: AtomicU32::new(0),
            viz_custom_color_bits: [
                AtomicU32::new(0.35_f32.to_bits()),
                AtomicU32::new(0.85_f32.to_bits()),
                AtomicU32::new(1.0_f32.to_bits()),
            ],
            circle_x_bits: AtomicU32::new(0.5_f32.to_bits()),
            circle_y_bits: AtomicU32::new(0.5_f32.to_bits()),
            circle_scale_bits: AtomicU32::new(1.0_f32.to_bits()),
            eq_scale_bits: AtomicU32::new(1.0_f32.to_bits()),
            circle_style: AtomicU32::new(0),
            eq_style: AtomicU32::new(0),
            eq_offset_y_bits: AtomicU32::new(0.0_f32.to_bits()),
            eq_mirror: AtomicBool::new(false),
            eq_color_mode: AtomicU32::new(0),
            eq_custom_color_bits: [
                AtomicU32::new(0.35_f32.to_bits()),
                AtomicU32::new(0.85_f32.to_bits()),
                AtomicU32::new(1.0_f32.to_bits()),
            ],
            fx_audio_mask: AtomicU32::new(0x3FFF),
            fx_audio_strength_bits: AtomicU32::new(0.85_f32.to_bits()),
            bands_bits: std::array::from_fn(|_| AtomicU32::new(0.0_f32.to_bits())),
            peaks_bits: std::array::from_fn(|_| AtomicU32::new(0.0_f32.to_bits())),
            presence_bits: AtomicU32::new(0.0_f32.to_bits()),
            active_child: Mutex::new(None),
            wake_lock: Mutex::new(()),
            wake_cv: Condvar::new(),
        })
    }

    pub fn is_enabled(&self) -> bool {
        self.enabled.load(Ordering::Acquire)
    }

    pub fn sensitivity(&self) -> f32 {
        f32::from_bits(self.sensitivity_bits.load(Ordering::Relaxed))
    }

    pub fn eq_opacity(&self) -> f32 {
        f32::from_bits(self.eq_opacity_bits.load(Ordering::Relaxed))
    }

    pub fn circle_opacity(&self) -> f32 {
        f32::from_bits(self.circle_opacity_bits.load(Ordering::Relaxed))
    }

    pub fn viz_apply_effects(&self) -> bool {
        self.viz_apply_effects.load(Ordering::Relaxed)
    }

    pub fn fx_audio_mask(&self) -> u32 {
        self.fx_audio_mask.load(Ordering::Relaxed)
    }

    pub fn fx_audio_strength(&self) -> f32 {
        f32::from_bits(self.fx_audio_strength_bits.load(Ordering::Relaxed))
    }

    pub fn set_fx_audio_config(&self, mask: u32, strength: f32) {
        self.fx_audio_mask.store(mask & 0x3FFF, Ordering::Relaxed);
        self.fx_audio_strength_bits
            .store(strength.clamp(0.0, 2.0).to_bits(), Ordering::Relaxed);
    }

    pub fn set_viz_config(&self, eq_opacity: f32, circle_opacity: f32, apply_effects: bool) {
        self.eq_opacity_bits
            .store(eq_opacity.clamp(0.0, 1.0).to_bits(), Ordering::Relaxed);
        self.circle_opacity_bits
            .store(circle_opacity.clamp(0.0, 1.0).to_bits(), Ordering::Relaxed);
        self.viz_apply_effects
            .store(apply_effects, Ordering::Relaxed);
    }

    pub fn viz_color_mode(&self) -> u32 {
        self.viz_color_mode.load(Ordering::Relaxed)
    }

    pub fn viz_custom_color(&self) -> [f32; 3] {
        [
            f32::from_bits(self.viz_custom_color_bits[0].load(Ordering::Relaxed)),
            f32::from_bits(self.viz_custom_color_bits[1].load(Ordering::Relaxed)),
            f32::from_bits(self.viz_custom_color_bits[2].load(Ordering::Relaxed)),
        ]
    }

    pub fn circle_x(&self) -> f32 {
        f32::from_bits(self.circle_x_bits.load(Ordering::Relaxed))
    }

    pub fn circle_y(&self) -> f32 {
        f32::from_bits(self.circle_y_bits.load(Ordering::Relaxed))
    }

    pub fn circle_scale(&self) -> f32 {
        f32::from_bits(self.circle_scale_bits.load(Ordering::Relaxed))
    }

    pub fn eq_scale(&self) -> f32 {
        f32::from_bits(self.eq_scale_bits.load(Ordering::Relaxed))
    }

    pub fn circle_style(&self) -> u32 {
        self.circle_style.load(Ordering::Relaxed)
    }

    pub fn eq_style(&self) -> u32 {
        self.eq_style.load(Ordering::Relaxed)
    }

    pub fn eq_offset_y(&self) -> f32 {
        f32::from_bits(self.eq_offset_y_bits.load(Ordering::Relaxed))
    }

    pub fn eq_mirror(&self) -> bool {
        self.eq_mirror.load(Ordering::Relaxed)
    }

    pub fn eq_color_mode(&self) -> u32 {
        self.eq_color_mode.load(Ordering::Relaxed)
    }

    pub fn eq_custom_color(&self) -> [f32; 3] {
        [
            f32::from_bits(self.eq_custom_color_bits[0].load(Ordering::Relaxed)),
            f32::from_bits(self.eq_custom_color_bits[1].load(Ordering::Relaxed)),
            f32::from_bits(self.eq_custom_color_bits[2].load(Ordering::Relaxed)),
        ]
    }

    #[allow(clippy::too_many_arguments)]
    pub fn set_viz_style(
        &self,
        color_mode: u32,
        custom_color: [f32; 3],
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
    ) {
        self.viz_color_mode
            .store(color_mode.min(3), Ordering::Relaxed);
        for i in 0..3 {
            self.viz_custom_color_bits[i]
                .store(custom_color[i].clamp(0.0, 1.0).to_bits(), Ordering::Relaxed);
            self.eq_custom_color_bits[i]
                .store(eq_custom_color[i].clamp(0.0, 1.0).to_bits(), Ordering::Relaxed);
        }
        self.circle_x_bits
            .store(circle_x.clamp(0.05, 0.95).to_bits(), Ordering::Relaxed);
        self.circle_y_bits
            .store(circle_y.clamp(0.05, 0.95).to_bits(), Ordering::Relaxed);
        self.circle_scale_bits
            .store(circle_scale.clamp(0.35, 2.2).to_bits(), Ordering::Relaxed);
        self.eq_scale_bits
            .store(eq_scale.clamp(0.3, 3.0).to_bits(), Ordering::Relaxed);
        self.circle_style
            .store(circle_style.min(11), Ordering::Relaxed);
        self.eq_style.store(eq_style.min(11), Ordering::Relaxed);
        self.eq_offset_y_bits
            .store(eq_offset_y.clamp(0.0, 200.0).to_bits(), Ordering::Relaxed);
        self.eq_mirror.store(eq_mirror, Ordering::Relaxed);
        self.eq_color_mode
            .store(eq_color_mode.min(3), Ordering::Relaxed);
    }

    pub fn bands(&self) -> [f32; 16] {
        std::array::from_fn(|i| f32::from_bits(self.bands_bits[i].load(Ordering::Relaxed)))
    }

    pub fn peaks(&self) -> [f32; 16] {
        std::array::from_fn(|i| f32::from_bits(self.peaks_bits[i].load(Ordering::Relaxed)))
    }

    pub fn presence(&self) -> f32 {
        f32::from_bits(self.presence_bits.load(Ordering::Relaxed))
    }

    pub fn set_config(&self, enabled: bool, sensitivity: f32) {
        self.sensitivity_bits
            .store(sensitivity.clamp(0.1, 4.0).to_bits(), Ordering::Relaxed);
        self.enabled.store(enabled, Ordering::Release);
        if !enabled {
            self.reset_levels();
            self.kill_active_child();
        }
        let _g = self.wake_lock.lock().unwrap();
        self.wake_cv.notify_all();
    }

    pub fn set_paused(&self, paused: bool) {
        let prev = self.paused.swap(paused, Ordering::AcqRel);
        if prev != paused {
            if paused {
                self.reset_levels();
                self.kill_active_child();
            }
            let _g = self.wake_lock.lock().unwrap();
            self.wake_cv.notify_all();
        }
    }

    /// Terminates any active `parec`/`pw-record` subprocess immediately so `read_exact`
    /// unblocks even if PipeWire has suspended an idle monitor sink.
    fn kill_active_child(&self) {
        if let Ok(mut slot) = self.active_child.lock() {
            if let Some(child) = slot.as_mut() {
                let _ = child.kill();
            }
        }
    }

    fn reset_levels(&self) {
        for slot in &self.bands_bits {
            slot.store(0.0_f32.to_bits(), Ordering::Relaxed);
        }
        for slot in &self.peaks_bits {
            slot.store(0.0_f32.to_bits(), Ordering::Relaxed);
        }
        self.presence_bits
            .store(0.0_f32.to_bits(), Ordering::Relaxed);
    }

    fn store_levels(&self, bands: &[f32; 16], peaks: &[f32; 16], presence: f32) {
        for i in 0..16 {
            self.bands_bits[i].store(bands[i].clamp(0.0, 1.5).to_bits(), Ordering::Relaxed);
            self.peaks_bits[i].store(peaks[i].clamp(0.0, 1.5).to_bits(), Ordering::Relaxed);
        }
        self.presence_bits
            .store(presence.clamp(0.0, 1.0).to_bits(), Ordering::Relaxed);
    }

    fn should_capture(&self) -> bool {
        self.enabled.load(Ordering::Acquire) && !self.paused.load(Ordering::Acquire)
    }
}

/// Pure-Rust in-place Radix-2 Cooley-Tukey FFT (`len` must be a power of 2).
fn fft_in_place(re: &mut [f32], im: &mut [f32]) {
    let n = re.len();
    debug_assert!(n.is_power_of_two() && im.len() == n);

    let mut j = 0usize;
    for i in 1..n {
        let mut bit = n >> 1;
        while (j & bit) != 0 {
            j ^= bit;
            bit >>= 1;
        }
        j ^= bit;
        if i < j {
            re.swap(i, j);
            im.swap(i, j);
        }
    }

    let mut len = 2usize;
    while len <= n {
        let ang = -2.0 * PI / (len as f32);
        let wlen_re = ang.cos();
        let wlen_im = ang.sin();
        let half = len >> 1;

        let mut i = 0usize;
        while i < n {
            let mut w_re = 1.0_f32;
            let mut w_im = 0.0_f32;
            for k in 0..half {
                let u_re = re[i + k];
                let u_im = im[i + k];
                let v_re = re[i + k + half] * w_re - im[i + k + half] * w_im;
                let v_im = re[i + k + half] * w_im + im[i + k + half] * w_re;

                re[i + k] = u_re + v_re;
                im[i + k] = u_im + v_im;
                re[i + k + half] = u_re - v_re;
                im[i + k + half] = u_im - v_im;

                let next_w_re = w_re * wlen_re - w_im * wlen_im;
                let next_w_im = w_re * wlen_im + w_im * wlen_re;
                w_re = next_w_re;
                w_im = next_w_im;
            }
            i += len;
        }
        len <<= 1;
    }
}

/// 16 logarithmic musical frequency bands (Hz): deep sub-bass through crisp hi-hats/air.
const BAND_EDGES_HZ: [(f32, f32); 16] = [
    (25.0, 60.0),      // 0: deep sub-bass
    (60.0, 95.0),      // 1: kick fundamental
    (95.0, 140.0),     // 2: punch bass
    (140.0, 200.0),    // 3: upper bass
    (200.0, 290.0),    // 4: low-mid warmth
    (290.0, 420.0),    // 5: low-mid body
    (420.0, 600.0),    // 6: mid
    (600.0, 860.0),    // 7: vocals lower
    (860.0, 1220.0),   // 8: vocals core
    (1220.0, 1750.0),  // 9: upper-mid
    (1750.0, 2450.0),  // 10: presence lower
    (2450.0, 3400.0),  // 11: presence upper
    (3400.0, 4700.0),  // 12: brilliance lower
    (4700.0, 6400.0),  // 13: brilliance upper
    (6400.0, 8200.0),  // 14: treble / snare snap
    (8200.0, 10400.0), // 15: air / hi-hats
];

/// Computes raw 16-band FFT magnitudes and frame RMS energy from a 512-sample mono PCM frame.
pub fn analyze_bands_raw(samples: &[f32]) -> ([f32; 16], f32) {
    if samples.len() < WINDOW_SAMPLES {
        return ([0.0; 16], 0.0);
    }

    let mut re = [0.0_f32; WINDOW_SAMPLES];
    let mut im = [0.0_f32; WINDOW_SAMPLES];
    let n_f = WINDOW_SAMPLES as f32;
    let mut rms_acc = 0.0_f32;

    for i in 0..WINDOW_SAMPLES {
        let s = samples[i];
        rms_acc += s * s;
        let w = 0.5 * (1.0 - (2.0 * PI * (i as f32) / n_f).cos());
        re[i] = s * w;
    }
    let rms = (rms_acc / n_f).sqrt();

    fft_in_place(&mut re, &mut im);

    let bin_hz = SAMPLE_RATE / n_f;
    let mut out = [0.0_f32; 16];
    // Perceptual tilt compensates natural pink-noise roll-off so highs stay lively alongside bass.
    const TILT: [f32; 16] = [
        0.95, 1.02, 1.10, 1.22, 1.35, 1.50, 1.65, 1.82,
        2.00, 2.22, 2.48, 2.78, 3.10, 3.45, 3.85, 4.25,
    ];

    for (idx, &(lo_hz, hi_hz)) in BAND_EDGES_HZ.iter().enumerate() {
        let lo = ((lo_hz / bin_hz).floor() as usize).clamp(1, WINDOW_SAMPLES / 2 - 1);
        let hi = ((hi_hz / bin_hz).ceil() as usize).clamp(lo + 1, WINDOW_SAMPLES / 2);
        let mut sum_sq = 0.0_f32;
        for k in lo..hi {
            let mag = (re[k] * re[k] + im[k] * im[k]).sqrt() / (n_f * 0.25);
            sum_sq += mag * mag;
        }
        out[idx] = sum_sq.sqrt() * TILT[idx];
    }

    (out, rms)
}

/// Convenience 3-band summary (bass, mid, high) used by tests and external callers.
pub fn analyze_spectrum(samples: &[f32], sensitivity: f32) -> (f32, f32, f32) {
    let (bands, _) = analyze_bands_raw(samples);
    let bass = ((bands[0] + bands[1] + bands[2] + bands[3]) * 0.35 * sensitivity).min(1.2);
    let mid = ((bands[4] + bands[5] + bands[6] + bands[7] + bands[8] + bands[9]) * 0.25 * sensitivity).min(1.2);
    let high = ((bands[10] + bands[11] + bands[12] + bands[13] + bands[14] + bands[15]) * 0.25 * sensitivity).min(1.2);
    (bass, mid, high)
}

fn spawn_capture_process() -> Option<Child> {
    // 1. Try `parec` on `@DEFAULT_MONITOR@` (standard PipeWire-Pulse monitor source).
    let parec = Command::new("parec")
        .args([
            "--format=float32le",
            "--rate=22050",
            "--channels=1",
            "--latency-msec=20",
            "-d",
            "@DEFAULT_MONITOR@",
        ])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn();
    if let Ok(child) = parec {
        return Some(child);
    }

    // 2. Fallback to `pw-record` raw sink capture.
    Command::new("pw-record")
        .args([
            "--raw",
            "--format=f32",
            "--rate=22050",
            "--channels=1",
            "--latency=20ms",
            "-P",
            "stream.capture.sink=true",
            "-",
        ])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()
}

pub fn spawn_audio_worker(state: Arc<AudioState>, on_audio_active: impl Fn() + Send + 'static) {
    let _ = thread::Builder::new()
        .name("rwall-audio".to_string())
        .spawn(move || {
            let mut raw_buf = vec![0u8; WINDOW_SAMPLES * 4];
            let mut samples = vec![0.0_f32; WINDOW_SAMPLES];

            loop {
                // Sleep at 0% CPU whenever audio reactivity is disabled or Game Mode is paused.
                {
                    let mut guard = state.wake_lock.lock().unwrap();
                    while !state.should_capture() {
                        guard = state.wake_cv.wait(guard).unwrap();
                    }
                }

                let Some(mut child) = spawn_capture_process() else {
                    thread::sleep(Duration::from_secs(2));
                    continue;
                };

                let Some(mut stdout) = child.stdout.take() else {
                    let _ = child.kill();
                    let _ = child.wait();
                    thread::sleep(Duration::from_secs(1));
                    continue;
                };

                {
                    let mut slot = state.active_child.lock().unwrap();
                    *slot = Some(child);
                }
                // Re-check immediately in case pause/disable raced with process spawn.
                if !state.should_capture() {
                    state.kill_active_child();
                }

                let mut smooth = [0.0_f32; 16];
                let mut peaks = [0.0_f32; 16];
                let mut peak_hold = [0u8; 16];
                let mut agc_peak = 0.08_f32;
                let mut presence = 0.0_f32;
                let mut silent_frames: u32 = 0;
                let mut last_notify = Instant::now() - Duration::from_secs(1);
                let mut was_visible = false;

                while state.should_capture() {
                    if stdout.read_exact(&mut raw_buf).is_err() {
                        break;
                    }
                    for (i, chunk) in raw_buf.chunks_exact(4).enumerate() {
                        samples[i] = f32::from_le_bytes([chunk[0], chunk[1], chunk[2], chunk[3]]);
                    }

                    let (raw_bands, rms) = analyze_bands_raw(&samples);

                    // Detect audible music vs silence (noise gate ~ -58 dBFS)
                    let is_audible = rms > 0.0012;
                    if is_audible {
                        silent_frames = 0;
                        // Smooth fast fade-in (~0.25s at 43 Hz)
                        presence = (presence + 0.10).min(1.0);
                    } else {
                        silent_frames = silent_frames.saturating_add(1);
                        // Hold briefly (~0.6s) across quiet gaps between songs/phrases, then fade out cleanly
                        if silent_frames > 26 {
                            presence = (presence - 0.045).max(0.0);
                        }
                    }

                    // Dynamic Auto-Gain Control (AGC) so both quiet Spotify/YouTube and loud tracks punch cleanly!
                    let frame_max = raw_bands.iter().copied().fold(0.0_f32, f32::max);
                    if frame_max > agc_peak {
                        agc_peak = agc_peak * 0.75 + frame_max * 0.25;
                    } else {
                        agc_peak = (agc_peak * 0.992).max(0.035);
                    }

                    let mut any_visible = presence > 0.004;
                    for i in 0..16 {
                        let norm = if is_audible {
                            let scaled = raw_bands[i] / agc_peak;
                            // Non-linear perceptual compression at base sensitivity 1.0;
                            // each monitor scales by its own `audio_sensitivity` independently.
                            scaled.max(0.0).powf(0.75).min(1.5)
                        } else {
                            0.0
                        };

                        // Snappy attack, liquid decay
                        if norm > smooth[i] {
                            smooth[i] += (norm - smooth[i]) * 0.62;
                        } else {
                            smooth[i] += (norm - smooth[i]) * 0.18;
                        }

                        // Classic Peak-Hold cap: hangs briefly (~220ms), then glides down smoothly
                        if smooth[i] >= peaks[i] {
                            peaks[i] = smooth[i];
                            peak_hold[i] = 10;
                        } else if peak_hold[i] > 0 {
                            peak_hold[i] -= 1;
                        } else {
                            peaks[i] = (peaks[i] - 0.022).max(smooth[i]);
                        }

                        if smooth[i] > 0.008 || peaks[i] > 0.012 {
                            any_visible = true;
                        }
                    }

                    state.store_levels(&smooth, &peaks, presence);

                    // Rate-limit GPU wakeups to ~30 Hz (33 ms) while keeping 43 Hz FFT responsiveness,
                    // plus one immediate notify on silence transition so visualizers fade out cleanly.
                    if any_visible {
                        if last_notify.elapsed() >= Duration::from_millis(32) {
                            last_notify = Instant::now();
                            on_audio_active();
                        }
                        was_visible = true;
                    } else if was_visible {
                        was_visible = false;
                        last_notify = Instant::now();
                        on_audio_active();
                    }
                }

                drop(stdout);
                if let Some(mut child) = state.active_child.lock().unwrap().take() {
                    let _ = child.kill();
                    let _ = child.wait();
                }
                state.reset_levels();
                // Notify once so visualizers fade cleanly off on stop
                on_audio_active();
            }
        });
}
