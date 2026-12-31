use crate::decoder::{FrameBuffer, PixelFormat};
use image::RgbImage;
use std::ffi::{CString, c_char, c_int, c_void};
use std::path::Path;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Duration;

static HWACCEL_ENABLED: AtomicBool = AtomicBool::new(true);

pub fn set_hwaccel_enabled(enabled: bool) {
    HWACCEL_ENABLED.store(enabled, Ordering::Relaxed);
}

pub fn hwaccel_enabled() -> bool {
    if let Ok(v) = std::env::var("RWALL_HWACCEL") {
        if matches!(v.trim(), "0" | "false" | "off" | "no") {
            return false;
        }
    }
    HWACCEL_ENABLED.load(Ordering::Relaxed)
}

#[repr(C)]
struct RawVideoDecoder {
    _private: [u8; 0],
}

#[repr(C)]
struct RawVideoFrame {
    width: u32,
    height: u32,
    duration_ms: u32,
    color_flags: u32,
    format: u32,
    data: *mut u8,
    data_len: usize,
}

type RWallAllocFn = extern "C" fn(len: usize, ctx: *mut c_void) -> *mut u8;

extern "C" fn rust_vec_alloc(len: usize, ctx: *mut c_void) -> *mut u8 {
    if ctx.is_null() || len == 0 {
        return std::ptr::null_mut();
    }
    let vec = unsafe { &mut *(ctx as *mut Vec<u8>) };
    vec.clear();
    if vec.try_reserve_exact(len).is_err() {
        return std::ptr::null_mut();
    }
    // Safety: rwall_ffmpeg.c initializes all `len` bytes of Y, U, V before returning success.
    unsafe {
        vec.set_len(len);
    }
    vec.as_mut_ptr()
}

unsafe extern "C" {
    fn rwall_video_open(
        path: *const c_char,
        enable_hwaccel: c_int,
        out_using_hwaccel: *mut c_int,
    ) -> *mut RawVideoDecoder;
    fn rwall_video_next_frame(
        dec: *mut RawVideoDecoder,
        out: *mut RawVideoFrame,
        alloc_fn: RWallAllocFn,
        alloc_ctx: *mut c_void,
    ) -> c_int;
    fn rwall_video_rewind(dec: *mut RawVideoDecoder) -> c_int;
    fn rwall_video_is_hwaccel(dec: *const RawVideoDecoder) -> c_int;
    fn rwall_video_close(dec: *mut RawVideoDecoder);
    fn rwall_video_extract_thumb_rgb(
        path: *const c_char,
        max_dim: u32,
        alloc_fn: RWallAllocFn,
        alloc_ctx: *mut c_void,
        out_w: *mut u32,
        out_h: *mut u32,
    ) -> c_int;
}

/// Extracts a fast RGB thumbnail directly from a video file (no GPU/VA-API overhead).
pub fn extract_video_thumbnail(path: &Path, max_dim: u32) -> Result<RgbImage, String> {
    let path_str = path.to_string_lossy();
    let c_path = CString::new(path_str.as_ref())
        .map_err(|_| format!("invalid path with NUL byte: {}", path.display()))?;
    let mut data = Vec::<u8>::new();
    let mut w: u32 = 0;
    let mut h: u32 = 0;
    let rc = unsafe {
        rwall_video_extract_thumb_rgb(
            c_path.as_ptr(),
            max_dim.clamp(32, 1024),
            rust_vec_alloc,
            (&mut data as *mut Vec<u8>).cast::<c_void>(),
            &mut w,
            &mut h,
        )
    };
    if rc != 0 || w == 0 || h == 0 {
        return Err(format!("failed to extract video thumbnail for '{}'", path.display()));
    }
    RgbImage::from_raw(w, h, data)
        .ok_or_else(|| format!("invalid RGB thumbnail dimensions {w}x{h}"))
}

pub enum VideoStep {
    Frame(Arc<FrameBuffer>, Duration),
    Eof,
}

pub struct VideoDecoder {
    raw: *mut RawVideoDecoder,
}

// FFmpeg decoder instance is exclusively owned by a single playback thread at a time.
unsafe impl Send for VideoDecoder {}

impl Drop for VideoDecoder {
    fn drop(&mut self) {
        if !self.raw.is_null() {
            unsafe {
                rwall_video_close(self.raw);
            }
            self.raw = std::ptr::null_mut();
        }
    }
}

pub fn is_video_path(path: &Path) -> bool {
    let Some(ext) = path.extension().and_then(|e| e.to_str()) else {
        return false;
    };
    matches!(
        ext.to_ascii_lowercase().as_str(),
        "mp4" | "webm" | "mkv" | "mov" | "m4v" | "avi" | "ogv" | "ts" | "m2ts"
    )
}

impl VideoDecoder {
    pub fn open(path: &Path, enable_hwaccel: bool) -> Result<Self, String> {
        let path_str = path.to_string_lossy();
        let c_path = CString::new(path_str.as_ref())
            .map_err(|_| format!("invalid path with NUL byte: {}", path.display()))?;
        let mut _using_hw: c_int = 0;
        let raw = unsafe {
            rwall_video_open(
                c_path.as_ptr(),
                if enable_hwaccel { 1 } else { 0 },
                &mut _using_hw,
            )
        };
        if raw.is_null() {
            return Err(format!("failed to open video '{}'", path.display()));
        }
        Ok(Self { raw })
    }

    /// Opens a video with VA-API hardware decoding enabled (if allowed), automatically
    /// falling back to multi-threaded CPU decoding if the first frame fails under VA-API.
    pub fn open_with_first_frame(
        path: &Path,
    ) -> Result<(Self, Arc<FrameBuffer>, Duration), String> {
        if hwaccel_enabled() {
            if let Ok(mut hw_dec) = Self::open(path, true) {
                if let Ok(VideoStep::Frame(fb, dur)) = hw_dec.next_frame() {
                    return Ok((hw_dec, fb, dur));
                }
            }
        }
        let mut sw_dec = Self::open(path, false)?;
        match sw_dec.next_frame()? {
            VideoStep::Frame(fb, dur) => Ok((sw_dec, fb, dur)),
            VideoStep::Eof => Err(format!("video '{}' contains no frames", path.display())),
        }
    }

    pub fn is_hwaccel(&self) -> bool {
        if self.raw.is_null() {
            return false;
        }
        unsafe { rwall_video_is_hwaccel(self.raw) != 0 }
    }

    pub fn next_frame(&mut self) -> Result<VideoStep, String> {
        let mut raw_frame = RawVideoFrame {
            width: 0,
            height: 0,
            duration_ms: 0,
            color_flags: 0,
            format: 1,
            data: std::ptr::null_mut(),
            data_len: 0,
        };
        let mut data = Vec::<u8>::new();

        let rc = unsafe {
            rwall_video_next_frame(
                self.raw,
                &mut raw_frame,
                rust_vec_alloc,
                (&mut data as *mut Vec<u8>).cast::<c_void>(),
            )
        };
        if rc == 0 {
            return Ok(VideoStep::Eof);
        }
        if rc < 0 || data.is_empty() {
            return Err("video frame decode failed".to_string());
        }

        let fb = Arc::new(FrameBuffer {
            width: raw_frame.width,
            height: raw_frame.height,
            format: if raw_frame.format == 2 {
                PixelFormat::Nv12
            } else {
                PixelFormat::Yuv420p
            },
            color_flags: raw_frame.color_flags,
            data,
        });
        let dur = Duration::from_millis(u64::from(raw_frame.duration_ms.max(8)));
        Ok(VideoStep::Frame(fb, dur))
    }

    pub fn rewind(&mut self) -> Result<(), String> {
        let rc = unsafe { rwall_video_rewind(self.raw) };
        if rc < 0 {
            Err("failed to rewind video".to_string())
        } else {
            Ok(())
        }
    }
}
