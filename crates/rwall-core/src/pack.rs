//! Self-contained `.rwall` theme pack format (standard ZIP archive).
//!
//! Layout inside `<theme>.rwall`:
//!   - `manifest.json`: format version, theme name, `SavedProfile`, optional `ui_config` JSON
//!   - `assets/wallpaper.<ext>`: bundled main wallpaper (if present)
//!   - `assets/overlay.<ext>`: bundled file overlay (if present)
//!   - `assets/shader.<ext>`: bundled custom GLSL shader (if present)
//!
//! Uses standard ZIP local headers + central directory with Deflate for JSON/shaders
//! and Store for already-compressed media (PNG/JPG/GIF/MP4/WebM), so `.rwall` packs
//! are blazingly fast to create/import and inspectable with `unzip` or KDE Ark.

use crate::profiles::SavedProfile;
use flate2::Compression;
use flate2::read::DeflateDecoder;
use flate2::write::DeflateEncoder;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};

const ZIP_LOCAL_SIG: u32 = 0x0403_4b50;
const ZIP_CENTRAL_SIG: u32 = 0x0201_4b50;
const ZIP_EOCD_SIG: u32 = 0x0605_4b50;
const METHOD_STORE: u16 = 0;
const METHOD_DEFLATE: u16 = 8;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PackManifest {
    pub format_version: u32,
    pub name: String,
    pub profile: SavedProfile,
    #[serde(default)]
    pub wallpaper_asset: Option<String>,
    #[serde(default)]
    pub overlay_asset: Option<String>,
    #[serde(default)]
    pub shader_asset: Option<String>,
    #[serde(default)]
    pub ui_config: serde_json::Value,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ImportedPack {
    pub name: String,
    pub profile: SavedProfile,
    pub custom_shader: Option<String>,
    pub ui_config: serde_json::Value,
    pub extract_dir: String,
}

struct ZipEntryMeta {
    name: Vec<u8>,
    method: u16,
    crc32: u32,
    comp_size: u32,
    uncomp_size: u32,
    local_offset: u32,
}

fn write_zip(dest: &Path, entries: &[(&str, Vec<u8>, bool)]) -> Result<(), String> {
    if let Some(parent) = dest.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let tmp = dest.with_extension("rwall.tmp");
    let mut out = fs::File::create(&tmp)
        .map_err(|e| format!("failed to create '{}': {e}", tmp.display()))?;

    let mut metas = Vec::with_capacity(entries.len());
    let mut offset: u64 = 0;

    for (name, raw, compress) in entries {
        let name_bytes = name.as_bytes().to_vec();
        let crc = crc32fast::hash(raw);
        let (method, payload) = if *compress {
            let mut enc = DeflateEncoder::new(Vec::new(), Compression::default());
            enc.write_all(raw)
                .map_err(|e| format!("deflate error for '{name}': {e}"))?;
            let compressed = enc
                .finish()
                .map_err(|e| format!("deflate finish error for '{name}': {e}"))?;
            if compressed.len() < raw.len() {
                (METHOD_DEFLATE, compressed)
            } else {
                (METHOD_STORE, raw.clone())
            }
        } else {
            (METHOD_STORE, raw.clone())
        };

        let comp_size = u32::try_from(payload.len())
            .map_err(|_| format!("asset '{name}' exceeds 4 GiB ZIP limit"))?;
        let uncomp_size = u32::try_from(raw.len())
            .map_err(|_| format!("asset '{name}' exceeds 4 GiB ZIP limit"))?;
        let local_offset = u32::try_from(offset)
            .map_err(|_| "archive exceeds 4 GiB ZIP limit".to_string())?;
        let name_len = u16::try_from(name_bytes.len())
            .map_err(|_| "entry name too long".to_string())?;

        // Local file header (30 bytes + name)
        out.write_all(&ZIP_LOCAL_SIG.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&20u16.to_le_bytes()).map_err(|e| e.to_string())?; // version needed
        out.write_all(&0x0800u16.to_le_bytes()).map_err(|e| e.to_string())?; // UTF-8 flag
        out.write_all(&method.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?; // time
        out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?; // date
        out.write_all(&crc.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&comp_size.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&uncomp_size.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&name_len.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?; // extra len
        out.write_all(&name_bytes).map_err(|e| e.to_string())?;
        out.write_all(&payload).map_err(|e| e.to_string())?;

        offset += 30 + name_bytes.len() as u64 + payload.len() as u64;
        metas.push(ZipEntryMeta {
            name: name_bytes,
            method,
            crc32: crc,
            comp_size,
            uncomp_size,
            local_offset,
        });
    }

    let cd_offset = u32::try_from(offset)
        .map_err(|_| "archive exceeds 4 GiB ZIP limit".to_string())?;
    let mut cd_size: u64 = 0;

    for m in &metas {
        let name_len = m.name.len() as u16;
        out.write_all(&ZIP_CENTRAL_SIG.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&20u16.to_le_bytes()).map_err(|e| e.to_string())?; // version made by
        out.write_all(&20u16.to_le_bytes()).map_err(|e| e.to_string())?; // version needed
        out.write_all(&0x0800u16.to_le_bytes()).map_err(|e| e.to_string())?; // UTF-8 flag
        out.write_all(&m.method.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&m.crc32.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&m.comp_size.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&m.uncomp_size.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&name_len.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?; // extra len
        out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?; // comment len
        out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?; // disk start
        out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?; // internal attr
        out.write_all(&0u32.to_le_bytes()).map_err(|e| e.to_string())?; // external attr
        out.write_all(&m.local_offset.to_le_bytes()).map_err(|e| e.to_string())?;
        out.write_all(&m.name).map_err(|e| e.to_string())?;
        cd_size += 46 + m.name.len() as u64;
    }

    let count = u16::try_from(metas.len()).map_err(|_| "too many zip entries".to_string())?;
    let cd_size_u32 = u32::try_from(cd_size).map_err(|_| "central directory too large".to_string())?;
    out.write_all(&ZIP_EOCD_SIG.to_le_bytes()).map_err(|e| e.to_string())?;
    out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?;
    out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?;
    out.write_all(&count.to_le_bytes()).map_err(|e| e.to_string())?;
    out.write_all(&count.to_le_bytes()).map_err(|e| e.to_string())?;
    out.write_all(&cd_size_u32.to_le_bytes()).map_err(|e| e.to_string())?;
    out.write_all(&cd_offset.to_le_bytes()).map_err(|e| e.to_string())?;
    out.write_all(&0u16.to_le_bytes()).map_err(|e| e.to_string())?;
    out.flush().map_err(|e| e.to_string())?;
    drop(out);

    fs::rename(&tmp, dest)
        .map_err(|e| format!("failed to finalize '{}': {e}", dest.display()))?;
    Ok(())
}

fn rd_u16(buf: &[u8], off: usize) -> Result<u16, String> {
    let b: [u8; 2] = buf
        .get(off..off + 2)
        .ok_or_else(|| "truncated zip archive".to_string())?
        .try_into()
        .unwrap();
    Ok(u16::from_le_bytes(b))
}

fn rd_u32(buf: &[u8], off: usize) -> Result<u32, String> {
    let b: [u8; 4] = buf
        .get(off..off + 4)
        .ok_or_else(|| "truncated zip archive".to_string())?
        .try_into()
        .unwrap();
    Ok(u32::from_le_bytes(b))
}

fn read_zip(src: &Path) -> Result<BTreeMap<String, Vec<u8>>, String> {
    let data = fs::read(src).map_err(|e| format!("failed to read '{}': {e}", src.display()))?;
    if data.len() < 22 {
        return Err("invalid .rwall archive (too small)".to_string());
    }

    // Locate End of Central Directory record
    let search_start = data.len().saturating_sub(65_557);
    let mut eocd_pos = None;
    for pos in (search_start..=data.len() - 22).rev() {
        if rd_u32(&data, pos)? == ZIP_EOCD_SIG {
            eocd_pos = Some(pos);
            break;
        }
    }
    let eocd = eocd_pos.ok_or_else(|| "invalid .rwall archive (missing ZIP EOCD)".to_string())?;
    let entry_count = rd_u16(&data, eocd + 10)? as usize;
    let cd_offset = rd_u32(&data, eocd + 16)? as usize;

    let mut out = BTreeMap::new();
    let mut cursor = cd_offset;
    for _ in 0..entry_count {
        if rd_u32(&data, cursor)? != ZIP_CENTRAL_SIG {
            return Err("corrupt .rwall central directory".to_string());
        }
        let method = rd_u16(&data, cursor + 10)?;
        let expected_crc = rd_u32(&data, cursor + 16)?;
        let comp_size = rd_u32(&data, cursor + 20)? as usize;
        let name_len = rd_u16(&data, cursor + 28)? as usize;
        let extra_len = rd_u16(&data, cursor + 30)? as usize;
        let comment_len = rd_u16(&data, cursor + 32)? as usize;
        let local_offset = rd_u32(&data, cursor + 42)? as usize;

        let name_bytes = data
            .get(cursor + 46..cursor + 46 + name_len)
            .ok_or_else(|| "truncated zip entry name".to_string())?;
        let name = String::from_utf8_lossy(name_bytes).into_owned();
        cursor += 46 + name_len + extra_len + comment_len;

        // Read local header to find exact payload offset
        if rd_u32(&data, local_offset)? != ZIP_LOCAL_SIG {
            return Err(format!("corrupt local header for '{name}'"));
        }
        let l_name_len = rd_u16(&data, local_offset + 26)? as usize;
        let l_extra_len = rd_u16(&data, local_offset + 28)? as usize;
        let payload_start = local_offset + 30 + l_name_len + l_extra_len;
        let payload = data
            .get(payload_start..payload_start + comp_size)
            .ok_or_else(|| format!("truncated payload for '{name}'"))?;

        let decoded = match method {
            METHOD_STORE => payload.to_vec(),
            METHOD_DEFLATE => {
                let mut dec = DeflateDecoder::new(payload);
                let mut buf = Vec::new();
                dec.read_to_end(&mut buf)
                    .map_err(|e| format!("failed to inflate '{name}': {e}"))?;
                buf
            }
            other => return Err(format!("unsupported ZIP method {other} for '{name}'")),
        };

        if crc32fast::hash(&decoded) != expected_crc {
            return Err(format!("CRC32 mismatch for '{name}'"));
        }
        out.insert(name, decoded);
    }

    Ok(out)
}

fn sanitize_slug(raw: &str) -> String {
    let mut slug: String = raw
        .chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() || c == '-' || c == '_' {
                c
            } else {
                '_'
            }
        })
        .collect();
    while slug.contains("__") {
        slug = slug.replace("__", "_");
    }
    let trimmed = slug.trim_matches('_');
    if trimmed.is_empty() {
        "theme".to_string()
    } else {
        trimmed.chars().take(48).collect()
    }
}

fn safe_asset_filename(asset_rel: &str) -> Result<String, String> {
    let file_name = Path::new(asset_rel)
        .file_name()
        .and_then(|s| s.to_str())
        .ok_or_else(|| format!("invalid asset path '{asset_rel}'"))?;
    if file_name.is_empty() || file_name.contains("..") || file_name.contains('/') || file_name.contains('\\') {
        return Err(format!("unsafe asset filename '{asset_rel}'"));
    }
    Ok(file_name.to_string())
}

pub fn packs_data_dir() -> PathBuf {
    if let Ok(xdg) = std::env::var("XDG_DATA_HOME") {
        if !xdg.is_empty() {
            return PathBuf::from(xdg).join("rwall").join("packs");
        }
    }
    if let Ok(home) = std::env::var("HOME") {
        if !home.is_empty() {
            return PathBuf::from(home)
                .join(".local")
                .join("share")
                .join("rwall")
                .join("packs");
        }
    }
    std::env::temp_dir().join("rwall-packs")
}

/// Exports the given profile, optional custom shader, and optional Plasma UI JSON
/// (clock/weather/sysmon) together with bundled media files into a single `.rwall` ZIP archive.
pub fn export_pack(
    dest_path: &Path,
    name: &str,
    mut profile: SavedProfile,
    custom_shader: Option<&str>,
    ui_config: serde_json::Value,
) -> Result<PathBuf, String> {
    let clean_name = if name.trim().is_empty() {
        dest_path
            .file_stem()
            .and_then(|s| s.to_str())
            .unwrap_or("rwall-theme")
            .to_string()
    } else {
        name.trim().to_string()
    };

    let mut entries: Vec<(String, Vec<u8>, bool)> = Vec::new();
    let mut wallpaper_asset = None;
    let mut overlay_asset = None;
    let mut shader_asset = None;

    if let Some(ref wp) = profile.path {
        let p = Path::new(wp);
        if p.is_file() {
            let ext = p
                .extension()
                .and_then(|e| e.to_str())
                .unwrap_or("bin")
                .to_ascii_lowercase();
            let asset_name = format!("assets/wallpaper.{ext}");
            let bytes = fs::read(p)
                .map_err(|e| format!("failed to read wallpaper '{}': {e}", p.display()))?;
            entries.push((asset_name.clone(), bytes, false));
            wallpaper_asset = Some(asset_name);
        }
    }

    if let Some(ref ov) = profile.overlay_path {
        let p = Path::new(ov);
        if p.is_file() {
            let ext = p
                .extension()
                .and_then(|e| e.to_str())
                .unwrap_or("bin")
                .to_ascii_lowercase();
            let asset_name = format!("assets/overlay.{ext}");
            let bytes = fs::read(p)
                .map_err(|e| format!("failed to read overlay '{}': {e}", p.display()))?;
            entries.push((asset_name.clone(), bytes, false));
            overlay_asset = Some(asset_name);
        }
    }

    if let Some(sh) = custom_shader.filter(|s| !s.trim().is_empty()) {
        let p = Path::new(sh);
        if p.is_file() {
            let ext = p
                .extension()
                .and_then(|e| e.to_str())
                .unwrap_or("frag")
                .to_ascii_lowercase();
            let asset_name = format!("assets/shader.{ext}");
            let bytes = fs::read(p)
                .map_err(|e| format!("failed to read custom shader '{}': {e}", p.display()))?;
            entries.push((asset_name.clone(), bytes, true));
            shader_asset = Some(asset_name);
        }
    }

    // Clear host-specific absolute paths inside exported manifest (replaced on import)
    if wallpaper_asset.is_some() {
        profile.path = None;
    }
    if overlay_asset.is_some() {
        profile.overlay_path = None;
    }

    let manifest = PackManifest {
        format_version: 1,
        name: clean_name,
        profile,
        wallpaper_asset,
        overlay_asset,
        shader_asset,
        ui_config,
    };
    let manifest_bytes = serde_json::to_vec_pretty(&manifest)
        .map_err(|e| format!("failed to serialize pack manifest: {e}"))?;

    let mut all_entries: Vec<(&str, Vec<u8>, bool)> = Vec::with_capacity(entries.len() + 1);
    all_entries.push(("manifest.json", manifest_bytes, true));
    for (k, v, comp) in &entries {
        all_entries.push((k.as_str(), v.clone(), *comp));
    }

    let final_dest = if dest_path.extension().and_then(|e| e.to_str()) == Some("rwall") {
        dest_path.to_path_buf()
    } else {
        dest_path.with_extension("rwall")
    };
    write_zip(&final_dest, &all_entries)?;
    Ok(final_dest)
}

/// Imports a `.rwall` archive into `extract_root/<slug>/`, rewriting bundled media paths
/// to local absolute paths so the caller can immediately apply and save the theme.
pub fn import_pack(src_path: &Path, extract_root: Option<&Path>) -> Result<ImportedPack, String> {
    let entries = read_zip(src_path)?;
    let manifest_raw = entries
        .get("manifest.json")
        .ok_or_else(|| "invalid .rwall pack: missing manifest.json".to_string())?;
    let mut manifest: PackManifest = serde_json::from_slice(manifest_raw)
        .map_err(|e| format!("invalid manifest.json in .rwall pack: {e}"))?;

    let base_dir = extract_root
        .map(Path::to_path_buf)
        .unwrap_or_else(packs_data_dir);
    let slug = sanitize_slug(&manifest.name);
    let target_dir = base_dir.join(&slug);
    fs::create_dir_all(&target_dir)
        .map_err(|e| format!("failed to create pack dir '{}': {e}", target_dir.display()))?;

    let mut custom_shader = None;

    if let Some(ref rel) = manifest.wallpaper_asset {
        if let Some(bytes) = entries.get(rel) {
            let fname = safe_asset_filename(rel)?;
            let out_path = target_dir.join(fname);
            fs::write(&out_path, bytes)
                .map_err(|e| format!("failed to extract wallpaper: {e}"))?;
            manifest.profile.path = Some(out_path.to_string_lossy().into_owned());
        }
    }

    if let Some(ref rel) = manifest.overlay_asset {
        if let Some(bytes) = entries.get(rel) {
            let fname = safe_asset_filename(rel)?;
            let out_path = target_dir.join(fname);
            fs::write(&out_path, bytes)
                .map_err(|e| format!("failed to extract overlay: {e}"))?;
            manifest.profile.overlay_path = Some(out_path.to_string_lossy().into_owned());
        }
    }

    if let Some(ref rel) = manifest.shader_asset {
        if let Some(bytes) = entries.get(rel) {
            let fname = safe_asset_filename(rel)?;
            let out_path = target_dir.join(fname);
            fs::write(&out_path, bytes)
                .map_err(|e| format!("failed to extract shader: {e}"))?;
            custom_shader = Some(out_path.to_string_lossy().into_owned());
        }
    }

    // Update ui_config paths if present so Plasma UI applies extracted paths directly
    if let Some(obj) = manifest.ui_config.as_object_mut() {
        if let Some(ref wp) = manifest.profile.path {
            obj.insert("Image".to_string(), serde_json::Value::String(wp.clone()));
        }
        if let Some(ref ov) = manifest.profile.overlay_path {
            obj.insert("OverlaySource".to_string(), serde_json::Value::String(ov.clone()));
        }
        if let Some(ref sh) = custom_shader {
            obj.insert("CustomShader".to_string(), serde_json::Value::String(sh.clone()));
        }
    }

    Ok(ImportedPack {
        name: manifest.name,
        profile: manifest.profile,
        custom_shader,
        ui_config: manifest.ui_config,
        extract_dir: target_dir.to_string_lossy().into_owned(),
    })
}
