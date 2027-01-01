# RWall — Швидкий Rust + Qt6 GPU-рушій живих шпалер

<p align="center">
  <b>Нативний плагін KDE Plasma 6 та мультиплатформений Wayland / X11 демон (Hyprland · Sway · Niri · i3 · bspwm · River · Wayfire)</b><br/>
  <sub>
    <a href="LICENSE">GPL-3.0-or-later</a> ·
    Rust + Qt6 RHI / GLSL ·
    AMD / Intel / NVIDIA ·
    PipeWire / PulseAudio / ALSA ·
    <a href="README.md">🇬🇧 English version</a>
  </sub>
</p>

<p align="center">
  <img src="assets/demo.webp" alt="Демонстрація RWall — аудіо-візуалізатори, GPU-ефекти, жива погода та годинники" width="860"/><br/>
  <sub>Запис у реальному часі на Linux: аудіо-візуалізатори FFT, музично-реактивні шейдери, живий сніг та погода, вінілова обкладинка MPRIS, 3D-паралакс і стилі годинника · <a href="assets/demo.mp4">Завантажити 720p MP4</a></sub>
</p>

**RWall** — швидкий, легкий та повністю відкритий GPU-рушій живих шпалер на **Rust + Qt6 RHI/GLSL** для **KDE Plasma 6** (нативний плагін шпалер) та **будь-яких Wayland/X11 віконних менеджерів** (**Hyprland, Sway, Niri, River, Wayfire, i3, bspwm, X11**; *GNOME — Pre-Alpha*) через автономний `rwall-daemon` + повноцінне вікно налаштувань `rwall-gui`.

Створений як безкоштовна, відкрита й значно легша альтернатива важким пропрієтарним рушіям на кшталт Wallpaper Engine: читає всі популярні формати, має живий редактор форм візуалізаторів, відкриту систему GLSL/QML скриптів, фонову атмосферу з ізоляцією від FFT, мінімальне споживання RAM/VRAM, апаратне декодування відео (VA-API / NVDEC) та `0% CPU / 0% GPU` у тиші, на паузі або під час ігор.

---

## Основні можливості

### Медіа та продуктивність
- **Усі популярні формати з коробки:**
  - **Статика:** `PNG`, `JPEG` (`zune-jpeg`), `WebP`, `BMP`, `QOI` — масштабування повністю на GPU.
  - **Потокові анімації:** `GIF`, анімований `WebP`, `APNG` — миттєвий старт із 1-го кадру без розпакування всіх кадрів у RAM.
  - **Відео з апаратним декодуванням:** `MP4`, `WebM`, `MKV`, `MOV`, `AVI` через системний **FFmpeg** з автокаскадом: **VA-API (AMD / Intel)** → **NVDEC CUDA (NVIDIA)** → **VDPAU (старіші NVIDIA)** → багатопотоковий CPU fallback, плюс **нативний NV12 pass-through** та **постійні zero-copy `QRhiTexture` (`R8`/`RG8`/`RGBA8`) текстури** (без CPU-конвертації у RGBA через `QThreadPool`, у 4× менший трафік PCIe і VRAM).
- **Графіка та якість рендеру (окремо на кожен монітор):**
  - **Ліміт FPS:** `Авто`, `15`, `24`, `30`, `45`, `60`, `75`, `90`, `120 FPS` — обмежує рендер шейдерів, курсора й публікацію кадрів відео зі збереженням точної `1.0×` швидкості.
  - **Згладжування:** `Вимкнено`, **FXAA** (м'яке згладжування країв) або **SSAA 2× (RGSS)** (4-точковий суперсемплінг для кришталево чистого стискання 1440p/4K відео).
  - **Постобробка:** `Вимкнено`, **Стандарт** (ACES Filmic Tone Mapping + насиченість + м'яка віньєтка) або **Ультра** (+ контрастно-адаптивна різкість **CAS** + HDR-підсвітка світлих ділянок).
  - **Освітлення:** `Вимкнено`, **Студійне** (2.5D рельєфне світло за картою нормалей) або **Динамічне** (прожектор за курсором + аудіореактивна підсвітка країв).
  - **Відбиття:** `Вимкнено`, **Глянцева / водна підлога** (анімоване Френелівське відзеркалення знизу) або **Скло екрану + підлога** (+ паралакс-відблиск скла).
  - **Розмиття фону та віньєтка:** **5 режимів розмиття** (загальне, 13-точкове по Гаусу, плюс **горизонтальні, вертикальні та перехресні X+Y рифлені смужки скла** — візуалізатори й віджети залишаються чіткими) з повзунками сили й радіуса, плюс **6 форм віньєтки** (класична, кіно-смуги, вертикальні штори, рамка з 4 сторін, горизонтальні/вертикальні смужки) із силою, радіусом, м'якістю та `#HEX` кольором.
- **Shared Media Pool:** якщо кілька моніторів або вікно налаштувань показують те саме відео/GIF, воно декодується **один раз** (без дублювання RAM та апаратних сесій).
- **Плавні GPU-переходи:** `fade`, `wipe`, `grow`, `wave`, `pixelate`, `none` (з налаштуванням тривалості та кута) — наживо між фото ↔ GIF ↔ відео.
- **Незалежна мультимоніторність та GPU-трансформації:** окремі налаштування для кожного монітора + миттєве горизонтальне/вертикальне віддзеркалення й поворот на 90°/180°/270°.

### 15 музично-реактивних GPU-ефектів + 5 погодних шейдерів
- **15 комбінованих пост-ефектів** — кожен із **4 параметрами тонкого тюнінгу** та індивідуальною кнопкою **`🎵` реакції на музику (Кік / Бас / Високі)** + загальний повзунок сили реакції `0–200%`:
  `bw`, `glitch`, `film`, `stereo` (3D анагліф), `crt` (опуклий кінескоп на весь екран без чорних рамок), `bloom`, `pixel`, `sepia`, `neon` (із підсвіткою країв екрана під кік — чудово для LED/Ambilight), `vaporwave`, `rain`, `matrix`, `thermal`, `ripple` (ударна хвиля від кіка + хвилі від курсора) та **`glints` (Бліки)** — 4-променеві зоряні спалахи, боке й анаморфні оптичні відблиски з реакцією на курсор і музику.
- **Інтерактивний 3D-паралакс миші:** плавне зміщення та глибина за курсором (доступний і у «Шпалері», і в «Ефектах») із точною синхронізацією обкладинки платівки MPRIS та підпису треку.
- **Система користувацьких скриптів ([SCRIPTING.md](SCRIPTING.md)):**
  - **GLSL-скрипти у стилі ShaderToy (`~/.config/rwall/shaders/*.glsl`):** достатньо написати коротку `vec3 rwallMain(vec2 uv, vec3 bg)` із живим 16-смуговим FFT (`rwallBand`/`rwallPeak`), `iBass`, `iKick`, `iMouse`, `iAccent1` та до 4 директив `// @param` — RWall сам скомпілює шейдер через `qsb` і автоматично створить живі повзунки в UI!
  - **Користувацькі QML / JS віджети (`~/.config/rwall/widgets/*.qml`):** опційні власні віджети з чистим реактивним API-об'єктом `rwall` (спектр аудіо, MPRIS, погода, палітра, пауза) — працюють однаково в Plasma 6 та `rwall-daemon`, із кнопкою **«Встановити приклади»** в один клік прямо в налаштуваннях!
- **5 процедурних GPU-ефектів погоди:** `snow` (багатошаровий сніг), `fog`, `rain`, `storm` (злива з блискавками), `sun` (сонячні промені / зоряне небо вночі) — синхронізуються з реальною погодою через Open-Meteo + опційне нічне приглушення.
- **Ефект-накладання з файлу:** анімовані `GIF`, `WebP`, `MP4`, `WebM` або прозорі `PNG` поверх основної шпалери (`screen`, `add`, `alpha`, `multiply`, `overlay`).

### Аудіо-реакція (PipeWire / PulseAudio / ALSA FFT) та MPRIS
- **512-точковий Radix-2 FFT + Auto-Gain + детектор кіка/хетів** (`0% CPU / 0% GPU` у тиші):
  - **Стандартний ланцюжок (PipeWire / PulseAudio):** чистий каскад `parec` → `pw-record` (працює на PipeWire, `pipewire-pulse` і класичному PulseAudio).
  - **Окрема опція «ALSA архітектура» (у UI або `rwall audio --alsa=true`):** ізольований ALSA-ланцюжок через `arecord` (автодетекція `snd-aloop` Loopback → `default`, або власний PCM-пристрій) і прямий PCM FIFO (`/tmp/mpd.fifo`) без жодної прив'язки до PipeWire/PulseAudio.
- **25 стилів візуалізаторів:**
  - **13 стилів еквалайзера:** `bars`, `classic`, `led`, `wave`, `reflection`, `dots`, `mountain`, `blocks`, `cyber_grid`, `oscilloscope`, `flame`, `needles` та **`horizon`** (горизонтальна плазмова лінія по центру `—^—O—^—`, яка обходить аудіо-коло) — плюс **живий GPU-конструктор форми** (дуга/купол/чаша, клин V, S-хвиля, 3D-перспектива, зигзаг, нахил ±45°, ширина, зсув X, живий міні-прев'ю та власні пресети з додаванням/видаленням поверх незмінних стандартних).
  - **12 стилів 360° аудіо-кола:** `wave`, `bars`, `shockwave`, `dual_bars`, `led_ring`, `dots_orbit`, `sunburst`, `polygon`, `helix`, `radar`, `eclipse`, `needles` — плюс **живий GPU-конструктор форми** (плавний морфінг будь-якого з 12 стилів у трикутник, квадрат, ромб, п'ятикутник, гексагон, зірку чи овал: 3–12 вершин, морфінг `-100%..+100%`, пропорції X↔Y, поворот, живий контур-прев'ю та власні пресети).
- **Пропускання візуалізаторів крізь активні GPU-ефекти** (CRT, 3D-стерео, глітч, bloom тощо).
- **MPRIS-інтеграція** (Spotify, браузери, MPV, Tauon тощо): кругла вінілова обкладинка альбому й назва треку, синхронізовані піксель-в-піксель із колом (включно з 3D-паралаксом, бас-зумом та випуклістю CRT) + опційне вилучення палітри з обкладинки.
- **Атмосферний аудіо-трек із FFT-ізоляцією:** зациклене відтворення будь-якого `.mp3`, `.ogg`, `.opus`, `.flac`, `.wav`, `.m4a` чи `.webm` (дощ, ліс, багаття тощо) із `~/.config/rwall/ambient/` або будь-якої папки — із плавним fade-in/fade-out, захистом від відлуння на кількох моніторах, автопаузою в іграх/повноекранному режимі, розумним **приглушенням до 25% або паузою під час музики/відео (MPRIS)** та **спектральним відніманням у реальному часі**, завдяки якому еквалайзер, коло й ефекти реагують виключно на музику і ніколи не смикаються від фонового звуку атмосфери.

### Вбудовані віджети поверх шпалер (позаду іконок — 100% сумісність на всіх WM)
Усі 6 віджетів мають **нуль залежностей від KDE Plasma** (однаково працюють у KDE Plasma 6, Hyprland, Sway, Niri, i3, bspwm та X11; GNOME — у статусі Pre-Alpha) та підтримують **розширену кастомізацію** (точний зсув X/Y, вибір системного шрифту, прозорість і `#HEX` колір фону картки, заокруглення кутів, товщина рамки та незалежна аудіореакція):
- **Годинник (9 стилів):** Мінімалізм, Glass, Neon, Аналоговий, Кіберпанк HUD, Глітч, Ретро LED, Аврора та механічний **3D перекидний Flip Clock** — плюс явний вибір **Секунд (`ЧЧ:ХХ` / `ЧЧ:ХХ:СС`)**, 5 ефектів, вибір шрифту, жирності та міжлітерного інтервалу.
- **Системний монітор + Диски (6 стилів):** Мінімалізм, Glass, Neon, Кіберпанк HUD, Аврора та компактна 1-рядкова стрічка — **CPU, RAM, GPU, VRAM, Температури** та **Диски / Сховище** (автовиявлення `/`, `/home`, примонтованих дисків і FUSE/`rclone` на кшталт `GoogleDrive` або власні шляхи через кому) з окремими прапорцями метрик та інтервалом (`1/2/5 с`).
- **Жива погода (Open-Meteo, без API-ключів):** 7 стилів (включно зі справжнім GPU Gaussian Neon), перемикач `°C` / `°F`, вибір деталей (місто, опис, вітер, вологість) та синхронізація з погодними GPU-ефектами.
- **Мережевий монітор (6 стилів):** жива швидкість **Download ↓ / Upload ↑** напряму з `/proc/net/dev`, двоколірний **Sparkline-графік**, назва активного інтерфейсу (авто або конкретний) та опційний лічильник трафіку за сесію (`GB`).
- **Заряд пристроїв (6 стилів):** батарея ноутбука, ДБЖ, Bluetooth-навушники, бездротова миша, клавіатура, геймпад і стилус через **асинхронний UPower D-Bus** із прямим fallback на **`/sys/class/power_supply`** (працює на мінімальних тайлових WM навіть без `upowerd`).
- **MPRIS вінілова обкладинка та назва треку:** піксельна синхронізація з 360° аудіо-колом, 3D-паралаксом і CRT.

### Галерея, Профілі, Пакети тем та Ігровий режим
- **Вбудована галерея шпалер:** асинхронний кеш мініатюр (`~/.cache/rwall/thumbs/`), Drag & Drop, Улюблені та **імпорт зі Steam Workshop (Wallpaper Engine)** в один клік.
- **Плейлист / слайдшоу, Профілі та розклад «День / Ніч»:** автоперемикання сцен за часом доби (`~/.config/rwall/profiles.json`).
- **Портативні `.rwall` пакети тем:** експорт та імпорт готової сцени (шпалера + ефекти + оверлей + шейдер + налаштування) одним архівом через UI або CLI.
- **Авто-палітра зі шпалери:** <1 мс для візуалізаторів, віджетів, **акцентного кольору KDE Plasma** та **рамок активних вікон Hyprland** (`general:col.active_border`).
- **Розумна автопауза (`0% CPU / 0% GPU`):**
  - **Feral GameMode** (`gamemoded`) через D-Bus
  - **Повноекранні / розгорнуті вікна** по моніторах (нативний KWin, **Hyprland**, **Sway**, **Niri**, **i3**, **bspwm** IPC)
  - **Блокування екрана** (`ScreenSaver`) та **робота від батареї** (`UPower`)

### Безпека та захист
- **Опційні локальні QML-віджети:** вимкнені за замовчуванням; при вмиканні `UserWidgetsOverlay` перевіряє кожен шлях через C++ `canonicalFilePath()` і суворо дозволяє запуск лише локальних `.qml` усередині `~/.config/rwall/widgets/` (блокує віддалені URL і вихід через симлінки).
- **Захищений імпорт `.rwall` тем:** ліміти на розмір архіву й розпакування кожного запису (захист від ZIP-бомб), безпечна арифметика зміщень, білі списки розширень файлів та автоматичне вирізання чутливих ключів (`CustomWidgetsEnabled`, `CustomWidgetsJson`, `AudioAlsaDevice` тощо), щоб стороння тема не могла тихо запустити скрипт або підмінити пристрій.
- **Ізольований IPC і сканер Workshop:** Unix-сокет із правами `0600` (лише поточний користувач), лімітом запиту `64 КБ` і обмеженням одночасних підключень; перевірка канонічних шляхів для `project.json` зі Steam Workshop; атомарний запис конфігів і «Улюблених» через `QSaveFile`.

### Папки конфігурації та кастомізації

| Шлях | Призначення |
|---|---|
| `~/.config/rwall/shaders/` | Власні GLSL-скрипти `.glsl` / `.frag` / `.qsb` у стилі ShaderToy (див. [SCRIPTING.md](SCRIPTING.md)) |
| `~/.config/rwall/widgets/` | Користувацькі опційні `.qml` / JS віджети (див. [SCRIPTING.md](SCRIPTING.md)) |
| `~/.config/rwall/ambient/` | Власні фонові аудіо-треки атмосфери (`.mp3`, `.ogg`, `.opus`, `.flac`, `.wav`, `.m4a`, `.webm`) |
| `~/.config/rwall/shape_presets.json` | Збережені користувацькі пресети форм кола та еквалайзера (стандартні захищені) |
| `~/.config/rwall/profiles.json` | Збережені профілі сцен та розклад «День / Ніч» |
| `~/.config/rwall/daemon.json` | Конфігурація автономного `rwall-daemon` по моніторах |

---

## Підтримка середовищ, заліза та аудіо

### Робочі столи та віконні менеджери

| Середовище | Інтеграція | Автопауза під Fullscreen | Синхронізація акценту |
|---|---|---|---|
| **KDE Plasma 6** | Нативний плагін шпалер (`org.rwall.wallpaper`) | KWin TaskManager | Акцент Plasma |
| **Hyprland** | `rwall-daemon` (`wlr-layer-shell`) + `rwall gui` | Прямий Hyprland IPC сокет | `col.active_border` |
| **Sway / Niri / River / Wayfire** | `rwall-daemon` (`wlr-layer-shell`) + `rwall gui` | `swaymsg` / `niri` IPC | Палітра віджетів |
| **i3 / bspwm / Awesome / Openbox / X11** | `rwall-daemon` (`_NET_WM_WINDOW_TYPE_DESKTOP` через XCB) | `i3-msg` / `bspc` IPC | Палітра віджетів |
| **GNOME 45–51 (Wayland)** *(Pre-Alpha)* | `rwall-daemon --gnome` + розширення `rwall@rwall.org` *(Pre-Alpha костиль)* | Розширення GNOME Shell *(експериментально)* | Палітра віджетів |

### Відеокарти, процесори та аудіо-архітектури

| Підсистема | Підтримувані бекенди | Примітки |
|---|---|---|
| **AMD GPU** | FFmpeg **VA-API** + нативна телеметрія `amdgpu` sysfs | Без додаткових залежностей |
| **Intel GPU** | FFmpeg **VA-API** + сенсори `i915` / `xe` hwmon | Інтегровані та Arc GPU |
| **NVIDIA GPU** | FFmpeg **NVDEC CUDA** / **VDPAU** + runtime **NVML** (`dlopen`) | Нуль залежностей CUDA при збірці |
| **CPU та архітектура** | `x86_64` і `aarch64` (`k10temp`, `zenpower`, `coretemp`, `acpitz`, `thinkpad`, `dell_smm`, `cpu_thermal`) | Багатопотоковий CPU fallback |
| **Аудіо** | **PipeWire / PulseAudio** (`parec` → `pw-record`) · опційна **ALSA архітектура** (`arecord` / `snd-aloop` / FIFO) | Чисте перемикання в UI або CLI |

---

## Залежності для збірки

- **Arch Linux:**
  ```bash
  sudo pacman -S --needed rust cargo cmake ninja qt6-base qt6-declarative qt6-multimedia qt6-shadertools kirigami ffmpeg
  # Для KDE Plasma 6:
  sudo pacman -S --needed libplasma
  # Для Hyprland / Sway / Niri (Wayland wlr-layer-shell):
  sudo pacman -S --needed layer-shell-qt qt6-wayland
  # Опційно (PipeWire/Pulse аудіо-реакція, ALSA-захоплення та ігровий режим):
  sudo pacman -S --needed pipewire-pulse alsa-utils gamemode
  ```
- **Fedora:**
  ```bash
  sudo dnf install rust cargo cmake ninja-build qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtmultimedia-devel qt6-qtshadertools-devel kf6-kirigami-devel plasma-workspace-devel layer-shell-qt-devel ffmpeg-free-devel libxcb-devel
  ```
- **Ubuntu / Debian (Qt6 / Plasma 6):**
  ```bash
  sudo apt install cargo rustc cmake ninja-build qt6-base-dev qt6-declarative-dev qt6-multimedia-dev qt6-shadertools-dev libavformat-dev libavcodec-dev libavutil-dev libswscale-dev libxcb1-dev
  ```

---

## Встановлення

### 1. Локально для користувача (без `sudo`)
```bash
git clone https://github.com/MTVshadow/RWall.git
cd RWall
./scripts/build_and_install.sh
```
- **KDE Plasma 6:** перезапусти `kquitapp6 plasmashell; kstart plasmashell`, далі **ПКМ по робочому столі → Налаштувати стільницю та шпалери → Тип шпалер → RWall (Rust GPU)**.
- **Hyprland:** додай у `~/.config/hypr/hyprland.conf`:
  ```ini
  exec-once = rwall-daemon
  ```
- **i3 / bspwm / AwesomeWM / Openbox (X11):**
  ```ini
  # i3 (~/.config/i3/config):
  exec --no-startup-id rwall-daemon
  # bspwm (~/.config/bspwm/bspwmrc):
  rwall-daemon &
  ```
- **Sway / Niri / Wayfire / systemd:**
  ```bash
  systemctl --user enable --now rwall-daemon
  ```
- **GNOME 45–51 (Pre-Alpha — експериментальний Wayland-костиль; Mutter не реалізує `wlr-layer-shell`):**
  > **Статус: Pre-Alpha / Експериментально.** Через те, що GNOME Mutter не підтримує `zwlr_layer_shell_v1` і регулярно ламає внутрішні API Shell/Clutter між версіями, підтримка GNOME зараз має статус **Pre-Alpha** з відомими проблемами мультимоніторності та автопаузи (найстабільніше працює один основний монітор). Для повноцінної щоденної роботи рекомендуються **KDE Plasma 6**, **Hyprland**, **Sway**, **Niri** або **i3/bspwm**.

  `./scripts/build_and_install.sh` (або `PKGBUILD`) встановлює експериментальне розширення-місток `rwall@rwall.org` (`gnome-extension/rwall@rwall.org/`), яке клонує поверхні `rwall-daemon --gnome` у `_backgroundGroup` і ховає їх із Overview / Alt+Tab.
  ```bash
  # 1. Раз перелогінься, щоб GNOME Shell підхопив нове розширення
  # 2. Увімкни експериментальне розширення-місток:
  gnome-extensions enable rwall@rwall.org
  # 3. Запусти демон (сам визначає GNOME або явно з --gnome):
  rwall-daemon --gnome
  # 4. Відкрий налаштування:
  rwall gui
  ```
- **Відкрити GUI налаштувань (`RWall Studio`) на будь-якому WM:**
  ```bash
  rwall gui          # або rwall-gui / rwall-daemon --settings
  ```
  Усі зміни зберігаються по моніторах у `~/.config/rwall/daemon.json` і миттєво застосовуються без перезапуску демона.

### 2. Системний пакет Arch Linux (`PKGBUILD`)
Встановлює `rwall`, `rwall-daemon`, `rwall-gui`, `rwall-daemon.service`, автодоповнення для `bash`/`zsh`/`fish` та плагін Plasma 6 (`x86_64` і `aarch64`):
```bash
makepkg -si
```

---

## CLI шпаргалка (`rwall`)

```bash
# Шпалера (фото, GIF, WebP, MP4, WebM) з GPU-переходом
rwall img ~/Wallpapers/cyber.mp4 --transition wave --duration 0.8 --angle 45 --fill cover
rwall img ~/Wallpapers/scene.mp4 --speed 0.5 -o HDMI-A-1
rwall speed 1.25

# Плейлист / слайдшоу з папки
rwall playlist ~/Wallpapers --interval 600 --shuffle --transition grow
rwall next
rwall prev
rwall playlist --stop

# GPU-ефекти (комбінуй через '+' або ',')
rwall effect glitch+stereo --intensity 0.8
rwall effect crt+bloom+glints --intensity 0.75
rwall effect noir | vhs | 3dglitch | cyberpunk | retro | rainynight | music
rwall effect none

# Ефект-накладання з файлу (GIF / MP4 / WebM / прозорий PNG)
rwall overlay ~/Effects/snow.mp4 --blend screen --opacity 0.85
rwall overlay --clear

# Аудіо-реакція (PipeWire/PulseAudio за замовчуванням або окрема ALSA архітектура)
rwall audio on --sensitivity 1.2 --fx-react 1.0 --fx-react-mask neon+bloom+glitch
rwall audio on --eq-opacity 0.85 --circle-opacity 0.9 --apply-effects true
rwall audio on --alsa=true                                      # ALSA авто (snd-aloop -> default)
rwall audio on --alsa=true --alsa-device plughw:Loopback,1,0    # конкретний ALSA PCM-пристрій
rwall audio on --alsa=true --alsa-device /tmp/mpd.fifo          # прямий PCM FIFO (напр. mpd)
rwall viz --color auto --circle-style dual_bars --circle-x 0.5 --circle-y 0.5 --circle-scale 1.1
rwall viz --eq-style horizon --eq-color rainbow --eq-scale 1.15 --eq-mirror true
rwall viz --color "#FF44CC"
rwall palette on                                                # синхронізувати акцент Plasma / Hyprland

# Збережені профілі та розклад День/Ніч
rwall profile save chill
rwall profile load chill
rwall profile list
rwall day-night on --morning chill --day work --evening synth --night noir

# Портативні пакети тем (.rwall)
rwall pack export ~/Themes/cyber.rwall --name "Cyber Night"
rwall pack import ~/Themes/cyber.rwall

# Мульти-WM демон і автономний GUI
rwall gui
rwall daemon --windowed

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

---

## Ліцензія

Проєкт розповсюджується за ліцензією **[GNU General Public License v3.0 or later](LICENSE)** (`GPL-3.0-or-later`) — повністю відкритий вихідний код: будь-які похідні версії також зобов'язані залишатися відкритими під тією самою ліцензією.
