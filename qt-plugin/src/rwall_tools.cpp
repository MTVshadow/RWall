#include "rwall_tools.h"
#include "rwall_core.h"

#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>

namespace {
QString takeRustString(char *ptr) {
    if (!ptr) {
        return QString();
    }
    QString out = QString::fromUtf8(ptr);
    rwall_free_string(ptr);
    return out;
}

QString rwallConfigBaseDir() {
    QString cfg = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation);
    if (cfg.isEmpty()) {
        cfg = QDir::homePath() + QStringLiteral("/.config");
    }
    return cfg + QStringLiteral("/rwall");
}

QString normalizeScriptPath(const QString &raw) {
    QString s = raw.trimmed();
    if (s.startsWith(QLatin1String("file://"))) {
        s = QUrl(s).toLocalFile();
    }
    return s;
}

const char *kExampleShaderRing = R"GLSL(// @name Neon Spectrum Ring (360° Audio Circle)
// @description Кастомне неонове 360° аудіо-коло з обертанням, ударною хвилею та зоряними іскрами
// @param radius 0.12 0.42 0.24 Радіус кола
// @param speed -2.0 2.0 0.45 Швидкість обертання
// @param glow 0.2 2.0 1.0 Яскравість світіння
// @param hue 0.0 1.0 0.54 Відтінок неону

vec3 rwallMain(vec2 uv, vec3 bg) {
    // Aspect-corrected centered coordinates with subtle cursor follow
    vec2 center = vec2(0.5, 0.5) + (iMouse - 0.5) * 0.03;
    vec2 p = uv - center;
    p.x *= iAspect;

    float r = length(p);
    float ang = atan(p.y, p.x);

    // Symmetric 0..1 angular coordinate around the circle
    float rotAng = mod(ang + iTime * p_speed + 3.14159265, 6.28318530) / 6.28318530;
    float sym = 1.0 - abs(rotAng * 2.0 - 1.0);

    float band = rwallBand(sym);
    float peak = rwallPeak(sym);

    // Dynamic ring radius boosted by bass & kick
    float baseR = p_radius + iBass * 0.032 + iKick * 0.022;
    float waveR = baseR + band * 0.115 * (0.55 + 0.75 * iIntensity);
    float peakR = baseR + peak * 0.130 * (0.55 + 0.75 * iIntensity);

    float dRing = abs(r - waveR);
    float core = exp(-dRing * 155.0) * 1.15;
    float halo = exp(-dRing * 28.0) * (0.45 + band * 0.95);
    float innerRim = exp(-abs(r - baseR) * 110.0) * 0.35;
    float peakArc = exp(-abs(r - peakR) * 170.0) * 0.65 * step(0.05, peak);

    // Beat-reactive expanding shockwave ring
    float shockT = fract(iTime * 0.65);
    float shockR = baseR + shockT * 0.24;
    float shock = exp(-abs(r - shockR) * 65.0) * (1.0 - shockT) * iKick * 0.55;

    // Color gradient combining user hue slider + wallpaper accent
    vec3 c1 = rwallHue(fract(p_hue + sym * 0.22 + iTime * 0.04));
    vec3 c2 = mix(rwallHue(fract(p_hue + 0.35)), iAccent1, 0.45);
    vec3 ringCol = mix(c1, c2, clamp(band * 1.1, 0.0, 1.0));

    // Subtle orbiting sparkles near the ring
    float sector = floor(rotAng * 48.0);
    float sparkRnd = rwallHash(vec2(sector, 13.7));
    float sparkR = waveR + 0.015 + fract(sparkRnd + iTime * 0.25) * 0.08 * (0.3 + iBass);
    float sparkAngDist = abs(fract(rotAng * 48.0) - 0.5);
    float spark = exp(-abs(r - sparkR) * 140.0) * exp(-sparkAngDist * 18.0) * (0.25 + iHigh * 1.6);

    vec3 fx = ringCol * (core + halo + innerRim + peakArc + shock) + vec3(1.0) * (core * 0.45 + spark * 0.85);
    return bg + fx * p_glow * (0.45 + 0.55 * iIntensity);
}
)GLSL";

const char *kExampleShaderPrismEq = R"GLSL(// @name Cyber Prism Equalizer (Reflected Spectrum)
// @description Дзеркальний кіберпанк-еквалайзер знизу екрана з піками та відбиттям на підлозі
// @param height 0.10 0.55 0.28 Висота смуг
// @param bars 12.0 64.0 32.0 Кількість смуг
// @param chroma 0.0 1.0 0.65 Райдужний спектр
// @param glow 0.2 2.0 1.0 Сила світіння

vec3 rwallMain(vec2 uv, vec3 bg) {
    float horizon = 0.82;
    float barCount = floor(clamp(p_bars, 12.0, 64.0));

    // Horizontal padding so bars frame the screen nicely
    float marginX = 0.06;
    float nx = (uv.x - marginX) / (1.0 - 2.0 * marginX);
    if (nx < 0.0 || nx > 1.0) {
        return bg;
    }

    float cell = nx * barCount;
    float cellIdx = floor(cell);
    float cellF = fract(cell);
    float binX = (cellIdx + 0.5) / barCount;

    // Slight U-curve balance so treble bars remain lively
    float band = rwallBand(binX) * (0.85 + 0.45 * binX);
    float peak = rwallPeak(binX) * (0.85 + 0.45 * binX);

    float barH = clamp(band * p_height * (0.6 + 0.7 * iIntensity), 0.004, 0.55);
    float peakH = clamp(peak * p_height * (0.6 + 0.7 * iIntensity), 0.006, 0.58);

    // Distance inside bar width with soft anti-aliased edge
    float edgeDist = abs(cellF - 0.5);
    float barMaskX = 1.0 - smoothstep(0.30, 0.39, edgeDist);

    // Main upward bars (uv.y = 0 at top, 1 at bottom)
    float upY = horizon - uv.y;
    float inBar = step(0.0, upY) * (1.0 - smoothstep(barH - 0.004, barH + 0.004, upY));
    // Segmented LED scanline notches
    float seg = 0.72 + 0.28 * smoothstep(0.18, 0.32, fract(upY * 72.0));
    float barAlpha = inBar * barMaskX * seg;

    // Floating peak cap
    float peakCap = exp(-abs(upY - peakH) * 260.0) * barMaskX * step(0.02, peakH);

    // Soft glossy reflection below the horizon
    float downY = uv.y - horizon;
    float refFade = exp(-max(downY, 0.0) * 14.0) * 0.42;
    float inRef = step(0.0, downY) * (1.0 - smoothstep(barH * 0.55 - 0.008, barH * 0.55 + 0.014, downY));
    float refAlpha = inRef * barMaskX * refFade;

    // Horizon laser line pulsing with kick
    float laser = exp(-abs(uv.y - horizon) * 220.0) * (0.35 + iKick * 0.85);

    // Color blend: wallpaper accent palette <-> rainbow prism
    vec3 prismCol = rwallHue(fract(binX * 0.75 + iTime * 0.05));
    vec3 palCol = mix(iAccent1, iAccent2, binX);
    vec3 col = mix(palCol, prismCol, p_chroma);

    // Ambient glow around active bar tips
    float tipGlow = exp(-abs(upY - barH) * 32.0) * barMaskX * band * 0.55;

    vec3 outFx = col * (barAlpha * 0.95 + refAlpha + tipGlow + laser * 0.8)
               + vec3(1.0) * (peakCap * 0.95 + barAlpha * 0.15);

    return bg + outFx * p_glow;
}
)GLSL";

const char *kExampleWidgetHud = R"QML(// @name Audio Greeting HUD
// @description Привітання за часом доби, живий 16-смуговий еквалайзер та поточний трек (QML / JS)
import QtQuick

Item {
    id: root
    anchors.fill: parent

    // Автоматично передається RWall:
    // rwall.audioBass, rwall.audioKick, rwall.audioBands (16 значень 0..1),
    // rwall.accentColor, rwall.accentColor2, rwall.mprisPlaying, rwall.mprisTitle,
    // rwall.mprisArtist, rwall.paused, rwall.width, rwall.height
    property var rwall: null

    readonly property color accent: (rwall && rwall.accentColor) ? rwall.accentColor : "#59D9FF"
    readonly property bool isPaused: rwall ? !!rwall.paused : false
    readonly property double kick: rwall ? (Number(rwall.audioKick) || 0.0) : 0.0

    property string greetingText: "Вітаю"
    property string clockShort: ""

    function refreshClock() {
        const now = new Date()
        const h = now.getHours()
        if (h >= 5 && h < 12) root.greetingText = "Доброго ранку"
        else if (h >= 12 && h < 18) root.greetingText = "Доброго дня"
        else if (h >= 18 && h < 23) root.greetingText = "Доброго вечора"
        else root.greetingText = "Доброї ночі"

        const hh = String(h).padStart(2, "0")
        const mm = String(now.getMinutes()).padStart(2, "0")
        root.clockShort = hh + ":" + mm
    }

    Component.onCompleted: refreshClock()

    Timer {
        interval: 15000
        running: !root.isPaused
        repeat: true
        onTriggered: root.refreshClock()
    }

    // Repaint the mini 16-band Canvas only when audio bands update and not paused
    Connections {
        target: root.rwall
        ignoreUnknownSignals: true
        function onAudioBandsChanged() {
            if (!root.isPaused) eqCanvas.requestPaint()
        }
    }

    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 44
        width: Math.min(parent.width - 48, 360)
        height: contentCol.implicitHeight + 28
        radius: 16
        color: Qt.rgba(0.05, 0.07, 0.12, 0.56)
        border.width: 1
        border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.42 + Math.min(0.45, root.kick * 0.4))
        scale: 1.0 + Math.min(0.035, root.kick * 0.025)

        Behavior on scale { NumberAnimation { duration: 75; easing.type: Easing.OutQuad } }

        Column {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 16
            spacing: 8

            Row {
                width: parent.width
                spacing: 8

                Text {
                    text: root.greetingText
                    color: "#F4F7FF"
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }

                Item { width: Math.max(8, parent.width - 180); height: 1 }

                Text {
                    text: root.clockShort
                    color: root.accent
                    font.pixelSize: 17
                    font.weight: Font.Bold
                }
            }

            Text {
                width: parent.width
                visible: text.length > 0
                elide: Text.ElideRight
                color: Qt.rgba(1, 1, 1, 0.80)
                font.pixelSize: 12
                text: {
                    if (!root.rwall || !root.rwall.mprisTitle) return ""
                    const artist = root.rwall.mprisArtist ? (root.rwall.mprisArtist + " — ") : ""
                    return (root.rwall.mprisPlaying ? "▶ " : "⏸ ") + artist + root.rwall.mprisTitle
                }
            }

            Canvas {
                id: eqCanvas
                width: parent.width
                height: 36
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    const bands = (root.rwall && root.rwall.audioBands) ? root.rwall.audioBands : []
                    const n = 16
                    const gap = 4
                    const barW = Math.max(3, (width - gap * (n - 1)) / n)
                    for (let i = 0; i < n; ++i) {
                        const v = i < bands.length ? Math.max(0.06, Math.min(1.0, Number(bands[i]) || 0.0)) : 0.08
                        const bh = Math.max(3, v * (height - 2))
                        const x = i * (barW + gap)
                        const y = height - bh
                        ctx.fillStyle = Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35 + v * 0.65)
                        ctx.fillRect(x, y, barW, bh)
                    }
                }
            }
        }
    }
}
)QML";

bool writeFileIfMissingOrUpdated(const QString &path, const char *content) {
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return false;
    }
    const QByteArray bytes(content);
    return f.write(bytes) == bytes.size();
}
}  // namespace

RWallTools::RWallTools(QObject *parent)
    : QObject(parent) {}

QString RWallTools::getProfilesJson() const {
    return takeRustString(rwall_profiles_get_json());
}

bool RWallTools::saveProfileJson(const QString &name, const QString &profileJson) {
    const QByteArray n = name.trimmed().toUtf8();
    const QByteArray j = profileJson.toUtf8();
    return rwall_profile_save_json(n.constData(), j.constData()) == 0;
}

bool RWallTools::loadProfile(const QString &name, const QString &output) {
    const QByteArray n = name.trimmed().toUtf8();
    const QByteArray o = output.trimmed().toUtf8();
    return rwall_profile_load(n.constData(), o.isEmpty() ? nullptr : o.constData()) == 0;
}

bool RWallTools::deleteProfile(const QString &name) {
    const QByteArray n = name.trimmed().toUtf8();
    return rwall_profile_delete(n.constData()) == 0;
}

bool RWallTools::setDayNightJson(const QString &scheduleJson) {
    const QByteArray j = scheduleJson.toUtf8();
    return rwall_day_night_set_json(j.constData()) == 0;
}

QString RWallTools::exportPack(
    const QString &destPath,
    const QString &name,
    const QString &profileJson,
    const QString &customShader,
    const QString &uiConfigJson
) {
    const QByteArray dest = destPath.trimmed().toUtf8();
    const QByteArray nm = name.trimmed().toUtf8();
    const QByteArray prof = profileJson.toUtf8();
    const QByteArray sh = customShader.trimmed().toUtf8();
    const QByteArray ui = uiConfigJson.toUtf8();
    return takeRustString(rwall_pack_export_json(
        dest.constData(),
        nm.isEmpty() ? nullptr : nm.constData(),
        prof.isEmpty() ? nullptr : prof.constData(),
        sh.isEmpty() ? nullptr : sh.constData(),
        ui.isEmpty() ? nullptr : ui.constData()
    ));
}

QString RWallTools::importPack(const QString &srcPath, bool applyNow) {
    const QByteArray src = srcPath.trimmed().toUtf8();
    return takeRustString(rwall_pack_import_json(src.constData(), applyNow ? 1 : 0));
}

void RWallTools::setHwAccel(bool enabled) {
    rwall_set_hwaccel(enabled ? 1 : 0);
}

QString RWallTools::defaultWallpapersDir() const {
    const QString homeWall = QDir::homePath() + QStringLiteral("/Wallpapers");
    if (QFileInfo::exists(homeWall) && QFileInfo(homeWall).isDir()) {
        return homeWall;
    }
    const QString pics = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    if (!pics.isEmpty() && QFileInfo::exists(pics)) {
        return pics;
    }
    return QDir::homePath();
}

QString RWallTools::userShadersDir() const {
    const QString dir = rwallConfigBaseDir() + QStringLiteral("/shaders");
    QDir().mkpath(dir);
    return dir;
}

QString RWallTools::userWidgetsDir() const {
    const QString dir = rwallConfigBaseDir() + QStringLiteral("/widgets");
    QDir().mkpath(dir);
    return dir;
}

QVariantMap RWallTools::parseShaderMetadata(const QString &path) const {
    QVariantMap out;
    const QString local = normalizeScriptPath(path);
    const QFileInfo fi(local);
    out.insert(QStringLiteral("path"), local);
    out.insert(QStringLiteral("fileName"), fi.fileName());
    out.insert(QStringLiteral("name"), fi.completeBaseName());
    out.insert(QStringLiteral("description"), QString());
    out.insert(QStringLiteral("isSimpleScript"), false);

    QVariantList params;
    if (fi.exists() && fi.isFile() && !local.endsWith(QStringLiteral(".qsb"), Qt::CaseInsensitive)) {
        QFile f(fi.absoluteFilePath());
        if (f.open(QIODevice::ReadOnly)) {
            const QString text = QString::fromUtf8(f.read(65536));
            const bool isSimple = !text.contains(QStringLiteral("#version"))
                && text.contains(QStringLiteral("rwallMain"));
            out.insert(QStringLiteral("isSimpleScript"), isSimple);

            const QStringList lines = text.split(QLatin1Char('\n'));
            for (const QString &line : lines) {
                const QString t = line.trimmed();
                if (!t.startsWith(QLatin1String("//"))) {
                    continue;
                }
                const int namePos = t.indexOf(QLatin1String("@name"));
                if (namePos != -1) {
                    const QString nm = t.mid(namePos + 5).trimmed();
                    if (!nm.isEmpty()) {
                        out.insert(QStringLiteral("name"), nm);
                    }
                    continue;
                }
                const int descPos = t.indexOf(QLatin1String("@description"));
                if (descPos != -1) {
                    const QString desc = t.mid(descPos + 12).trimmed();
                    if (!desc.isEmpty()) {
                        out.insert(QStringLiteral("description"), desc);
                    }
                    continue;
                }
                const int paramPos = t.indexOf(QLatin1String("@param"));
                if (paramPos != -1 && params.size() < 4) {
                    const QString rest = t.mid(paramPos + 6).trimmed();
                    const QStringList parts = rest.split(QLatin1Char(' '), Qt::SkipEmptyParts);
                    if (parts.size() >= 4) {
                        bool okMin = false, okMax = false, okDef = false;
                        const double minV = parts[1].toDouble(&okMin);
                        const double maxV = parts[2].toDouble(&okMax);
                        const double defV = parts[3].toDouble(&okDef);
                        if (okMin && okMax && okDef && maxV > minV) {
                            QVariantMap pm;
                            pm.insert(QStringLiteral("index"), params.size());
                            pm.insert(QStringLiteral("key"), parts[0]);
                            pm.insert(QStringLiteral("min"), minV);
                            pm.insert(QStringLiteral("max"), maxV);
                            pm.insert(QStringLiteral("def"), std::clamp(defV, minV, maxV));
                            const QString label = parts.size() >= 5
                                ? parts.mid(4).join(QLatin1Char(' '))
                                : parts[0];
                            pm.insert(QStringLiteral("label"), label);
                            params.append(pm);
                        }
                    }
                }
            }
        }
    }
    out.insert(QStringLiteral("params"), params);
    return out;
}

QVariantList RWallTools::listUserShaders() const {
    QVariantList result;
    const QDir dir(userShadersDir());
    const QStringList filters = {
        QStringLiteral("*.glsl"),
        QStringLiteral("*.frag"),
        QStringLiteral("*.qsb")
    };
    const QFileInfoList files = dir.entryInfoList(filters, QDir::Files | QDir::Readable, QDir::Name);
    for (const QFileInfo &fi : files) {
        result.append(parseShaderMetadata(fi.absoluteFilePath()));
    }
    return result;
}

QVariantList RWallTools::listUserWidgets() const {
    QVariantList result;
    const QDir dir(userWidgetsDir());
    const QFileInfoList files = dir.entryInfoList(
        {QStringLiteral("*.qml")},
        QDir::Files | QDir::Readable,
        QDir::Name
    );
    for (const QFileInfo &fi : files) {
        QVariantMap item;
        item.insert(QStringLiteral("path"), fi.absoluteFilePath());
        item.insert(QStringLiteral("fileName"), fi.fileName());
        item.insert(QStringLiteral("name"), fi.completeBaseName());
        item.insert(QStringLiteral("description"), QString());

        QFile f(fi.absoluteFilePath());
        if (f.open(QIODevice::ReadOnly)) {
            const QString header = QString::fromUtf8(f.read(4096));
            const QStringList lines = header.split(QLatin1Char('\n'));
            for (int i = 0; i < lines.size() && i < 16; ++i) {
                const QString t = lines[i].trimmed();
                if (!t.startsWith(QLatin1String("//"))) continue;
                const int namePos = t.indexOf(QLatin1String("@name"));
                if (namePos != -1) {
                    const QString nm = t.mid(namePos + 5).trimmed();
                    if (!nm.isEmpty()) item.insert(QStringLiteral("name"), nm);
                }
                const int descPos = t.indexOf(QLatin1String("@description"));
                if (descPos != -1) {
                    const QString desc = t.mid(descPos + 12).trimmed();
                    if (!desc.isEmpty()) item.insert(QStringLiteral("description"), desc);
                }
            }
        }
        result.append(item);
    }
    return result;
}

bool RWallTools::installExampleScripts() const {
    const QString sDir = userShadersDir();
    const QString wDir = userWidgetsDir();
    bool ok1 = writeFileIfMissingOrUpdated(sDir + QStringLiteral("/neon_spectrum_ring.glsl"), kExampleShaderRing);
    bool ok2 = writeFileIfMissingOrUpdated(sDir + QStringLiteral("/cyber_prism_eq.glsl"), kExampleShaderPrismEq);
    bool ok3 = writeFileIfMissingOrUpdated(wDir + QStringLiteral("/audio_greeting_hud.qml"), kExampleWidgetHud);
    return ok1 && ok2 && ok3;
}

void RWallTools::openFolderInFileManager(const QString &dirPath) const {
    const QString local = normalizeScriptPath(dirPath);
    if (local.isEmpty()) return;
    QDir().mkpath(local);
    const QFileInfo fi(local);
    if (!fi.exists() || !fi.isDir()) return;
    QDesktopServices::openUrl(QUrl::fromLocalFile(fi.canonicalFilePath()));
}

bool RWallTools::isAllowedUserWidgetPath(const QString &path) const {
    const QString raw = path.trimmed();
    if (raw.isEmpty()) return false;
    // Reject any remote or non-local URL scheme outright
    if (raw.contains(QLatin1String("://")) && !raw.startsWith(QLatin1String("file://"))) {
        return false;
    }
    const QString local = normalizeScriptPath(raw);
    const QFileInfo fi(local);
    if (!fi.exists() || !fi.isFile() || !local.endsWith(QLatin1String(".qml"), Qt::CaseInsensitive)) {
        return false;
    }
    const QString widgetsCanonical = QFileInfo(userWidgetsDir()).canonicalFilePath();
    const QString fileCanonical = fi.canonicalFilePath();
    if (widgetsCanonical.isEmpty() || fileCanonical.isEmpty()) {
        return false;
    }
    return fileCanonical.startsWith(widgetsCanonical + QLatin1Char('/'));
}

QString RWallTools::userAmbientDir() const {
    const QString dir = rwallConfigBaseDir() + QStringLiteral("/ambient");
    QDir().mkpath(dir);
    return dir;
}

QVariantList RWallTools::listUserAmbientTracks() const {
    QVariantList result;
    const QDir dir(userAmbientDir());
    const QStringList filters = {
        QStringLiteral("*.mp3"),
        QStringLiteral("*.ogg"),
        QStringLiteral("*.opus"),
        QStringLiteral("*.flac"),
        QStringLiteral("*.wav"),
        QStringLiteral("*.m4a"),
        QStringLiteral("*.aac"),
        QStringLiteral("*.webm"),
        QStringLiteral("*.mp4")
    };
    const QFileInfoList files = dir.entryInfoList(filters, QDir::Files | QDir::Readable, QDir::Name);
    for (const QFileInfo &fi : files) {
        QVariantMap item;
        item.insert(QStringLiteral("path"), fi.absoluteFilePath());
        item.insert(QStringLiteral("fileName"), fi.fileName());
        QString niceName = fi.completeBaseName();
        niceName.replace(QLatin1Char('_'), QLatin1Char(' '));
        niceName.replace(QLatin1Char('-'), QLatin1Char(' '));
        item.insert(QStringLiteral("name"), niceName.trimmed());
        result.append(item);
    }
    return result;
}

namespace {
QString shapePresetsFilePath() {
    const QString base = rwallConfigBaseDir();
    QDir().mkpath(base);
    return base + QStringLiteral("/shape_presets.json");
}

QJsonObject loadShapePresetsRoot() {
    QFile f(shapePresetsFilePath());
    if (!f.open(QIODevice::ReadOnly)) {
        return QJsonObject();
    }
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    return doc.isObject() ? doc.object() : QJsonObject();
}

bool saveShapePresetsRoot(const QJsonObject &root) {
    QSaveFile f(shapePresetsFilePath());
    if (!f.open(QIODevice::WriteOnly)) {
        return false;
    }
    f.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
    return f.commit();
}
}  // namespace

QVariantList RWallTools::listShapePresets(const QString &kind) const {
    const QString k = kind.trimmed().toLower();
    if (k != QLatin1String("circle") && k != QLatin1String("eq")) {
        return {};
    }
    const QJsonObject root = loadShapePresetsRoot();
    const QJsonArray arr = root.value(k).toArray();
    QVariantList out;
    for (const QJsonValue &v : arr) {
        if (!v.isObject()) continue;
        const QJsonObject obj = v.toObject();
        const QString name = obj.value(QStringLiteral("name")).toString().trimmed();
        if (name.isEmpty()) continue;
        QVariantMap item;
        item.insert(QStringLiteral("name"), name);
        item.insert(QStringLiteral("data"), obj.value(QStringLiteral("data")).toObject().toVariantMap());
        item.insert(QStringLiteral("builtin"), false);
        out.append(item);
    }
    return out;
}

bool RWallTools::saveShapePreset(const QString &kind, const QString &name, const QVariantMap &data) const {
    const QString k = kind.trimmed().toLower();
    const QString cleanName = name.trimmed();
    if ((k != QLatin1String("circle") && k != QLatin1String("eq")) || cleanName.isEmpty()) {
        return false;
    }
    QJsonObject root = loadShapePresetsRoot();
    const QJsonArray oldArr = root.value(k).toArray();
    QJsonArray nextArr;
    bool replaced = false;

    QJsonObject entry;
    entry.insert(QStringLiteral("name"), cleanName);
    entry.insert(QStringLiteral("data"), QJsonObject::fromVariantMap(data));

    for (const QJsonValue &v : oldArr) {
        if (!v.isObject()) continue;
        const QJsonObject obj = v.toObject();
        if (obj.value(QStringLiteral("name")).toString().trimmed().compare(cleanName, Qt::CaseInsensitive) == 0) {
            nextArr.append(entry);
            replaced = true;
        } else {
            nextArr.append(obj);
        }
    }
    if (!replaced) {
        nextArr.append(entry);
    }
    root.insert(k, nextArr);
    return saveShapePresetsRoot(root);
}

bool RWallTools::deleteShapePreset(const QString &kind, const QString &name) const {
    const QString k = kind.trimmed().toLower();
    const QString cleanName = name.trimmed();
    if ((k != QLatin1String("circle") && k != QLatin1String("eq")) || cleanName.isEmpty()) {
        return false;
    }
    QJsonObject root = loadShapePresetsRoot();
    const QJsonArray oldArr = root.value(k).toArray();
    QJsonArray nextArr;
    bool removed = false;
    for (const QJsonValue &v : oldArr) {
        if (!v.isObject()) continue;
        const QJsonObject obj = v.toObject();
        if (obj.value(QStringLiteral("name")).toString().trimmed().compare(cleanName, Qt::CaseInsensitive) == 0) {
            removed = true;
        } else {
            nextArr.append(obj);
        }
    }
    if (!removed) {
        return false;
    }
    root.insert(k, nextArr);
    return saveShapePresetsRoot(root);
}
