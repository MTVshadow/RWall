use crate::decoder::{FrameBuffer, PixelFormat};
use std::process::{Command, Stdio};
use std::sync::Mutex;

static LAST_PLASMA_ACCENT: Mutex<Option<String>> = Mutex::new(None);

#[inline]
fn rgb_to_hsv(r: f32, g: f32, b: f32) -> (f32, f32, f32) {
    let max = r.max(g).max(b);
    let min = r.min(g).min(b);
    let d = max - min;
    let s = if max > 1e-4 { d / max } else { 0.0 };
    let h = if d < 1e-4 {
        0.0
    } else if (max - r).abs() < 1e-5 {
        ((g - b) / d).rem_euclid(6.0) / 6.0
    } else if (max - g).abs() < 1e-5 {
        (((b - r) / d) + 2.0) / 6.0
    } else {
        (((r - g) / d) + 4.0) / 6.0
    };
    (h, s, max)
}

#[inline]
fn hsv_to_rgb(h: f32, s: f32, v: f32) -> [f32; 3] {
    let h6 = h.rem_euclid(1.0) * 6.0;
    let c = v * s;
    let x = c * (1.0 - (h6 % 2.0 - 1.0).abs());
    let m = v - c;
    let (r, g, b) = match h6 as i32 {
        0 => (c, x, 0.0),
        1 => (x, c, 0.0),
        2 => (0.0, c, x),
        3 => (0.0, x, c),
        4 => (x, 0.0, c),
        _ => (c, 0.0, x),
    };
    [r + m, g + m, b + m]
}

#[inline]
fn sample_pixel_rgb(frame: &FrameBuffer, x: u32, y: u32) -> [f32; 3] {
    let w = frame.width as usize;
    let h = frame.height as usize;
    let xi = (x as usize).min(w.saturating_sub(1));
    let yi = (y as usize).min(h.saturating_sub(1));

    match frame.format {
        PixelFormat::Rgba8 => {
            let idx = (yi * w + xi) * 4;
            if idx + 3 < frame.data.len() {
                [
                    f32::from(frame.data[idx]) / 255.0,
                    f32::from(frame.data[idx + 1]) / 255.0,
                    f32::from(frame.data[idx + 2]) / 255.0,
                ]
            } else {
                [0.5, 0.5, 0.5]
            }
        }
        PixelFormat::Yuv420p | PixelFormat::Nv12 => {
            let y_size = w * h;
            let uv_w = w / 2;
            let uv_h = h / 2;
            let uv_size = uv_w * uv_h;
            if uv_w == 0 || uv_h == 0 || frame.data.len() < y_size + uv_size * 2 {
                return [0.5, 0.5, 0.5];
            }
            let y_raw = f32::from(frame.data[yi * w + xi]) / 255.0;
            let (u_raw, v_raw) = if frame.format == PixelFormat::Nv12 {
                let uv_off = y_size + (yi / 2) * (uv_w * 2) + (xi / 2) * 2;
                (
                    f32::from(frame.data[uv_off]) / 255.0 - 0.5,
                    f32::from(frame.data[uv_off + 1]) / 255.0 - 0.5,
                )
            } else {
                let uv_idx = (yi / 2) * uv_w + (xi / 2);
                (
                    f32::from(frame.data[y_size + uv_idx]) / 255.0 - 0.5,
                    f32::from(frame.data[y_size + uv_size + uv_idx]) / 255.0 - 0.5,
                )
            };
            let full_range = (frame.color_flags & 1) != 0;
            let y_val = if full_range {
                y_raw
            } else {
                (y_raw - 16.0 / 255.0) * 1.16438
            };
            let u = if full_range { u_raw } else { u_raw * 1.13839 };
            let v = if full_range { v_raw } else { v_raw * 1.13839 };
            let r = (y_val + 1.5748 * v).clamp(0.0, 1.0);
            let g = (y_val - 0.1873 * u - 0.4681 * v).clamp(0.0, 1.0);
            let b = (y_val + 1.8556 * u).clamp(0.0, 1.0);
            [r, g, b]
        }
    }
}

/// Extracts two vivid dominant accent colors `(primary, secondary)` from a wallpaper frame in <1 ms.
/// Works identically for RGBA8 images/GIFs and YUV420P videos.
pub fn extract_palette(frame: &FrameBuffer) -> ([f32; 3], [f32; 3]) {
    const BUCKETS: usize = 12;
    let mut weight = [0.0_f32; BUCKETS];
    let mut sum_r = [0.0_f32; BUCKETS];
    let mut sum_g = [0.0_f32; BUCKETS];
    let mut sum_b = [0.0_f32; BUCKETS];

    let mut avg_r = 0.0_f32;
    let mut avg_g = 0.0_f32;
    let mut avg_b = 0.0_f32;
    let mut total_samples = 0.0_f32;

    if frame.width == 0 || frame.height == 0 {
        return ([0.45, 0.85, 1.0], [0.85, 0.55, 1.0]);
    }

    let grid = 40u32;
    let step_x = (frame.width / grid).max(1);
    let step_y = (frame.height / grid).max(1);

    let mut y = step_y / 2;
    while y < frame.height {
        let mut x = step_x / 2;
        while x < frame.width {
            let [r, g, b] = sample_pixel_rgb(frame, x, y);
            avg_r += r;
            avg_g += g;
            avg_b += b;
            total_samples += 1.0;

            let (h, s, v) = rgb_to_hsv(r, g, b);
            // Prefer chromatic, reasonably bright pixels for vibrant accents.
            if s > 0.16 && v > 0.15 {
                let w = s * s * (0.35 + 0.65 * v);
                let idx = ((h * BUCKETS as f32) as usize).min(BUCKETS - 1);
                weight[idx] += w;
                sum_r[idx] += r * w;
                sum_g[idx] += g * w;
                sum_b[idx] += b * w;
            }
            x += step_x;
        }
        y += step_y;
    }

    // Find top hue bucket.
    let mut best1 = None;
    let mut best1_w = 0.0_f32;
    for i in 0..BUCKETS {
        if weight[i] > best1_w {
            best1_w = weight[i];
            best1 = Some(i);
        }
    }

    let Some(i1) = best1 else {
        // Pure monochrome/gray wallpaper: derive clean luminous silver-blue accents.
        let luma = if total_samples > 0.0 {
            ((avg_r + avg_g + avg_b) / (3.0 * total_samples)).clamp(0.45, 0.92)
        } else {
            0.85
        };
        return ([luma, luma, (luma + 0.06).min(1.0)], [0.75, 0.82, 0.95]);
    };

    let mut c1 = [
        sum_r[i1] / weight[i1],
        sum_g[i1] / weight[i1],
        sum_b[i1] / weight[i1],
    ];
    // Lift dark accents slightly so UI/visualizers remain luminous and readable.
    let (h1, s1, v1) = rgb_to_hsv(c1[0], c1[1], c1[2]);
    c1 = hsv_to_rgb(h1, s1.clamp(0.35, 0.92), v1.clamp(0.65, 0.98));

    // Find a distinct secondary bucket at least 2 hue steps away.
    let mut best2 = None;
    let mut best2_w = 0.0_f32;
    for i in 0..BUCKETS {
        let dist = ((i as isize - i1 as isize).abs()).min(BUCKETS as isize - (i as isize - i1 as isize).abs());
        if dist >= 2 && weight[i] > best2_w {
            best2_w = weight[i];
            best2 = Some(i);
        }
    }

    let c2 = if let Some(i2) = best2 {
        let raw = [
            sum_r[i2] / weight[i2],
            sum_g[i2] / weight[i2],
            sum_b[i2] / weight[i2],
        ];
        let (h2, s2, v2) = rgb_to_hsv(raw[0], raw[1], raw[2]);
        hsv_to_rgb(h2, s2.clamp(0.35, 0.92), v2.clamp(0.68, 0.98))
    } else {
        // Analogous harmonious shift (+50 deg on color wheel).
        hsv_to_rgb((h1 + 0.14) % 1.0, (s1 * 0.95).clamp(0.35, 0.90), 0.92)
    };

    (c1, c2)
}

pub fn rgb_to_hex(rgb: [f32; 3]) -> String {
    let r = (rgb[0].clamp(0.0, 1.0) * 255.0).round() as u8;
    let g = (rgb[1].clamp(0.0, 1.0) * 255.0).round() as u8;
    let b = (rgb[2].clamp(0.0, 1.0) * 255.0).round() as u8;
    format!("#{r:02X}{g:02X}{b:02X}")
}

/// Non-blocking sync of KDE Plasma's global accent color (`plasma-apply-colorscheme`).
pub fn sync_plasma_accent_color(rgb: [f32; 3]) {
    let hex = rgb_to_hex(rgb);
    {
        let mut last = LAST_PLASMA_ACCENT.lock().unwrap();
        if last.as_deref() == Some(hex.as_str()) {
            return;
        }
        *last = Some(hex.clone());
    }
    let _ = std::thread::Builder::new()
        .name("rwall-plasma-accent".to_string())
        .spawn(move || {
            let _ = Command::new("plasma-apply-colorscheme")
                .args(["--accent-color", &hex])
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status();
        });
}
