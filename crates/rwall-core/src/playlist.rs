use crate::video::is_video_path;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

pub fn is_supported_media(path: &Path) -> bool {
    if !path.is_file() {
        return false;
    }
    if is_video_path(path) {
        return true;
    }
    let Some(ext) = path.extension().and_then(|e| e.to_str()) else {
        return false;
    };
    matches!(
        ext.to_ascii_lowercase().as_str(),
        "png" | "jpg" | "jpeg" | "webp" | "gif" | "bmp" | "qoi"
    )
}

fn scan_dir_rec(dir: &Path, depth: usize, out: &mut Vec<PathBuf>) {
    let Ok(entries) = std::fs::read_dir(dir) else {
        return;
    };
    for entry in entries.flatten() {
        let p = entry.path();
        if p.is_file() && is_supported_media(&p) {
            out.push(p);
        } else if p.is_dir() && depth > 0 {
            scan_dir_rec(&p, depth - 1, out);
        }
    }
}

pub fn scan_media_dir(dir: &Path) -> Result<Vec<PathBuf>, String> {
    if !dir.is_dir() {
        return Err(format!("directory not found: {}", dir.display()));
    }
    let mut files = Vec::new();
    scan_dir_rec(dir, 2, &mut files);
    files.sort();
    if files.is_empty() {
        return Err(format!(
            "no supported images/GIFs/videos found in '{}'",
            dir.display()
        ));
    }
    Ok(files)
}

struct XorShift64(u64);

impl XorShift64 {
    fn from_clock() -> Self {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map(|d| d.as_nanos() as u64)
            .unwrap_or(0x9E37_79B9_7F4A_7C15);
        Self(nanos ^ 0xA076_1D64_78BD_642F | 1)
    }

    fn next_u64(&mut self) -> u64 {
        let mut x = self.0;
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        self.0 = x;
        x
    }
}

pub fn shuffle_paths(items: &mut [PathBuf]) {
    if items.len() <= 1 {
        return;
    }
    let mut rng = XorShift64::from_clock();
    for i in (1..items.len()).rev() {
        let j = (rng.next_u64() as usize) % (i + 1);
        items.swap(i, j);
    }
}
