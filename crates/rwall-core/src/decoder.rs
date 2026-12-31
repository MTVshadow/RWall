use crate::video::{VideoDecoder, is_video_path};
use gif::{ColorOutput, DecodeOptions, DisposalMethod};
use image::codecs::gif::GifDecoder;
use image::codecs::png::PngDecoder;
use image::codecs::webp::WebPDecoder;
use image::{AnimationDecoder, DynamicImage, Frame, ImageBuffer, ImageFormat, ImageReader, Rgba};
use std::io::Cursor;
use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

/// Pixel layout of a decoded frame.
#[repr(u32)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PixelFormat {
    Rgba8 = 0,
    /// Planar YUV420P: contiguous Y (w*h) + U ((w/2)*(h/2)) + V ((w/2)*(h/2)).
    Yuv420p = 1,
    /// Semi-planar NV12: contiguous Y (w*h) + interleaved UV (w*(h/2)).
    Nv12 = 2,
}

/// Immutable decoded pixel buffer shared across views with zero copy.
#[derive(Debug)]
pub struct FrameBuffer {
    pub width: u32,
    pub height: u32,
    pub format: PixelFormat,
    /// Video color flags: bit0 = full_range, bit1 = bt601 (0 = bt709).
    pub color_flags: u32,
    pub data: Vec<u8>,
}

impl FrameBuffer {
    /// Creates a 1x1 solid RGBA frame (used for `rwall clear` and fallback).
    pub fn solid_color(rgba: [u8; 4]) -> Arc<Self> {
        Arc::new(Self {
            width: 1,
            height: 1,
            format: PixelFormat::Rgba8,
            color_flags: 0,
            data: rgba.to_vec(),
        })
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AnimFormat {
    Gif,
    WebP,
    Apng,
}

/// Result of opening a static image, animated image, or video file.
pub enum OpenedMedia {
    Static(Arc<FrameBuffer>),
    Animated {
        first_frame: Arc<FrameBuffer>,
        first_delay: Duration,
        format: AnimFormat,
        /// Compressed source file kept in RAM so looping does zero disk I/O
        /// and avoids storing gigabytes of uncompressed RGBA frames.
        bytes: Arc<Vec<u8>>,
    },
    Video {
        first_frame: Arc<FrameBuffer>,
        first_delay: Duration,
        decoder: VideoDecoder,
    },
}

/// Maximum texture edge length before falling back to CPU downscale.
const MAX_TEXTURE_DIM: u32 = 8192;

fn normalize_delay(frame: &Frame) -> Duration {
    let (numer, denom) = frame.delay().numer_denom_ms();
    let ms = if denom == 0 {
        0
    } else {
        (u64::from(numer) / u64::from(denom)) as u64
    };
    // Standard browser/GIF behavior: 0ms means unspecified -> 100ms;
    // otherwise clamp tiny delays to 16ms (~60 FPS max for GIFs) so malformed
    // files never peg a CPU core.
    if ms == 0 {
        Duration::from_millis(100)
    } else {
        Duration::from_millis(ms.max(16))
    }
}

fn frame_to_buffer(frame: Frame) -> (Arc<FrameBuffer>, Duration) {
    let delay = normalize_delay(&frame);
    let mut rgba = frame.into_buffer();
    if rgba.width() > MAX_TEXTURE_DIM || rgba.height() > MAX_TEXTURE_DIM {
        rgba = DynamicImage::ImageRgba8(rgba)
            .thumbnail(MAX_TEXTURE_DIM, MAX_TEXTURE_DIM)
            .to_rgba8();
    }
    let (width, height) = rgba.dimensions();
    let fb = Arc::new(FrameBuffer {
        width,
        height,
        format: PixelFormat::Rgba8,
        color_flags: 0,
        data: rgba.into_raw(),
    });
    (fb, delay)
}

fn decode_static_bytes(bytes: &[u8], hint: Option<ImageFormat>, path: &Path) -> Result<Arc<FrameBuffer>, String> {
    let mut reader = ImageReader::new(Cursor::new(bytes));
    if let Some(fmt) = hint {
        reader.set_format(fmt);
    } else {
        reader = reader
            .with_guessed_format()
            .map_err(|e| format!("failed to detect format of '{}': {e}", path.display()))?;
    }

    let mut img = reader
        .decode()
        .map_err(|e| format!("failed to decode '{}': {e}", path.display()))?;

    if img.width() > MAX_TEXTURE_DIM || img.height() > MAX_TEXTURE_DIM {
        img = img.thumbnail(MAX_TEXTURE_DIM, MAX_TEXTURE_DIM);
    }

    let rgba = img.to_rgba8();
    let (width, height) = rgba.dimensions();
    Ok(Arc::new(FrameBuffer {
        width,
        height,
        format: PixelFormat::Rgba8,
        color_flags: 0,
        data: rgba.into_raw(),
    }))
}

/// Decodes a static image file directly into an RGBA8888 `FrameBuffer`.
pub fn decode_static_image(path: &Path) -> Result<Arc<FrameBuffer>, String> {
    let bytes = std::fs::read(path)
        .map_err(|e| format!("failed to read '{}': {e}", path.display()))?;
    let format = image::guess_format(&bytes)
        .ok()
        .or_else(|| ImageFormat::from_path(path).ok());
    decode_static_bytes(&bytes, format, path)
}

#[derive(Clone)]
struct SharedBytes(Arc<Vec<u8>>);

impl AsRef<[u8]> for SharedBytes {
    fn as_ref(&self) -> &[u8] {
        self.0.as_slice()
    }
}

/// Opens a static or animated image (GIF, animated WebP, APNG).
///
/// For animations, only the first frame is decoded synchronously so playback
/// starts in milliseconds while remaining frames stream on a background thread.
pub fn open_media(path: &Path) -> Result<OpenedMedia, String> {
    if is_video_path(path) {
        let (decoder, first_frame, first_delay) = VideoDecoder::open_with_first_frame(path)?;
        return Ok(OpenedMedia::Video {
            first_frame,
            first_delay,
            decoder,
        });
    }

    let bytes = Arc::new(
        std::fs::read(path)
            .map_err(|e| format!("failed to read '{}': {e}", path.display()))?,
    );
    let format = image::guess_format(&bytes)
        .ok()
        .or_else(|| ImageFormat::from_path(path).ok());

    match format {
        Some(ImageFormat::Gif) => {
            let (first_frame, first_delay, has_more) = {
                let dec = GifDecoder::new(Cursor::new(SharedBytes(Arc::clone(&bytes))))
                    .map_err(|e| format!("failed to open GIF '{}': {e}", path.display()))?;
                let mut frames = dec.into_frames();
                let first = frames
                    .next()
                    .ok_or_else(|| format!("GIF '{}' contains no frames", path.display()))?
                    .map_err(|e| format!("failed to decode first GIF frame: {e}"))?;
                let (ff, fd) = frame_to_buffer(first);
                let more = frames.next().is_some();
                (ff, fd, more)
            };

            if has_more {
                return Ok(OpenedMedia::Animated {
                    first_frame,
                    first_delay,
                    format: AnimFormat::Gif,
                    bytes,
                });
            }
            return Ok(OpenedMedia::Static(first_frame));
        }
        Some(ImageFormat::WebP) => {
            let anim_first = {
                let dec = WebPDecoder::new(Cursor::new(SharedBytes(Arc::clone(&bytes))))
                    .map_err(|e| format!("failed to open WebP '{}': {e}", path.display()))?;
                if dec.has_animation() {
                    let mut frames = dec.into_frames();
                    frames.next().and_then(Result::ok).map(frame_to_buffer)
                } else {
                    None
                }
            };
            if let Some((first_frame, first_delay)) = anim_first {
                return Ok(OpenedMedia::Animated {
                    first_frame,
                    first_delay,
                    format: AnimFormat::WebP,
                    bytes,
                });
            }
            return Ok(OpenedMedia::Static(decode_static_bytes(
                &bytes,
                Some(ImageFormat::WebP),
                path,
            )?));
        }
        Some(ImageFormat::Png) => {
            let anim_first = {
                let dec = PngDecoder::new(Cursor::new(SharedBytes(Arc::clone(&bytes))))
                    .map_err(|e| format!("failed to open PNG '{}': {e}", path.display()))?;
                if dec.is_apng().unwrap_or(false) {
                    let apng = dec
                        .apng()
                        .map_err(|e| format!("failed to open APNG '{}': {e}", path.display()))?;
                    let mut frames = apng.into_frames();
                    frames.next().and_then(Result::ok).map(frame_to_buffer)
                } else {
                    None
                }
            };
            if let Some((first_frame, first_delay)) = anim_first {
                return Ok(OpenedMedia::Animated {
                    first_frame,
                    first_delay,
                    format: AnimFormat::Apng,
                    bytes,
                });
            }
            return Ok(OpenedMedia::Static(decode_static_bytes(
                &bytes,
                Some(ImageFormat::Png),
                path,
            )?));
        }
        other => Ok(OpenedMedia::Static(decode_static_bytes(&bytes, other, path)?)),
    }
}

/// High-speed lossless 4:4:4 GIF decoder using indexed palette LUT + dirty-rect compositing.
/// Avoids per-frame full-canvas alpha compositing & redundant clones (~5x faster on 1080p GIFs).
struct FastGifDecoder {
    decoder: gif::Decoder<Cursor<SharedBytes>>,
    width: usize,
    height: usize,
    global_lut: [u32; 256],
    canvas: Vec<u32>,
    prev_dispose: DisposalMethod,
    prev_rect: (usize, usize, usize, usize),
    prev_backup: Vec<u32>,
}

impl FastGifDecoder {
    fn open(bytes: Arc<Vec<u8>>) -> Result<Self, String> {
        let mut opts = DecodeOptions::new();
        opts.set_color_output(ColorOutput::Indexed);
        let decoder = opts
            .read_info(Cursor::new(SharedBytes(bytes)))
            .map_err(|e| format!("GIF stream error: {e}"))?;
        let width = usize::from(decoder.width());
        let height = usize::from(decoder.height());
        if width == 0 || height == 0 {
            return Err("GIF has zero dimensions".to_string());
        }
        let mut global_lut = [0u32; 256];
        if let Some(pal) = decoder.global_palette() {
            Self::fill_lut(&mut global_lut, pal);
        }
        Ok(Self {
            decoder,
            width,
            height,
            global_lut,
            canvas: vec![0u32; width * height],
            prev_dispose: DisposalMethod::Keep,
            prev_rect: (0, 0, 0, 0),
            prev_backup: Vec::new(),
        })
    }

    #[inline]
    fn fill_lut(lut: &mut [u32; 256], pal: &[u8]) {
        let count = (pal.len() / 3).min(256);
        for i in 0..count {
            let p = i * 3;
            lut[i] = u32::from_ne_bytes([pal[p], pal[p + 1], pal[p + 2], 255]);
        }
    }

    fn apply_previous_disposal(&mut self) {
        let (x0, y0, x1, y1) = self.prev_rect;
        let rw = x1.saturating_sub(x0);
        if rw == 0 || y1 <= y0 {
            return;
        }
        match self.prev_dispose {
            DisposalMethod::Background => {
                for y in y0..y1 {
                    let start = y * self.width + x0;
                    self.canvas[start..start + rw].fill(0);
                }
            }
            DisposalMethod::Previous => {
                if self.prev_backup.len() == rw * (y1 - y0) {
                    for (row_idx, y) in (y0..y1).enumerate() {
                        let dst_start = y * self.width + x0;
                        let src_start = row_idx * rw;
                        self.canvas[dst_start..dst_start + rw]
                            .copy_from_slice(&self.prev_backup[src_start..src_start + rw]);
                    }
                }
            }
            DisposalMethod::Any | DisposalMethod::Keep => {}
        }
    }

    fn next_frame(&mut self) -> Option<Result<(Arc<FrameBuffer>, Duration), String>> {
        self.apply_previous_disposal();

        let frame = match self.decoder.read_next_frame() {
            Ok(Some(f)) => f,
            Ok(None) => return None,
            Err(e) => return Some(Err(e.to_string())),
        };

        let left = usize::from(frame.left);
        let top = usize::from(frame.top);
        let fw = usize::from(frame.width);
        let fh = usize::from(frame.height);
        let x0 = left.min(self.width);
        let y0 = top.min(self.height);
        let x1 = (left + fw).min(self.width);
        let y1 = (top + fh).min(self.height);
        let rw = x1.saturating_sub(x0);
        let rh = y1.saturating_sub(y0);

        if frame.dispose == DisposalMethod::Previous && rw > 0 && rh > 0 {
            self.prev_backup.clear();
            self.prev_backup.reserve(rw * rh);
            for y in y0..y1 {
                let start = y * self.width + x0;
                self.prev_backup
                    .extend_from_slice(&self.canvas[start..start + rw]);
            }
        }
        self.prev_dispose = frame.dispose;
        self.prev_rect = (x0, y0, x1, y1);

        let mut local_lut = [0u32; 256];
        let lut: &[u32; 256] = if let Some(ref pal) = frame.palette {
            Self::fill_lut(&mut local_lut, pal);
            &local_lut
        } else {
            &self.global_lut
        };

        let buf = frame.buffer.as_ref();
        if rw > 0 && rh > 0 && fw > 0 {
            if let Some(trans) = frame.transparent {
                for row in 0..rh {
                    let src_row_start = row * fw;
                    if src_row_start + rw > buf.len() {
                        break;
                    }
                    let src_row = &buf[src_row_start..src_row_start + rw];
                    let dst_start = (y0 + row) * self.width + x0;
                    let dst_row = &mut self.canvas[dst_start..dst_start + rw];
                    for (dst_px, &idx) in dst_row.iter_mut().zip(src_row.iter()) {
                        if idx != trans {
                            *dst_px = lut[idx as usize];
                        }
                    }
                }
            } else {
                for row in 0..rh {
                    let src_row_start = row * fw;
                    if src_row_start + rw > buf.len() {
                        break;
                    }
                    let src_row = &buf[src_row_start..src_row_start + rw];
                    let dst_start = (y0 + row) * self.width + x0;
                    let dst_row = &mut self.canvas[dst_start..dst_start + rw];
                    for (dst_px, &idx) in dst_row.iter_mut().zip(src_row.iter()) {
                        *dst_px = lut[idx as usize];
                    }
                }
            }
        }

        // GIF delay is in centiseconds (10ms units).
        let delay_ms = u64::from(frame.delay) * 10;
        let delay = if delay_ms == 0 {
            Duration::from_millis(100)
        } else {
            Duration::from_millis(delay_ms.max(16))
        };

        // Single fast SIMD memcpy from persistent u32 canvas to RGBA8 bytes.
        let byte_len = self.canvas.len() * 4;
        let bytes: Vec<u8> = unsafe {
            std::slice::from_raw_parts(self.canvas.as_ptr().cast::<u8>(), byte_len).to_vec()
        };

        let (width, height, data) = if self.width as u32 > MAX_TEXTURE_DIM
            || self.height as u32 > MAX_TEXTURE_DIM
        {
            if let Some(img) =
                ImageBuffer::<Rgba<u8>, Vec<u8>>::from_raw(self.width as u32, self.height as u32, bytes)
            {
                let scaled = DynamicImage::ImageRgba8(img)
                    .thumbnail(MAX_TEXTURE_DIM, MAX_TEXTURE_DIM)
                    .to_rgba8();
                let (w, h) = scaled.dimensions();
                (w, h, scaled.into_raw())
            } else {
                return Some(Err("failed to scale oversized GIF frame".to_string()));
            }
        } else {
            (self.width as u32, self.height as u32, bytes)
        };

        let fb = Arc::new(FrameBuffer {
            width,
            height,
            format: PixelFormat::Rgba8,
            color_flags: 0,
            data,
        });
        Some(Ok((fb, delay)))
    }
}

enum AnimStreamInner {
    FastGif(Box<FastGifDecoder>),
    Image(image::Frames<'static>),
}

/// Streaming single-pass iterator over an animation's frames.
pub struct AnimFrameStream {
    inner: AnimStreamInner,
}

impl AnimFrameStream {
    pub fn open(format: AnimFormat, bytes: Arc<Vec<u8>>) -> Result<Self, String> {
        let inner = match format {
            AnimFormat::Gif => AnimStreamInner::FastGif(Box::new(FastGifDecoder::open(bytes)?)),
            AnimFormat::WebP => {
                let cursor = Cursor::new(SharedBytes(bytes));
                let dec =
                    WebPDecoder::new(cursor).map_err(|e| format!("WebP stream error: {e}"))?;
                AnimStreamInner::Image(dec.into_frames())
            }
            AnimFormat::Apng => {
                let cursor = Cursor::new(SharedBytes(bytes));
                let dec = PngDecoder::new(cursor).map_err(|e| format!("APNG stream error: {e}"))?;
                let apng = dec.apng().map_err(|e| format!("APNG error: {e}"))?;
                AnimStreamInner::Image(apng.into_frames())
            }
        };
        Ok(Self { inner })
    }
}

impl Iterator for AnimFrameStream {
    type Item = Result<(Arc<FrameBuffer>, Duration), String>;

    fn next(&mut self) -> Option<Self::Item> {
        match &mut self.inner {
            AnimStreamInner::FastGif(dec) => dec.next_frame(),
            AnimStreamInner::Image(inner) => inner
                .next()
                .map(|res| res.map(frame_to_buffer).map_err(|e| e.to_string())),
        }
    }
}

/// Generates a compact JPEG thumbnail (longest side <= `max_dim`) for any supported
/// image, GIF, animated WebP/APNG, or video file, writing atomically via a `.tmp` file.
pub fn generate_thumbnail(src_path: &Path, dst_jpg_path: &Path, max_dim: u32) -> Result<(), String> {
    let dim = max_dim.clamp(64, 768);
    let img: DynamicImage = if is_video_path(src_path) {
        let rgb = crate::video::extract_video_thumbnail(src_path, dim)?;
        DynamicImage::ImageRgb8(rgb)
    } else {
        let ext = src_path
            .extension()
            .and_then(|e| e.to_str())
            .map(|s| s.to_ascii_lowercase())
            .unwrap_or_default();
        if ext == "gif" {
            // Fast first-frame GIF decode without decoding all animation frames
            let bytes = Arc::new(
                std::fs::read(src_path)
                    .map_err(|e| format!("failed to read gif '{}': {e}", src_path.display()))?,
            );
            let mut dec = FastGifDecoder::open(bytes)?;
            let (fb, _) = dec
                .next_frame()
                .ok_or_else(|| format!("gif '{}' has no frames", src_path.display()))??;
            let rgba = ImageBuffer::<Rgba<u8>, Vec<u8>>::from_raw(fb.width, fb.height, fb.data.clone())
                .ok_or_else(|| "invalid gif frame dimensions".to_string())?;
            DynamicImage::ImageRgba8(rgba).thumbnail(dim, dim)
        } else {
            let reader = ImageReader::open(src_path)
                .map_err(|e| format!("failed to open '{}': {e}", src_path.display()))?
                .with_guessed_format()
                .map_err(|e| format!("failed to detect format of '{}': {e}", src_path.display()))?;
            reader
                .decode()
                .map_err(|e| format!("failed to decode '{}': {e}", src_path.display()))?
                .thumbnail(dim, dim)
        }
    };

    if let Some(parent) = dst_jpg_path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    let tmp = dst_jpg_path.with_extension("jpg.tmp");
    let rgb = img.to_rgb8();
    let mut file = std::fs::File::create(&tmp)
        .map_err(|e| format!("failed to create thumbnail '{}': {e}", tmp.display()))?;
    let mut enc = image::codecs::jpeg::JpegEncoder::new_with_quality(&mut file, 82);
    enc.encode(
        rgb.as_raw(),
        rgb.width(),
        rgb.height(),
        image::ExtendedColorType::Rgb8,
    )
    .map_err(|e| format!("failed to encode jpeg thumbnail: {e}"))?;
    drop(file);
    std::fs::rename(&tmp, dst_jpg_path)
        .map_err(|e| format!("failed to finalize thumbnail '{}': {e}", dst_jpg_path.display()))?;
    Ok(())
}
