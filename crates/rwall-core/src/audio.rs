use std::collections::VecDeque;
use std::f32::consts::PI;
use std::fs::OpenOptions;
use std::io::{self, Read};
use std::os::unix::fs::OpenOptionsExt;
use std::path::Path;
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::sync::{Arc, Condvar, Mutex};
use std::thread;
use std::time::{Duration, Instant};

const SAMPLE_RATE: f32 = 22050.0;
const WINDOW_SAMPLES: usize = 512;
const AMBIENT_HOP_SAMPLES: usize = 256;
const AMBIENT_WINDOW_MS: u64 = 550;

struct AmbientReference {
    active: bool,
    pcm_accum: Vec<f32>,
    history: VecDeque<(Instant, [f32; 16], f32)>,
}

impl AmbientReference {
    fn new() -> Self {
        Self {
            active: false,
            pcm_accum: Vec::with_capacity(WINDOW_SAMPLES * 2),
            history: VecDeque::with_capacity(64),
        }
    }

    fn prune(&mut self, now: Instant) {
        let max_age = Duration::from_millis(AMBIENT_WINDOW_MS);
        while let Some((ts, _, _)) = self.history.front() {
            if now.saturating_duration_since(*ts) > max_age {
                self.history.pop_front();
            } else {
                break;
            }
        }
    }
}

/// Lock-free 16-band FFT levels + smooth music presence (`0.0..1.0`) shared with the GPU thread.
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
    alsa_mode: AtomicBool,
    alsa_device: Mutex<String>,
    backend_gen: AtomicU32,
    bands_bits: [AtomicU32; 16],
    peaks_bits: [AtomicU32; 16],
    presence_bits: AtomicU32,
    active_child: Mutex<Option<Child>>,
    ambient_ref: Mutex<AmbientReference>,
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
            fx_audio_mask: AtomicU32::new(0x13FFF),
            fx_audio_strength_bits: AtomicU32::new(0.85_f32.to_bits()),
            alsa_mode: AtomicBool::new(false),
            alsa_device: Mutex::new(String::new()),
            backend_gen: AtomicU32::new(0),
            bands_bits: std::array::from_fn(|_| AtomicU32::new(0.0_f32.to_bits())),
            peaks_bits: std::array::from_fn(|_| AtomicU32::new(0.0_f32.to_bits())),
            presence_bits: AtomicU32::new(0.0_f32.to_bits()),
            active_child: Mutex::new(None),
            ambient_ref: Mutex::new(AmbientReference::new()),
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

    pub fn alsa_mode(&self) -> bool {
        self.alsa_mode.load(Ordering::Acquire)
    }

    pub fn alsa_device(&self) -> String {
        self.alsa_device.lock().unwrap().clone()
    }

    pub fn set_backend(&self, alsa_mode: bool, alsa_device: &str) {
        let trimmed = alsa_device.trim();
        let changed = {
            let mut dev = self.alsa_device.lock().unwrap();
            let prev_mode = self.alsa_mode.swap(alsa_mode, Ordering::AcqRel);
            let dev_changed = dev.as_str() != trimmed;
            if dev_changed {
                dev.clear();
                dev.push_str(trimmed);
            }
            prev_mode != alsa_mode || dev_changed
        };
        if changed {
            self.backend_gen.fetch_add(1, Ordering::AcqRel);
            self.reset_levels();
            self.kill_active_child();
            let _g = self.wake_lock.lock().unwrap();
            self.wake_cv.notify_all();
        }
    }

    pub fn set_fx_audio_config(&self, mask: u32, strength: f32) {
        self.fx_audio_mask.store(mask & 0x13FFF, Ordering::Relaxed);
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
        self.eq_style.store(eq_style.min(12), Ordering::Relaxed);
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

    /// Marks whether RWall's own ambient audio player is actively outputting sound.
    pub fn set_ambient_active(&self, active: bool) {
        if let Ok(mut amb) = self.ambient_ref.lock() {
            amb.active = active;
            if !active {
                amb.pcm_accum.clear();
            }
        }
    }

    /// Feeds 22050 Hz mono float PCM from `RWallAmbientPlayer` (pre-volume) together with its
    /// linear playback volume so the visualizer FFT subtracts ambient sound cleanly.
    pub fn push_ambient_pcm(&self, mono_samples: &[f32], volume: f32) {
        if mono_samples.is_empty() || !volume.is_finite() {
            return;
        }
        let vol = volume.clamp(0.0, 1.5);
        if let Ok(mut amb) = self.ambient_ref.lock() {
            amb.active = true;
            let now = Instant::now();
            amb.pcm_accum.extend(
                mono_samples
                    .iter()
                    .map(|&s| if s.is_finite() { s * vol } else { 0.0 }),
            );
            // Bound accumulator in case a huge buffer arrives at once
            if amb.pcm_accum.len() > WINDOW_SAMPLES * 8 {
                let excess = amb.pcm_accum.len() - WINDOW_SAMPLES * 4;
                amb.pcm_accum.drain(..excess);
            }
            while amb.pcm_accum.len() >= WINDOW_SAMPLES {
                let (bands, rms) = analyze_bands_raw(&amb.pcm_accum[..WINDOW_SAMPLES]);
                amb.history.push_back((now, bands, rms));
                amb.pcm_accum.drain(..AMBIENT_HOP_SAMPLES);
            }
            amb.prune(now);
            while amb.history.len() > 64 {
                amb.history.pop_front();
            }
        }
    }

    fn ambient_envelope(&self) -> (bool, [f32; 16], f32) {
        if let Ok(mut amb) = self.ambient_ref.lock() {
            let now = Instant::now();
            amb.prune(now);
            if amb.history.is_empty() {
                return (false, [0.0; 16], 0.0);
            }
            let mut max_bands = [0.0_f32; 16];
            let mut max_rms = 0.0_f32;
            for (_, b, r) in &amb.history {
                if *r > max_rms {
                    max_rms = *r;
                }
                for i in 0..16 {
                    if b[i] > max_bands[i] {
                        max_bands[i] = b[i];
                    }
                }
            }
            return (true, max_bands, max_rms);
        }
        (false, [0.0; 16], 0.0)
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

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum SampleFormat {
    /// 32-bit IEEE float mono at 22050 Hz (parec / pw-record)
    F32LeMono,
    /// 16-bit signed PCM mono at 22050 Hz (ALSA arecord)
    S16LeMono,
    /// 16-bit signed PCM stereo at 44100 Hz (standard mpd / ALSA FIFO pipe, 2:1 decimated to 22050 Hz mono)
    S16LeStereo44k,
}

impl SampleFormat {
    fn frame_bytes(self) -> usize {
        match self {
            SampleFormat::F32LeMono => WINDOW_SAMPLES * 4,
            SampleFormat::S16LeMono => WINDOW_SAMPLES * 2,
            // 2 channels * 2 bytes * 2x sample rate (44100 -> 22050)
            SampleFormat::S16LeStereo44k => WINDOW_SAMPLES * 8,
        }
    }

    fn decode_into(self, raw: &[u8], out: &mut [f32]) {
        match self {
            SampleFormat::F32LeMono => {
                for (i, chunk) in raw.chunks_exact(4).take(out.len()).enumerate() {
                    out[i] = f32::from_le_bytes([chunk[0], chunk[1], chunk[2], chunk[3]]);
                }
            }
            SampleFormat::S16LeMono => {
                for (i, chunk) in raw.chunks_exact(2).take(out.len()).enumerate() {
                    out[i] = i16::from_le_bytes([chunk[0], chunk[1]]) as f32 / 32768.0;
                }
            }
            SampleFormat::S16LeStereo44k => {
                for (i, chunk) in raw.chunks_exact(8).take(out.len()).enumerate() {
                    let l0 = i16::from_le_bytes([chunk[0], chunk[1]]) as f32;
                    let r0 = i16::from_le_bytes([chunk[2], chunk[3]]) as f32;
                    let l1 = i16::from_le_bytes([chunk[4], chunk[5]]) as f32;
                    let r1 = i16::from_le_bytes([chunk[6], chunk[7]]) as f32;
                    out[i] = ((l0 + r0 + l1 + r1) * 0.25) / 32768.0;
                }
            }
        }
    }
}

enum CaptureSource {
    Process {
        stdout: std::process::ChildStdout,
        format: SampleFormat,
    },
    Fifo {
        file: std::fs::File,
        format: SampleFormat,
    },
}

impl CaptureSource {
    fn format(&self) -> SampleFormat {
        match self {
            CaptureSource::Process { format, .. } | CaptureSource::Fifo { format, .. } => *format,
        }
    }
}

fn alsa_has_loopback_card() -> bool {
    std::fs::read_to_string("/proc/asound/cards")
        .map(|s| s.contains("Loopback"))
        .unwrap_or(false)
}

fn spawn_arecord(device: &str) -> Option<Child> {
    Command::new("arecord")
        .args([
            "-q",
            "-t",
            "raw",
            "-f",
            "S16_LE",
            "-r",
            "22050",
            "-c",
            "1",
            "-B",
            "20000",
            "-D",
            device,
        ])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()
}

/// Opens the selected audio capture backend chain cleanly:
/// - Default (`alsa_mode == false`): PipeWire / PulseAudio (`parec` -> `pw-record`).
/// - ALSA Architecture (`alsa_mode == true`): FIFO (if path given) or ALSA `arecord` (`device` or `Loopback` -> `default`).
fn open_capture_source(
    state: &AudioState,
    alsa_mode: bool,
    alsa_device: &str,
    step: usize,
) -> Option<(CaptureSource, usize)> {
    if !alsa_mode {
        // Dedicated PipeWire / PulseAudio chain (never invokes ALSA).
        let candidates = 2usize;
        let idx = step % candidates;
        for offset in 0..candidates {
            let pick = (idx + offset) % candidates;
            let child_opt = match pick {
                0 => Command::new("parec")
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
                    .spawn()
                    .ok(),
                _ => Command::new("pw-record")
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
                    .ok(),
            };
            if let Some(mut child) = child_opt {
                if let Some(stdout) = child.stdout.take() {
                    let mut slot = state.active_child.lock().unwrap();
                    *slot = Some(child);
                    return Some((
                        CaptureSource::Process {
                            stdout,
                            format: SampleFormat::F32LeMono,
                        },
                        pick,
                    ));
                }
                let _ = child.kill();
                let _ = child.wait();
            }
        }
        return None;
    }

    // Dedicated ALSA Architecture chain (never invokes PipeWire / PulseAudio).
    let dev = alsa_device.trim();
    if dev.starts_with('/') && Path::new(dev).exists() {
        // Linux O_NONBLOCK (asm-generic/fcntl.h: 0o4000) keeps shutdown/reconfig non-blocking.
        const LINUX_O_NONBLOCK: i32 = 0o4000;
        if let Ok(file) = OpenOptions::new()
            .read(true)
            .custom_flags(LINUX_O_NONBLOCK)
            .open(dev)
        {
            return Some((
                CaptureSource::Fifo {
                    file,
                    format: SampleFormat::S16LeStereo44k,
                },
                0,
            ));
        }
    }

    let mut devices: Vec<String> = Vec::new();
    if !dev.is_empty() && !dev.starts_with('/') {
        devices.push(dev.to_string());
    } else {
        if alsa_has_loopback_card() {
            devices.push("plughw:Loopback,1,0".to_string());
            devices.push("hw:Loopback,1,0".to_string());
        }
        devices.push("default".to_string());
    }

    let count = devices.len();
    let start = step % count;
    for offset in 0..count {
        let pick = (start + offset) % count;
        if let Some(mut child) = spawn_arecord(&devices[pick]) {
            if let Some(stdout) = child.stdout.take() {
                let mut slot = state.active_child.lock().unwrap();
                *slot = Some(child);
                return Some((
                    CaptureSource::Process {
                        stdout,
                        format: SampleFormat::S16LeMono,
                    },
                    pick,
                ));
            }
            let _ = child.kill();
            let _ = child.wait();
        }
    }
    None
}

/// Reads exactly `buf.len()` bytes from either a blocking pipe or a non-blocking FIFO while
/// staying responsive to pause/disable/backend switches.
fn read_capture_frame(
    source: &mut CaptureSource,
    buf: &mut [u8],
    state: &AudioState,
    expected_gen: u32,
) -> Result<bool, ()> {
    match source {
        CaptureSource::Process { stdout, .. } => {
            stdout.read_exact(buf).map(|()| true).map_err(|_| ())
        }
        CaptureSource::Fifo { file, .. } => {
            let mut filled = 0usize;
            while filled < buf.len() {
                if !state.should_capture()
                    || state.backend_gen.load(Ordering::Acquire) != expected_gen
                {
                    return Err(());
                }
                match file.read(&mut buf[filled..]) {
                    Ok(0) => {
                        // Writer not connected or paused; return silent frame without spinning CPU.
                        return Ok(false);
                    }
                    Ok(n) => {
                        filled += n;
                    }
                    Err(e) if e.kind() == io::ErrorKind::WouldBlock => {
                        if filled == 0 {
                            thread::sleep(Duration::from_millis(20));
                            return Ok(false);
                        }
                        thread::sleep(Duration::from_millis(5));
                    }
                    Err(_) => return Err(()),
                }
            }
            Ok(true)
        }
    }
}

pub fn spawn_audio_worker(state: Arc<AudioState>, on_audio_active: impl Fn() + Send + 'static) {
    let _ = thread::Builder::new()
        .name("rwall-audio".to_string())
        .spawn(move || {
            let mut raw_buf = vec![0u8; WINDOW_SAMPLES * 8];
            let mut samples = vec![0.0_f32; WINDOW_SAMPLES];
            let mut backend_step: usize = 0;

            loop {
                // Sleep at 0% CPU whenever audio reactivity is disabled or Game Mode is paused.
                {
                    let mut guard = state.wake_lock.lock().unwrap();
                    while !state.should_capture() {
                        guard = state.wake_cv.wait(guard).unwrap();
                    }
                }

                let backend_epoch = state.backend_gen.load(Ordering::Acquire);
                let alsa_mode = state.alsa_mode();
                let alsa_device = state.alsa_device();

                let Some((mut source, chosen_idx)) =
                    open_capture_source(&state, alsa_mode, &alsa_device, backend_step)
                else {
                    backend_step = backend_step.wrapping_add(1);
                    thread::sleep(Duration::from_secs(2));
                    continue;
                };

                // Re-check immediately in case pause/disable/backend change raced with process spawn.
                if !state.should_capture()
                    || state.backend_gen.load(Ordering::Acquire) != backend_epoch
                {
                    state.kill_active_child();
                }

                let frame_bytes = source.format().frame_bytes();
                let format = source.format();
                let mut smooth = [0.0_f32; 16];
                let mut peaks = [0.0_f32; 16];
                let mut peak_hold = [0u8; 16];
                let mut agc_peak = 0.08_f32;
                let mut presence = 0.0_f32;
                let mut silent_frames: u32 = 0;
                let mut received_frames: u64 = 0;
                let mut last_notify = Instant::now() - Duration::from_secs(1);
                let mut was_visible = false;

                while state.should_capture()
                    && state.backend_gen.load(Ordering::Acquire) == backend_epoch
                {
                    let has_data = match read_capture_frame(
                        &mut source,
                        &mut raw_buf[..frame_bytes],
                        &state,
                        backend_epoch,
                    ) {
                        Ok(flag) => flag,
                        Err(()) => break,
                    };

                    if has_data {
                        received_frames = received_frames.saturating_add(1);
                        format.decode_into(&raw_buf[..frame_bytes], &mut samples);
                    } else {
                        samples.fill(0.0);
                    }

                    let (raw_bands, rms) = analyze_bands_raw(&samples);
                    let (amb_present, amb_bands, amb_rms) = state.ambient_envelope();

                    let (eff_bands, is_audible) = if amb_present && amb_rms > 0.0002 {
                        // Margin 1.55 covers stereo->mono phase correlation (up to sqrt(2) = 1.414)
                        // plus PipeWire/FFmpeg buffering jitter so rain/forest ambient never moves EQ/Circle.
                        const AMBIENT_MARGIN: f32 = 1.55;
                        let mut clean = [0.0_f32; 16];
                        let mut clean_max = 0.0_f32;
                        for i in 0..16 {
                            let v = (raw_bands[i] - amb_bands[i] * AMBIENT_MARGIN).max(0.0);
                            clean[i] = v;
                            if v > clean_max {
                                clean_max = v;
                            }
                        }
                        let amb_sq = (amb_rms * AMBIENT_MARGIN) * (amb_rms * AMBIENT_MARGIN);
                        let clean_rms = (rms * rms - amb_sq).max(0.0).sqrt();
                        let audible = has_data && clean_rms > 0.0018 && clean_max > 0.015;
                        (clean, audible)
                    } else {
                        // Detect audible music vs silence (noise gate ~ -58 dBFS)
                        (raw_bands, has_data && rms > 0.0012)
                    };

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
                    let frame_max = eff_bands.iter().copied().fold(0.0_f32, f32::max);
                    if frame_max > agc_peak {
                        agc_peak = agc_peak * 0.75 + frame_max * 0.25;
                    } else {
                        agc_peak = (agc_peak * 0.992).max(0.035);
                    }

                    let mut any_visible = presence > 0.004;
                    for i in 0..16 {
                        let norm = if is_audible {
                            let scaled = eff_bands[i] / agc_peak;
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

                drop(source);
                if let Some(mut child) = state.active_child.lock().unwrap().take() {
                    let _ = child.kill();
                    let _ = child.wait();
                }
                state.reset_levels();
                // Notify once so visualizers fade cleanly off on stop
                on_audio_active();

                // If the backend changed explicitly, start the new chain from index 0 immediately.
                if state.backend_gen.load(Ordering::Acquire) != backend_epoch {
                    backend_step = 0;
                } else if state.should_capture() {
                    if received_frames == 0 {
                        // Candidate exited immediately (e.g. parec without pulse daemon or missing loopback):
                        // advance to next candidate in the active chain cleanly.
                        backend_step = chosen_idx.wrapping_add(1);
                        thread::sleep(Duration::from_millis(600));
                    } else {
                        // Candidate worked fine previously; retry the same one after a short pause.
                        backend_step = chosen_idx;
                        thread::sleep(Duration::from_millis(300));
                    }
                }
            }
        });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sample_formats_decode_cleanly() {
        let mut out = [0.0_f32; 2];

        let mut f32_bytes = Vec::new();
        f32_bytes.extend_from_slice(&0.5_f32.to_le_bytes());
        f32_bytes.extend_from_slice(&(-0.25_f32).to_le_bytes());
        SampleFormat::F32LeMono.decode_into(&f32_bytes, &mut out);
        assert!((out[0] - 0.5).abs() < 1e-6);
        assert!((out[1] + 0.25).abs() < 1e-6);

        let mut s16_bytes = Vec::new();
        s16_bytes.extend_from_slice(&16384_i16.to_le_bytes());
        s16_bytes.extend_from_slice(&(-8192_i16).to_le_bytes());
        SampleFormat::S16LeMono.decode_into(&s16_bytes, &mut out);
        assert!((out[0] - 0.5).abs() < 1e-4);
        assert!((out[1] + 0.25).abs() < 1e-4);

        // Stereo 44.1kHz decimated 2:1 to mono 22.05kHz
        let mut stereo_bytes = Vec::new();
        for &v in &[16384_i16, 16384, 16384, 16384, -8192, -8192, -8192, -8192] {
            stereo_bytes.extend_from_slice(&v.to_le_bytes());
        }
        SampleFormat::S16LeStereo44k.decode_into(&stereo_bytes, &mut out);
        assert!((out[0] - 0.5).abs() < 1e-4);
        assert!((out[1] + 0.25).abs() < 1e-4);
    }

    #[test]
    fn backend_toggle_updates_mode_and_device() {
        let state = AudioState::new();
        assert!(!state.alsa_mode());
        assert_eq!(state.alsa_device(), "");
        state.set_backend(true, "  plughw:Loopback,1,0  ");
        assert!(state.alsa_mode());
        assert_eq!(state.alsa_device(), "plughw:Loopback,1,0");
        state.set_backend(false, "");
        assert!(!state.alsa_mode());
        assert_eq!(state.alsa_device(), "");
    }

    #[test]
    fn ambient_reference_cancels_self_but_preserves_music() {
        let state = AudioState::new();
        // Synthesize a broadband rain-like signal (pseudo-random deterministic)
        let mut rain = vec![0.0_f32; WINDOW_SAMPLES * 2];
        let mut seed: u32 = 0x1234_5678;
        for s in &mut rain {
            seed = seed.wrapping_mul(1664525).wrapping_add(1013904223);
            let u = ((seed >> 8) as f32 / 16777216.0) * 2.0 - 1.0;
            *s = u * 0.25;
        }
        state.push_ambient_pcm(&rain, 0.5);
        let (present, amb_bands, amb_rms) = state.ambient_envelope();
        assert!(present);
        assert!(amb_rms > 0.01);

        // Captured system audio = ONLY the same rain at 0.5 volume
        let captured_only_rain: Vec<f32> = rain[..WINDOW_SAMPLES].iter().map(|s| s * 0.5).collect();
        let (raw_rain, rms_rain) = analyze_bands_raw(&captured_only_rain);
        let clean_rain_max = raw_rain
            .iter()
            .zip(amb_bands.iter())
            .map(|(r, a)| (r - a * 1.55).max(0.0))
            .fold(0.0_f32, f32::max);
        let clean_rms_rain = (rms_rain * rms_rain - (amb_rms * 1.55).powi(2)).max(0.0).sqrt();
        assert_eq!(clean_rain_max, 0.0);
        assert_eq!(clean_rms_rain, 0.0);

        // Captured system audio = rain + 100 Hz musical kick sine wave
        let captured_mix: Vec<f32> = captured_only_rain
            .iter()
            .enumerate()
            .map(|(i, &r)| r + 0.45 * (2.0 * PI * 110.0 * (i as f32) / SAMPLE_RATE).sin())
            .collect();
        let (raw_mix, rms_mix) = analyze_bands_raw(&captured_mix);
        let clean_kick = (raw_mix[2] - amb_bands[2] * 1.55).max(0.0);
        let clean_rms_mix = (rms_mix * rms_mix - (amb_rms * 1.55).powi(2)).max(0.0).sqrt();
        assert!(clean_kick > 0.2, "expected 110Hz music band to punch through, got {clean_kick}");
        assert!(clean_rms_mix > 0.1, "expected mixed RMS to exceed rain floor, got {clean_rms_mix}");
    }

    #[test]
    fn ambient_nan_inputs_do_not_poison_fft() {
        let state = AudioState::new();
        let bad = vec![f32::NAN; WINDOW_SAMPLES];
        state.push_ambient_pcm(&bad, f32::NAN);
        let (present, bands, rms) = state.ambient_envelope();
        assert!(!present);
        assert_eq!(rms, 0.0);
        assert!(bands.iter().all(|v| v.is_finite()));

        state.push_ambient_pcm(&bad, 0.5);
        let (_, bands2, rms2) = state.ambient_envelope();
        assert!(rms2.is_finite());
        assert!(bands2.iter().all(|v| v.is_finite()));
    }
}
