use std::env;
use std::path::PathBuf;
use std::process::Command;

fn main() {
    println!("cargo:rerun-if-changed=csrc/rwall_ffmpeg.c");

    let out_dir = PathBuf::from(env::var("OUT_DIR").expect("OUT_DIR not set"));
    let obj_path = out_dir.join("rwall_ffmpeg.o");
    let lib_path = out_dir.join("librwall_ffmpeg.a");

    let cc = env::var("CC").unwrap_or_else(|_| "cc".to_string());
    let status = Command::new(&cc)
        .args([
            "-O3",
            "-fPIC",
            "-Wall",
            "-Wextra",
            "-c",
            "csrc/rwall_ffmpeg.c",
            "-o",
        ])
        .arg(&obj_path)
        .status()
        .expect("failed to invoke C compiler for rwall_ffmpeg.c");
    assert!(status.success(), "compiling rwall_ffmpeg.c failed");

    let ar_status = Command::new("ar")
        .args(["rcs"])
        .arg(&lib_path)
        .arg(&obj_path)
        .status()
        .expect("failed to invoke ar");
    assert!(ar_status.success(), "archiving librwall_ffmpeg.a failed");

    println!("cargo:rustc-link-search=native={}", out_dir.display());
    println!("cargo:rustc-link-lib=static=rwall_ffmpeg");
    println!("cargo:rustc-link-lib=avformat");
    println!("cargo:rustc-link-lib=avcodec");
    println!("cargo:rustc-link-lib=swscale");
    println!("cargo:rustc-link-lib=avutil");
}
