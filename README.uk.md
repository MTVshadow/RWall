# RWall — Fast Rust GPU Wallpaper Engine (KDE Plasma 6, Hyprland, Sway, Niri & X11)

<p align="center">
  <sub><a href="README.md">🇬🇧 English version</a></sub>
</p>

<p align="center">
  <img src="assets/demo.webp" alt="Демонстрація RWall — аудіо-візуалізатори, GPU-ефекти, жива погода та годинники" width="860"/><br/>
  <sub>Запис у реальному часі на Linux: аудіо-візуалізатори PipeWire FFT, музично-реактивні шейдери, живий сніг та погода, вінілова обкладинка MPRIS, 3D-паралакс і стилі годинника · <a href="assets/demo.mp4">Завантажити 720p MP4</a></sub>
</p>

**RWall** — швидкий, легкий GPU-рушій живих шпалер на **Rust + Qt6 RHI/GLSL** для **KDE Plasma 6** (нативний плагін шпалер) та **будь-яких Wayland/X11 віконних менеджерів** (**Hyprland, Sway, Niri, River, Wayfire, X11**) через автономний `rwall-daemon` (`wlr-layer-shell`) + повноцінне вікно налаштувань `rwall-gui`.

Створений як значно легша й швидша заміна важким рушіям на кшталт Wallpaper Engine: мінімальне споживання RAM/VRAM, нативне апаратне декодування VA-API, `0% CPU / 0% GPU` у тиші, на паузі або під час ігор.

---

## Основні можливості

### Медіа та продуктивність
- **Усі популярні формати:**
  - **Статика:** `PNG`, `JPEG` (`zune-jpeg`), `WebP`, `BMP`, `QOI` — масштабування повністю на GPU.
  - **Потокові анімації:** `GIF`, анімований `WebP`, `APNG` — миттєвий старт із 1-го кадру без розпакування всіх кадрів у RAM.
  - **Відео:** `MP4`, `WebM`, `MKV`, `MOV`, `AVI` через системний **FFmpeg + апаратне декодування VA-API (AMD / Intel) та NVDEC CUDA / VDPAU (NVIDIA)** (з автофолбеком на CPU) + **GPU YUV420P → RGB шейдер** без `swscale`.
- **Shared Media Pool:** якщо кілька моніторів або вікно налаштувань Plasma показують те саме відео/GIF, воно декодується **один раз** (без дублювання RAM та VA-API сесій).
- **Плавні GPU-переходи:** `fade`, `wipe`, `grow`, `wave`, `pixelate`, `none` — наживо між фото ↔ GIF ↔ відео.
- **Незалежна мультимоніторність:** кожен монітор має власні налаштування шпалер, ефектів, аудіо-візуалізаторів та віджетів.

### GPU-ефекти, Погода та Накладання
- **14 комбінованих пост-ефектів із глибоким 4-параметровим налаштуванням + індивідуальною реакцією кожного ефекту на музику (Кік / Бас / Високі):**
  `bw`, `glitch`, `film`, `stereo` (3D анагліф), `crt` (опуклий кінескоп без чорних рамок), `bloom`, `pixel`, `sepia`, `neon` (з підсвіткою країв екрана під бас для LED/Ambilight), `vaporwave`, `rain`, `matrix`, `thermal`, `ripple` (ударна хвиля від кіка) — комбінуються в будь-яких поєднаннях + власні користувацькі `.frag`/`.qsb` шейдери (`~/.config/rwall/shaders/`).
- **5 процедурних GPU-ефектів погоди:** `snow` (делікатний багатошаровий сніг), `fog`, `rain`, `storm` (злива з блискавками), `sun` (сонячні промені) + автоматична синхронізація з реальною погодою та нічне затемнення (`nightDim`).
- **Ефект-накладання з файлу:** накладання анімованих `GIF` / `WebP` / `MP4` / `WebM` / прозорих `PNG` поверх основної шпалери (`screen`, `add`, `alpha`, `multiply`, `overlay`).

### Аудіо-реакція (PipeWire / PulseAudio / ALSA FFT) та MPRIS
- **512-точковий Radix-2 FFT + Auto-Gain** (`0% CPU / 0% GPU` у тиші):
  - **Стандартний ланцюжок (PipeWire / PulseAudio):** автоматичний `parec` → `pw-record`.
  - **Окрема опція «ALSA архітектура» (у UI або `rwall audio --alsa=true`):** чистий ALSA-ланцюжок через `arecord` (автодетекція `snd-aloop` Loopback → `default`) або прямий PCM FIFO (`/tmp/mpd.fifo`) без жодної прив'язки до PipeWire/PulseAudio.
- **25 стилів візуалізаторів:**
  - **13 стилів еквалайзера:** `bars`, `led`, `wave`, `classic`, `reflection`, `dots`, `mountain`, `blocks`, `cyber_grid`, `oscilloscope`, `flame`, `needles`, `horizon` (горизонтальна лінія-імпульс по центру, яка обходить аудіо-коло `—^—O—^—`) — з незалежним кольором, прозорістю, висотою, відступом над панеллю завдань, дзеркалюванням і тонким тюнінгом (щільність, ширина, світіння, peak-hold).
  - **12 стилів 360° аудіо-кола:** `wave`, `bars`, `shockwave`, `dual_bars`, `led_ring`, `dots_orbit`, `sunburst`, `polygon`, `helix`, `radar`, `eclipse`, `needles` — з налаштуванням позиції X/Y, масштабу, прозорості, кольору, швидкості обертання, товщини, амплітуди й світіння.
- **Пропускання візуалізаторів крізь активні GPU-ефекти** (наприклад, еквалайзер під CRT, 3D-стерео чи глітчем).
- **MPRIS-інтеграція (Spotify, браузер, MPV, Tauon тощо):** кругла обкладинка альбому прямо всередині аудіо-кола + назва треку й виконавець.

### Вбудовані віджети поверх шпалер (позаду іконок)
- **Годинник:** 9 стилів оформлення (включно з механічним 3D перекидним **Flip Clock**), 5 комбінованих ефектів (справжній GPU Gaussian Neon glow, тінь, обводка, анімований градієнт, глітч), вибір будь-якого системного шрифту й жирності, 24/12 год, секунди, дата, позиція, масштаб та прозорість.
- **Погода (Open-Meteo, без API-ключів):** 7 стилів (включно з GPU Neon), автовизначення міста або ручний пошук, температура, відчуття, вітер, вологість, синхронізація з GPU-ефектами погоди.
- **Системний монітор:** CPU, RAM, GPU, VRAM і температура (нативна підтримка AMD `amdgpu`, NVIDIA **NVML** через runtime `dlopen`, Intel `i915`/`xe`, сенсори Ryzen/Core/ARM) з вибором стилю, прозорості, позиції та неону.

### Зручність, Галерея, Профілі та Ігровий режим
- **Галерея шпалер у налаштуваннях Plasma:** асинхронний кеш мініатюр (`~/.cache/rwall/thumbs/`), Drag & Drop, Улюблені та **імпорт із Steam Workshop (Wallpaper Engine)**.
- **Плейлист / слайдшоу**, збережені **Профілі** (`~/.config/rwall/profiles.json`) та автоматичний розклад **День/Ніч**.
- **Портативні `.rwall` пакети тем:** експорт/імпорт готової сцени (шпалера + ефекти + оверлей + шейдер + налаштування) одним ZIP-архівом через UI або CLI.
- **Авто-палітра зі шпалери:** <1 мс для візуалізаторів, віджетів та опційної синхронізації акцентного кольору KDE Plasma.
- **Інтерактивність:** 3D-паралакс за курсором миші та водні хвилі від курсора.
- **Ігровий режим та енергозбереження (`0% CPU / 0% GPU`):** автоматична пауза при запуску **Feral GameMode** (`gamemoded`), повноекранних/розгорнутих вікнах, блокуванні екрана (`ScreenSaver`) та роботі від батареї (`UPower`).

---

## Залежності для збірки

- **Arch Linux:**
  ```bash
  sudo pacman -S --needed rust cargo cmake ninja qt6-base qt6-declarative qt6-shadertools kirigami ffmpeg
  # Для KDE Plasma 6:
  sudo pacman -S --needed libplasma
  # Для Hyprland / Sway / Niri (Wayland wlr-layer-shell):
  sudo pacman -S --needed layer-shell-qt qt6-wayland
  # Опційно для аудіо-реакції та ігрового режиму:
  sudo pacman -S --needed pipewire-pulse gamemode
  ```
- **Fedora:**
  ```bash
  sudo dnf install rust cargo cmake ninja-build qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtshadertools-devel kf6-kirigami-devel plasma-workspace-devel ffmpeg-free-devel
  ```
- **Ubuntu / Debian (Plasma 6):**
  ```bash
  sudo apt install cargo rustc cmake ninja-build qt6-base-dev qt6-declarative-dev qt6-shadertools-dev libavformat-dev libavcodec-dev libavutil-dev libswscale-dev
  ```

---

## Встановлення

### 1. Локально для користувача (без `sudo`)
```bash
./scripts/build_and_install.sh
```
- **KDE Plasma 6:** перезапусти `kquitapp6 plasmashell; kstart plasmashell`, далі **ПКМ по робочому столі → Налаштувати стільницю та шпалери → Тип шпалер → RWall (Rust GPU)**.
- **Hyprland:** додай у `~/.config/hypr/hyprland.conf`:
  ```ini
  exec-once = rwall-daemon
  ```
  *(Вбудована інтеграція з Hyprland IPC автоматично паузить рендер при повноекранних вікнах і вміє синхронізувати колір рамок `general:col.active_border` із шпалерою або обкладинкою треку!)*
- **i3 / bspwm / AwesomeWM / Openbox (X11 — нативний `_NET_WM_WINDOW_TYPE_DESKTOP` + автопауза під fullscreen):**
  ```ini
  # i3 (~/.config/i3/config):
  exec --no-startup-id rwall-daemon
  # bspwm (~/.config/bspwm/bspwmrc):
  rwall-daemon &
  ```
- **Sway / Niri / Wayfire / systemd:**
  ```bash
  # Автозапуск через systemd user service:
  systemctl --user enable --now rwall-daemon
  # Або вручну / у конфігу WM:
  rwall-daemon
  ```
- **Відкрити GUI налаштувань (`RWall Studio`) на будь-якому WM:**
  ```bash
  rwall gui          # або rwall-gui / rwall-daemon --settings
  ```
  Усі зміни в `rwall gui` зберігаються по моніторах у `~/.config/rwall/daemon.json` і миттєво застосовуються на живому фоні без перезапуску демона!

### 2. Системний пакет Arch Linux (`PKGBUILD`)
Встановлює `rwall`, `rwall-daemon`, `rwall-gui`, `rwall-daemon.service`, автодоповнення для `bash`/`zsh`/`fish` та плагін Plasma 6:
```bash
makepkg -si
```

---

## CLI шпаргалка (`rwall`)

```bash
# Шпалера (фото, GIF, WebP, MP4, WebM) з GPU-переходом
rwall img ~/Wallpapers/cyber.mp4 --transition wave --duration 0.8 --fill cover
rwall img ~/Wallpapers/scene.mp4 --speed 0.5 -o HDMI-A-1
rwall speed 1.25

# Плейлист / слайдшоу з папки
rwall playlist ~/Wallpapers --interval 600 --shuffle --transition grow
rwall next
rwall prev
rwall playlist --stop

# GPU-ефекти (комбінуй через '+' або ',')
rwall effect glitch+stereo --intensity 0.8
rwall effect crt+bloom --intensity 0.75
rwall effect noir | vhs | 3dglitch | cyberpunk | retro | rainynight | music
rwall effect none

# Ефект-накладання з файлу (GIF / MP4 / WebM / прозорий PNG)
rwall overlay ~/Effects/snow.mp4 --blend screen --opacity 0.85
rwall overlay --clear

# PipeWire аудіо-реакція (візуалізатори + реакція всіх 14 GPU-ефектів на кік/бас)
rwall audio on --sensitivity 1.2 --fx-react 1.0 --fx-react-mask neon+bloom+glitch
rwall audio on --eq-opacity 0.85 --circle-opacity 0.9 --apply-effects true
rwall viz --color auto --circle-style dual_bars --circle-x 0.5 --circle-y 0.5 --circle-scale 1.1
rwall viz --eq-style reflection --eq-color rainbow --eq-scale 1.2 --eq-offset 46 --eq-mirror true
rwall viz --color "#FF44CC"
rwall palette on                                     # синхронізувати акцент Plasma зі шпалерою

# Збережені профілі та розклад День/Ніч
rwall profile save chill
rwall profile load chill
rwall profile list
rwall day-night on --morning chill --day work --evening synth --night noir

# Портативні пакети тем (.rwall)
rwall pack export ~/Themes/cyber.rwall --name "Cyber Night"
rwall pack import ~/Themes/cyber.rwall

# Автодоповнення оболонки
rwall completions zsh  > ~/.zfunc/_rwall
rwall completions bash > ~/.local/share/bash-completion/completions/rwall
rwall completions fish > ~/.config/fish/completions/rwall.fish

# Пауза, очищення та статус
rwall pause
rwall resume
rwall clear 121216
rwall status
```

## Швидке прев'ю у вікні (працює в будь-якому DE/WM)
```bash
rwall-daemon --windowed
rwall gui
```

## Ліцензія
Проєкт розповсюджується за ліцензією [GNU GPL v3.0](LICENSE) — повністю відкритий вихідний код: будь-які похідні версії також зобов'язані залишатися відкритими під GPL v3.0.
