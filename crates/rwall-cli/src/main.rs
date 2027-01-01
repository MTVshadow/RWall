use clap::{Parser, Subcommand};
use rwall_ipc::{
    BlendMode, FitMode, Request, Response, TransitionKind, VizColorMode, effects, socket_path,
};
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::process::ExitCode;

#[derive(Parser, Debug)]
#[command(name = "rwall", version, about = "Fast GPU wallpaper controller for KDE Plasma")]
struct Cli {
    #[command(subcommand)]
    command: Commands,
}

#[derive(Subcommand, Debug)]
enum Commands {
    /// Set a wallpaper (image, GIF/WebP/APNG animation, or MP4/WebM/MKV video)
    Img {
        /// Path to image, animation, or video file
        path: PathBuf,

        /// Target monitor/output name (omit to apply to all outputs)
        #[arg(short = 'o', long)]
        output: Option<String>,

        /// Transition effect: none, fade, wipe, grow, wave, pixelate
        #[arg(short = 't', long, default_value = "fade")]
        transition: String,

        /// Transition duration in seconds
        #[arg(short = 'd', long, default_value_t = 0.7)]
        duration: f32,

        /// Transition angle in degrees (used by wipe/wave)
        #[arg(short = 'a', long, default_value_t = 30.0)]
        angle: f32,

        /// Scaling mode: cover (fill), contain (fit), stretch, center
        #[arg(short = 'f', long, default_value = "cover")]
        fill: String,

        /// Playback speed multiplier for videos & GIFs (0.1 .. 4.0)
        #[arg(short = 's', long, default_value_t = 1.0)]
        speed: f32,
    },
    /// Change live playback speed of the active video or GIF (0.1 .. 4.0)
    Speed {
        /// Speed multiplier (e.g. 0.5 for slow-motion, 1.5 for faster)
        speed: f32,

        /// Target monitor/output name
        #[arg(short = 'o', long)]
        output: Option<String>,
    },
    /// Configure PipeWire audio reactivity, equalizer/circle opacity, and effect routing
    Audio {
        /// Optional "on" or "off" (omit to keep current state and only update options)
        state: Option<String>,

        /// Audio sensitivity multiplier (0.1 .. 4.0)
        #[arg(short = 's', long)]
        sensitivity: Option<f32>,

        /// Bottom equalizer opacity (0.0 .. 1.0)
        #[arg(long)]
        eq_opacity: Option<f32>,

        /// Center audio circle opacity (0.0 .. 1.0)
        #[arg(long)]
        circle_opacity: Option<f32>,

        /// Pass equalizer & circle through active GPU effects (true/false)
        #[arg(long)]
        apply_effects: Option<bool>,

        /// GPU effects audio reaction strength (0.0 .. 2.0)
        #[arg(long)]
        fx_react: Option<f32>,

        /// Which GPU effects react to music: all, none, or '+' separated names (e.g. neon+bloom+glitch)
        #[arg(long)]
        fx_react_mask: Option<String>,

        /// Enable legacy ALSA audio capture chain (arecord / snd-aloop / FIFO) instead of PipeWire/PulseAudio (true/false)
        #[arg(long)]
        alsa: Option<bool>,

        /// Optional ALSA PCM device (e.g. plughw:Loopback,1,0) or FIFO path (e.g. /tmp/mpd.fifo) when --alsa=true
        #[arg(long)]
        alsa_device: Option<String>,
    },
    /// Customize audio visualizer colors and circle placement/scale
    Viz {
        /// Color mode: white, auto (wallpaper palette), rainbow, or #RRGGBB hex color
        #[arg(short = 'c', long)]
        color: Option<String>,

        /// Center audio circle X position (0.05 .. 0.95, default 0.5)
        #[arg(long)]
        circle_x: Option<f32>,

        /// Center audio circle Y position (0.05 .. 0.95, default 0.5)
        #[arg(long)]
        circle_y: Option<f32>,

        /// Center audio circle scale multiplier (0.35 .. 2.2, default 1.0)
        #[arg(long)]
        circle_scale: Option<f32>,

        /// Bottom equalizer height multiplier (0.3 .. 3.0, default 1.0)
        #[arg(long)]
        eq_scale: Option<f32>,

        /// Audio circle style: wave, bars, shockwave, dual_bars, led_ring, dots_orbit, sunburst, polygon, helix, radar, eclipse, needles
        #[arg(long)]
        circle_style: Option<String>,

        /// Bottom equalizer style: bars, led, wave, classic, reflection, dots, mountain, blocks, cyber_grid, oscilloscope, flame, needles, horizon
        #[arg(long)]
        eq_style: Option<String>,

        /// Bottom equalizer vertical offset in pixels (to sit above taskbar, 0..200)
        #[arg(long)]
        eq_offset: Option<f32>,

        /// Mirror bottom equalizer symmetrically from center (true/false)
        #[arg(long)]
        eq_mirror: Option<bool>,

        /// Bottom equalizer color: white, auto, rainbow, or #RRGGBB hex color
        #[arg(long)]
        eq_color: Option<String>,
    },
    /// Enable or disable syncing KDE Plasma's global accent color from the wallpaper palette
    Palette {
        /// "on" or "off"
        sync: String,
    },
    /// Save, load, list, or delete named scene profiles (~/.config/rwall/profiles.json)
    Profile {
        /// Action: save, load, list, delete
        action: String,

        /// Profile name (required for save/load/delete)
        name: Option<String>,

        /// Target monitor/output name
        #[arg(short = 'o', long)]
        output: Option<String>,
    },
    /// Configure automatic Day/Night profile switching by time of day
    DayNight {
        /// "on" or "off"
        state: String,

        /// Profile name for morning (06:00–11:59)
        #[arg(long)]
        morning: Option<String>,

        /// Profile name for day (12:00–17:59)
        #[arg(long)]
        day: Option<String>,

        /// Profile name for evening (18:00–21:59)
        #[arg(long)]
        evening: Option<String>,

        /// Profile name for night (22:00–05:59)
        #[arg(long)]
        night: Option<String>,
    },
    /// Print shell completion script (bash, zsh, or fish)
    Completions {
        /// Target shell: bash, zsh, fish
        shell: String,
    },
    /// Configure GPU post-processing effects (can combine with ',' or '+')
    Effect {
        /// Effects: none, bw, glitch, film, stereo, crt, bloom, pixel, sepia, neon, vaporwave, rain, matrix, thermal, ripple, glints, eq, circle | Presets: noir, vhs, 3dglitch, cyberpunk, retro, rainynight, music
        effects: String,

        /// Effect intensity from 0.0 to 1.0
        #[arg(short = 'i', long, default_value_t = 0.75)]
        intensity: f32,

        /// Target monitor/output name (omit to apply to all outputs)
        #[arg(short = 'o', long)]
        output: Option<String>,
    },
    /// Overlay an animated GIF, video (MP4/WebM), or transparent PNG on top of the wallpaper
    Overlay {
        /// Path to overlay media file (omit with --clear to remove overlay)
        path: Option<PathBuf>,

        /// Remove the active overlay
        #[arg(long)]
        clear: bool,

        /// Blend mode: screen (best for black-bg video), add, alpha (for transparent GIF/PNG), multiply, overlay
        #[arg(short = 'b', long, default_value = "screen")]
        blend: String,

        /// Overlay opacity from 0.0 to 1.0
        #[arg(short = 'p', long, default_value_t = 0.85)]
        opacity: f32,

        /// Scaling mode: cover, contain, stretch, center
        #[arg(short = 'f', long, default_value = "cover")]
        fill: String,

        /// Target monitor/output name
        #[arg(short = 'o', long)]
        output: Option<String>,
    },
    /// Start or stop a folder slideshow / playlist (supports mixed images, GIFs, and videos)
    Playlist {
        /// Folder containing wallpapers (omit with --stop to disable slideshow)
        dir: Option<PathBuf>,

        /// Stop the active slideshow
        #[arg(long)]
        stop: bool,

        /// Seconds between automatic switches (0 = manual next/prev only)
        #[arg(short = 'i', long, default_value_t = 600)]
        interval: u64,

        /// Randomize wallpaper order
        #[arg(short = 's', long)]
        shuffle: bool,

        /// Transition effect: none, fade, wipe, grow, wave, pixelate
        #[arg(short = 't', long, default_value = "fade")]
        transition: String,

        /// Transition duration in seconds
        #[arg(short = 'd', long, default_value_t = 0.7)]
        duration: f32,

        /// Transition angle in degrees
        #[arg(short = 'a', long, default_value_t = 30.0)]
        angle: f32,

        /// Scaling mode: cover, contain, stretch, center
        #[arg(short = 'f', long, default_value = "cover")]
        fill: String,

        /// Target monitor/output name
        #[arg(short = 'o', long)]
        output: Option<String>,
    },
    /// Switch to the next wallpaper in the active playlist
    Next,
    /// Switch to the previous wallpaper in the active playlist
    Prev,
    /// Pause rendering (manual game mode)
    Pause {
        /// Pause reason tag (default: manual)
        #[arg(long, default_value = "manual")]
        reason: String,
    },
    /// Resume rendering
    Resume {
        /// Reason tag to clear (use 'all' to clear every reason)
        #[arg(long, default_value = "manual")]
        reason: String,
    },
    /// Query current outputs, loaded wallpapers, and pause state
    Status,
    /// Export or import a portable .rwall theme archive (wallpaper + effects + overlay + shader)
    Pack {
        /// Action: export | import
        action: String,

        /// Path to .rwall theme file
        file: PathBuf,

        /// Theme name (used for export)
        #[arg(short = 'n', long)]
        name: Option<String>,

        /// Target monitor/output name
        #[arg(short = 'o', long)]
        output: Option<String>,
    },
    /// Clear wallpaper to a solid hex color (e.g. 121216)
    Clear {
        /// Target monitor/output name
        #[arg(short = 'o', long)]
        output: Option<String>,

        /// Hex color RRGGBB
        #[arg(default_value = "121216")]
        color: String,
    },
    /// Open the standalone RWall Studio settings GUI (for Hyprland, Sway, Niri, X11, etc.)
    Gui,
    /// Launch the standalone multi-WM background wallpaper daemon (Hyprland, Sway, Niri, X11)
    Daemon {
        /// Run in a normal resizable preview window instead of background layer
        #[arg(short = 'w', long)]
        windowed: bool,

        /// [Pre-Alpha] Use GNOME Wayland bridge mode (paired with the rwall@rwall.org GNOME Shell Extension)
        #[arg(short = 'g', long)]
        gnome: bool,

        /// Attach only to a specific monitor/output name (e.g. DP-1, HDMI-A-1)
        #[arg(short = 'o', long)]
        output: Option<String>,
    },
}

fn parse_hex_color(hex: &str) -> Result<[u8; 4], String> {
    let s = hex.trim().trim_start_matches('#');
    if s.len() != 6 {
        return Err(format!("expected 6-digit hex color RRGGBB, got '{hex}'"));
    }
    let r = u8::from_str_radix(&s[0..2], 16).map_err(|e| e.to_string())?;
    let g = u8::from_str_radix(&s[2..4], 16).map_err(|e| e.to_string())?;
    let b = u8::from_str_radix(&s[4..6], 16).map_err(|e| e.to_string())?;
    Ok([r, g, b, 255])
}

fn print_completions(shell: &str) -> Result<(), String> {
    match shell.to_ascii_lowercase().as_str() {
        "bash" => {
            print!(
                r#"_rwall_completions() {{
    local cur prev cmds
    COMPREPLY=()
    cur="${{COMP_WORDS[COMP_CWORD]}}"
    prev="${{COMP_WORDS[COMP_CWORD-1]}}"
    cmds="img speed audio viz palette effect overlay playlist next prev profile day-night pack pause resume status clear gui daemon completions"
    if [[ ${{COMP_CWORD}} -eq 1 ]]; then
        COMPREPLY=( $(compgen -W "$cmds" -- "$cur") )
        return 0
    fi
    case "${{COMP_WORDS[1]}}" in
        effect)
            COMPREPLY=( $(compgen -W "none bw glitch film stereo crt bloom pixel sepia neon vaporwave rain matrix thermal ripple glints eq circle noir vhs 3dglitch cyberpunk retro rainynight music" -- "$cur") )
            ;;
        profile)
            COMPREPLY=( $(compgen -W "save load list delete" -- "$cur") )
            ;;
        completions)
            COMPREPLY=( $(compgen -W "bash zsh fish" -- "$cur") )
            ;;
        audio|palette|day-night)
            COMPREPLY=( $(compgen -W "on off" -- "$cur") )
            ;;
        img|overlay)
            COMPREPLY=( $(compgen -f -- "$cur") )
            ;;
        playlist)
            COMPREPLY=( $(compgen -d -- "$cur") )
            ;;
    esac
}}
complete -F _rwall_completions rwall
"#
            );
            Ok(())
        }
        "zsh" => {
            print!(
                r#"#compdef rwall
_rwall() {{
    local -a commands
    commands=(
        'img:Set wallpaper (image, GIF, WebP, MP4, WebM)'
        'speed:Change playback speed (0.1..4.0)'
        'audio:Configure PipeWire audio reactivity & visualizers'
        'viz:Configure visualizer colors & circle position/scale'
        'palette:Sync Plasma accent color with wallpaper'
        'effect:Configure combinable GPU effects'
        'overlay:Overlay animated GIF/video/PNG on wallpaper'
        'playlist:Start/stop folder slideshow'
        'next:Next playlist wallpaper'
        'prev:Previous playlist wallpaper'
        'profile:Save/load/list/delete scene profiles'
        'day-night:Configure time-of-day automatic profiles'
        'pause:Pause rendering'
        'resume:Resume rendering'
        'status:Show outputs and engine state'
        'clear:Clear wallpaper to solid hex color'
        'completions:Generate shell completions'
    )
    _arguments -C '1: :->cmd' '*::arg:->args'
    case $state in
        cmd) _describe 'command' commands ;;
        args)
            case $words[1] in
                img|overlay) _files ;;
                playlist) _files -/ ;;
                effect) _values 'effect' none bw glitch film stereo crt bloom pixel sepia neon vaporwave rain matrix thermal ripple glints eq circle noir vhs 3dglitch cyberpunk retro rainynight music ;;
                profile) _values 'action' save load list delete ;;
                completions) _values 'shell' bash zsh fish ;;
                audio|palette|day-night) _values 'state' on off ;;
            esac
        ;;
    esac
}}
_rwall "$@"
"#
            );
            Ok(())
        }
        "fish" => {
            print!(
                r#"complete -c rwall -f
complete -c rwall -n __fish_use_subcommand -a "img speed audio viz palette effect overlay playlist next prev profile day-night pause resume status clear completions"
complete -c rwall -n "__fish_seen_subcommand_from img overlay" -F
complete -c rwall -n "__fish_seen_subcommand_from effect" -a "none bw glitch film stereo crt bloom pixel sepia neon vaporwave rain matrix thermal ripple glints eq circle noir vhs 3dglitch cyberpunk retro rainynight music"
complete -c rwall -n "__fish_seen_subcommand_from profile" -a "save load list delete"
complete -c rwall -n "__fish_seen_subcommand_from completions" -a "bash zsh fish"
complete -c rwall -n "__fish_seen_subcommand_from audio palette day-night" -a "on off"
"#
            );
            Ok(())
        }
        other => Err(format!("unsupported shell '{other}' (expected: bash, zsh, fish)")),
    }
}

fn send_request(req: &Request) -> Result<Response, String> {
    let sock = socket_path();
    let mut stream = UnixStream::connect(&sock).map_err(|e| {
        format!(
            "failed to connect to RWall at {}: {e}\nMake sure the RWall wallpaper plugin or preview window is running.",
            sock.display()
        )
    })?;

    let mut payload = serde_json::to_string(req).map_err(|e| e.to_string())?;
    payload.push('\n');
    stream
        .write_all(payload.as_bytes())
        .map_err(|e| format!("write error: {e}"))?;
    stream.flush().map_err(|e| format!("flush error: {e}"))?;

    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    reader
        .read_line(&mut line)
        .map_err(|e| format!("read error: {e}"))?;
    serde_json::from_str(line.trim()).map_err(|e| format!("invalid response: {e}"))
}

fn launch_daemon_binary(args: &[&str], detach: bool) -> ExitCode {
    let mut candidates: Vec<PathBuf> = Vec::new();
    if let Ok(exe) = std::env::current_exe()
        && let Some(dir) = exe.parent()
    {
        candidates.push(dir.join("rwall-daemon"));
    }
    candidates.push(PathBuf::from("rwall-daemon"));

    for bin in candidates {
        let mut cmd = std::process::Command::new(&bin);
        cmd.args(args);
        if detach {
            cmd.stdin(std::process::Stdio::null())
                .stdout(std::process::Stdio::null())
                .stderr(std::process::Stdio::null());
            if cmd.spawn().is_ok() {
                return ExitCode::SUCCESS;
            }
        } else {
            match cmd.status() {
                Ok(st) => {
                    return if st.success() {
                        ExitCode::SUCCESS
                    } else {
                        ExitCode::FAILURE
                    };
                }
                Err(_) => continue,
            }
        }
    }
    eprintln!("error: could not find 'rwall-daemon' binary in PATH or next to 'rwall'");
    eprintln!("Hint: run ./scripts/build_and_install.sh to build and install rwall-daemon.");
    ExitCode::FAILURE
}

fn main() -> ExitCode {
    let cli = Cli::parse();

    let req = match cli.command {
        Commands::Img {
            path,
            output,
            transition,
            duration,
            angle,
            fill,
            speed,
        } => {
            let Some(transition) = TransitionKind::from_str_name(&transition) else {
                eprintln!(
                    "error: unknown transition '{transition}' (expected: none, fade, wipe, grow, wave, pixelate)"
                );
                return ExitCode::FAILURE;
            };
            let Some(fit) = FitMode::from_str_name(&fill) else {
                eprintln!(
                    "error: unknown fill mode '{fill}' (expected: cover, contain, stretch, center)"
                );
                return ExitCode::FAILURE;
            };
            let abs_path = path.canonicalize().unwrap_or(path);
            Request::SetWallpaper {
                path: abs_path.to_string_lossy().into_owned(),
                output,
                transition,
                duration_sec: duration,
                angle_deg: angle,
                fit,
                speed: speed.clamp(0.1, 4.0),
            }
        }
        Commands::Speed { speed, output } => Request::SetSpeed {
            speed: speed.clamp(0.1, 4.0),
            output,
        },
        Commands::Audio {
            state,
            sensitivity,
            eq_opacity,
            circle_opacity,
            apply_effects,
            fx_react,
            fx_react_mask,
            alsa,
            alsa_device,
        } => {
            let enabled = match state.as_deref().map(|s| s.to_ascii_lowercase()).as_deref() {
                None => None,
                Some("on" | "1" | "true" | "enable") => Some(true),
                Some("off" | "0" | "false" | "disable") => Some(false),
                Some(other) => {
                    eprintln!("error: expected 'on' or 'off', got '{other}'");
                    return ExitCode::FAILURE;
                }
            };
            let parsed_fx_mask = match fx_react_mask.as_deref() {
                None => None,
                Some(s) if s.eq_ignore_ascii_case("all") => Some(0x13FFFu32),
                Some(s) => match effects::parse_spec(s) {
                    Ok(m) => Some(m & 0x13FFF),
                    Err(e) => {
                        eprintln!("error: {e}");
                        return ExitCode::FAILURE;
                    }
                },
            };
            Request::SetAudio {
                enabled,
                sensitivity: sensitivity.map(|s| s.clamp(0.1, 4.0)),
                eq_opacity: eq_opacity.map(|o| o.clamp(0.0, 1.0)),
                circle_opacity: circle_opacity.map(|o| o.clamp(0.0, 1.0)),
                apply_effects,
                fx_audio_mask: parsed_fx_mask,
                fx_audio_strength: fx_react.map(|v| v.clamp(0.0, 2.0)),
                alsa_mode: alsa,
                alsa_device,
            }
        }
        Commands::Viz {
            color,
            circle_x,
            circle_y,
            circle_scale,
            eq_scale,
            circle_style,
            eq_style,
            eq_offset,
            eq_mirror,
            eq_color,
        } => {
            let parsed_style = match circle_style.as_deref().map(|s| s.to_ascii_lowercase()).as_deref() {
                None => None,
                Some("wave" | "organic" | "0") => Some(0u32),
                Some("bars" | "radial" | "ncs" | "1") => Some(1u32),
                Some("shockwave" | "pulse" | "2") => Some(2u32),
                Some("dual_bars" | "dual" | "inout" | "3") => Some(3u32),
                Some("led_ring" | "led" | "4") => Some(4u32),
                Some("dots_orbit" | "dots" | "orbit" | "5") => Some(5u32),
                Some("sunburst" | "corona" | "halo" | "6") => Some(6u32),
                Some("polygon" | "hex" | "hexagon" | "7") => Some(7u32),
                Some("helix" | "double_helix" | "dna" | "8") => Some(8u32),
                Some("radar" | "sonar" | "9") => Some(9u32),
                Some("eclipse" | "solar" | "10") => Some(10u32),
                Some("needles" | "needles_ring" | "laser" | "11") => Some(11u32),
                Some(other) => {
                    eprintln!("error: unknown circle style '{other}' (expected: wave, bars, shockwave, dual_bars, led_ring, dots_orbit, sunburst, polygon, helix, radar, eclipse, needles)");
                    return ExitCode::FAILURE;
                }
            };
            let parsed_eq_style = match eq_style.as_deref().map(|s| s.to_ascii_lowercase()).as_deref() {
                None => None,
                Some("bars" | "peaks" | "0") => Some(0u32),
                Some("led" | "retro" | "segments" | "1") => Some(1u32),
                Some("wave" | "smooth" | "spline" | "2") => Some(2u32),
                Some("classic" | "old" | "wide" | "3") => Some(3u32),
                Some("reflection" | "mirror_vert" | "4") => Some(4u32),
                Some("dots" | "beads" | "5") => Some(5u32),
                Some("mountain" | "peaks_fill" | "6") => Some(6u32),
                Some("blocks" | "studio" | "16" | "7") => Some(7u32),
                Some("cyber_grid" | "grid" | "synth" | "8") => Some(8u32),
                Some("oscilloscope" | "scope" | "9") => Some(9u32),
                Some("flame" | "fire" | "plasma" | "10") => Some(10u32),
                Some("needles" | "laser" | "128" | "11") => Some(11u32),
                Some("horizon" | "center_line" | "midline" | "line" | "12") => Some(12u32),
                Some(other) => {
                    eprintln!("error: unknown equalizer style '{other}' (expected: bars, led, wave, classic, reflection, dots, mountain, blocks, cyber_grid, oscilloscope, flame, needles, horizon)");
                    return ExitCode::FAILURE;
                }
            };
            let (color_mode, custom_color) = if let Some(spec) = color {
                if let Some(m) = VizColorMode::from_str_name(&spec) {
                    (Some(m), None)
                } else {
                    match parse_hex_color(&spec) {
                        Ok(rgba) => (
                            Some(VizColorMode::Custom),
                            Some([
                                f32::from(rgba[0]) / 255.0,
                                f32::from(rgba[1]) / 255.0,
                                f32::from(rgba[2]) / 255.0,
                            ]),
                        ),
                        Err(_) => {
                            eprintln!(
                                "error: invalid color '{spec}' (expected: white, auto, rainbow, or #RRGGBB)"
                            );
                            return ExitCode::FAILURE;
                        }
                    }
                }
            } else {
                (None, None)
            };
            let (eq_color_mode, eq_custom_color) = if let Some(spec) = eq_color {
                if let Some(m) = VizColorMode::from_str_name(&spec) {
                    (Some(m), None)
                } else {
                    match parse_hex_color(&spec) {
                        Ok(rgba) => (
                            Some(VizColorMode::Custom),
                            Some([
                                f32::from(rgba[0]) / 255.0,
                                f32::from(rgba[1]) / 255.0,
                                f32::from(rgba[2]) / 255.0,
                            ]),
                        ),
                        Err(_) => {
                            eprintln!(
                                "error: invalid eq color '{spec}' (expected: white, auto, rainbow, or #RRGGBB)"
                            );
                            return ExitCode::FAILURE;
                        }
                    }
                }
            } else {
                (None, None)
            };
            Request::SetVizStyle {
                color_mode,
                custom_color,
                circle_x: circle_x.map(|v| v.clamp(0.05, 0.95)),
                circle_y: circle_y.map(|v| v.clamp(0.05, 0.95)),
                circle_scale: circle_scale.map(|v| v.clamp(0.35, 2.2)),
                eq_scale: eq_scale.map(|v| v.clamp(0.3, 3.0)),
                circle_style: parsed_style,
                eq_style: parsed_eq_style,
                eq_offset_y: eq_offset.map(|v| v.clamp(0.0, 200.0)),
                eq_mirror,
                eq_color_mode,
                eq_custom_color,
            }
        }
        Commands::Palette { sync } => {
            let enabled = match sync.to_ascii_lowercase().as_str() {
                "on" | "1" | "true" | "enable" => true,
                "off" | "0" | "false" | "disable" => false,
                other => {
                    eprintln!("error: expected 'on' or 'off', got '{other}'");
                    return ExitCode::FAILURE;
                }
            };
            Request::SetPaletteSync { enabled }
        }
        Commands::Profile {
            action,
            name,
            output,
        } => match action.to_ascii_lowercase().as_str() {
            "list" | "ls" => Request::ListProfiles,
            "save" => {
                let Some(n) = name else {
                    eprintln!("error: provide a profile name: rwall profile save <name>");
                    return ExitCode::FAILURE;
                };
                Request::SaveProfile { name: n, output }
            }
            "load" | "apply" => {
                let Some(n) = name else {
                    eprintln!("error: provide a profile name: rwall profile load <name>");
                    return ExitCode::FAILURE;
                };
                Request::LoadProfile { name: n, output }
            }
            "delete" | "rm" => {
                let Some(n) = name else {
                    eprintln!("error: provide a profile name: rwall profile delete <name>");
                    return ExitCode::FAILURE;
                };
                Request::DeleteProfile { name: n }
            }
            other => {
                eprintln!("error: unknown profile action '{other}' (expected: save, load, list, delete)");
                return ExitCode::FAILURE;
            }
        },
        Commands::DayNight {
            state,
            morning,
            day,
            evening,
            night,
        } => {
            let enabled = match state.to_ascii_lowercase().as_str() {
                "on" | "1" | "true" | "enable" => true,
                "off" | "0" | "false" | "disable" => false,
                other => {
                    eprintln!("error: expected 'on' or 'off', got '{other}'");
                    return ExitCode::FAILURE;
                }
            };
            Request::SetDayNight {
                enabled,
                morning,
                day,
                evening,
                night,
            }
        }
        Commands::Completions { shell } => {
            return match print_completions(&shell) {
                Ok(()) => ExitCode::SUCCESS,
                Err(e) => {
                    eprintln!("error: {e}");
                    ExitCode::FAILURE
                }
            };
        }
        Commands::Effect {
            effects: spec,
            intensity,
            output,
        } => match effects::parse_spec(&spec) {
            Ok(mask) => Request::SetEffect {
                output,
                effects: mask,
                intensity: intensity.clamp(0.0, 1.0),
            },
            Err(e) => {
                eprintln!("error: {e}");
                return ExitCode::FAILURE;
            }
        },
        Commands::Overlay {
            path,
            clear,
            blend,
            opacity,
            fill,
            output,
        } => {
            if clear {
                Request::ClearOverlay { output }
            } else {
                let Some(path) = path else {
                    eprintln!("error: provide an overlay file path or pass --clear");
                    return ExitCode::FAILURE;
                };
                let Some(blend) = BlendMode::from_str_name(&blend) else {
                    eprintln!(
                        "error: unknown blend mode '{blend}' (expected: screen, add, alpha, multiply, overlay)"
                    );
                    return ExitCode::FAILURE;
                };
                let Some(fit) = FitMode::from_str_name(&fill) else {
                    eprintln!("error: unknown fill mode '{fill}'");
                    return ExitCode::FAILURE;
                };
                let abs_path = path.canonicalize().unwrap_or(path);
                Request::SetOverlay {
                    path: abs_path.to_string_lossy().into_owned(),
                    blend,
                    opacity: opacity.clamp(0.0, 1.0),
                    fit,
                    output,
                }
            }
        }
        Commands::Playlist {
            dir,
            stop,
            interval,
            shuffle,
            transition,
            duration,
            angle,
            fill,
            output,
        } => {
            if stop {
                Request::StopPlaylist
            } else {
                let Some(dir) = dir else {
                    eprintln!("error: provide a folder path or pass --stop");
                    return ExitCode::FAILURE;
                };
                let Some(transition) = TransitionKind::from_str_name(&transition) else {
                    eprintln!("error: unknown transition '{transition}'");
                    return ExitCode::FAILURE;
                };
                let Some(fit) = FitMode::from_str_name(&fill) else {
                    eprintln!("error: unknown fill mode '{fill}'");
                    return ExitCode::FAILURE;
                };
                let abs_dir = dir.canonicalize().unwrap_or(dir);
                Request::SetPlaylist {
                    dir: abs_dir.to_string_lossy().into_owned(),
                    interval_sec: interval,
                    shuffle,
                    transition,
                    duration_sec: duration,
                    angle_deg: angle,
                    fit,
                    output,
                }
            }
        }
        Commands::Next => Request::Next,
        Commands::Prev => Request::Prev,
        Commands::Pause { reason } => Request::Pause {
            reason: Some(reason),
        },
        Commands::Resume { reason } => Request::Resume {
            reason: Some(reason),
        },
        Commands::Status => Request::Status,
        Commands::Pack {
            action,
            file,
            name,
            output,
        } => {
            let abs = if file.is_absolute() {
                file
            } else {
                std::env::current_dir()
                    .map(|cwd| cwd.join(&file))
                    .unwrap_or(file)
            };
            match action.to_ascii_lowercase().as_str() {
                "export" | "save" | "create" => Request::ExportPack {
                    path: abs.to_string_lossy().into_owned(),
                    name,
                    output,
                },
                "import" | "load" | "install" => Request::ImportPack {
                    path: abs.to_string_lossy().into_owned(),
                    output,
                },
                other => {
                    eprintln!("error: unknown pack action '{other}' (use: export, import)");
                    return ExitCode::FAILURE;
                }
            }
        }
        Commands::Clear { output, color } => match parse_hex_color(&color) {
            Ok(rgba) => Request::Clear {
                output,
                color: Some(rgba),
            },
            Err(e) => {
                eprintln!("error: {e}");
                return ExitCode::FAILURE;
            }
        },
        Commands::Gui => {
            return launch_daemon_binary(&["--settings"], true);
        }
        Commands::Daemon {
            windowed,
            gnome,
            output,
        } => {
            let mut args: Vec<String> = Vec::new();
            if windowed {
                args.push("--windowed".to_string());
            }
            if gnome {
                args.push("--gnome".to_string());
            }
            if let Some(o) = output {
                args.push("--output".to_string());
                args.push(o);
            }
            let refs: Vec<&str> = args.iter().map(|s| s.as_str()).collect();
            return launch_daemon_binary(&refs, false);
        }
    };

    match send_request(&req) {
        Ok(Response::Ok { message }) => {
            if !message.is_empty() {
                println!("{message}");
            }
            ExitCode::SUCCESS
        }
        Ok(Response::Status {
            paused,
            pause_reasons,
            audio_reactive,
            audio_sensitivity,
            eq_opacity,
            circle_opacity,
            viz_apply_effects,
            viz_color_mode,
            palette_sync_plasma,
            playlist,
            outputs,
        }) => {
            println!(
                "Paused: {}{}",
                paused,
                if pause_reasons.is_empty() {
                    String::new()
                } else {
                    format!(" ({})", pause_reasons.join(", "))
                }
            );
            if audio_reactive {
                println!(
                    "Audio Reactive: on (sens={audio_sensitivity:.2}, eq={:.0}%, circle={:.0}%, color={viz_color_mode:?}, apply_fx={viz_apply_effects})",
                    eq_opacity * 100.0,
                    circle_opacity * 100.0
                );
            }
            if palette_sync_plasma {
                println!("Plasma Accent Sync: on");
            }
            if let Some(pl) = playlist {
                println!(
                    "Playlist: {} ({}/{}, every {}s{})",
                    pl.dir,
                    pl.index + 1,
                    pl.count,
                    pl.interval_sec,
                    if pl.shuffle { ", shuffle" } else { "" }
                );
            }
            if outputs.is_empty() {
                println!("Outputs: none registered");
            } else {
                for out in outputs {
                    let kind = if out.media_kind.is_empty() {
                        String::new()
                    } else {
                        format!(", {}", out.media_kind)
                    };
                    let spd = if (out.speed - 1.0).abs() > 0.01 {
                        format!(", {:.2}x", out.speed)
                    } else {
                        String::new()
                    };
                    let fx = if out.effects == 0 {
                        String::new()
                    } else {
                        format!(
                            ", fx={} ({:.0}%)",
                            effects::format_mask(out.effects),
                            out.effect_intensity * 100.0
                        )
                    };
                    let ov = if let Some(ref ov_path) = out.overlay_path {
                        format!(
                            ", overlay={} ({:?} {:.0}%)",
                            ov_path,
                            out.overlay_blend,
                            out.overlay_opacity * 100.0
                        )
                    } else {
                        String::new()
                    };
                    let acc = if out.accent_hex.is_empty() {
                        String::new()
                    } else {
                        format!(", accent={}", out.accent_hex)
                    };
                    println!(
                        "  [{}] {} — {} ({}x{}, {:?}{}{}{}{}{}, gen={})",
                        out.view_id,
                        out.output,
                        out.path.as_deref().unwrap_or("<empty>"),
                        out.width,
                        out.height,
                        out.fit,
                        kind,
                        spd,
                        fx,
                        ov,
                        acc,
                        out.generation
                    );
                }
            }
            ExitCode::SUCCESS
        }
        Ok(Response::Error { message }) => {
            eprintln!("error: {message}");
            ExitCode::FAILURE
        }
        Err(e) => {
            eprintln!("error: {e}");
            ExitCode::FAILURE
        }
    }
}
