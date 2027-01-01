#include "rwall_item.h"
#include "gamemode_watcher.h"
#include "mpris_watcher.h"
#include "rwall_core.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QCursor>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QHoverEvent>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QMutex>
#include <QProcess>
#include <QQuickWindow>
#include <QSGGeometry>
#include <QSGGeometryNode>
#include <QSGMaterial>
#include <QSGMaterialShader>
#include <QSGTexture>
#include <QStandardPaths>
#include <QUrl>
#include <rhi/qrhi.h>
#include <algorithm>
#include <cmath>
#include <cstring>

namespace {

struct alignas(16) WallpaperUbo {
    float qtMatrix[16];
    float params0[4];  // opacity, progress, transitionType, angle
    float sizes0[4];   // dstW, dstH, currW, currH
    float sizes1[4];   // prevW, prevH, currFit, prevFit
    float flags[4];    // hasPrev, currFmt, prevFmt, packedColorFlags
    float fx[4];       // effectMask, effectIntensity, timeSec, audioPresence
    float audio0[4];   // bands 0..3
    float audio1[4];   // bands 4..7
    float audio2[4];   // bands 8..11
    float audio3[4];   // bands 12..15
    float peaks0[4];   // peaks 0..3
    float peaks1[4];   // peaks 4..7
    float peaks2[4];   // peaks 8..11
    float peaks3[4];   // peaks 12..15
    float mouse[4];    // mouseX, mouseY, mouseVel, parallaxStrength
    float ovParams[4]; // hasOverlay, ovFmt, ovBlend, ovOpacity
    float ovSizes[4];  // ovW, ovH, ovFit, ovColorFlags
    float viz[4];      // eqOpacity, circleOpacity, vizApplyFx, eqOffsetPx
    float pal0[4];     // accent1.rgb, vizColorMode
    float pal1[4];     // accent2.rgb, circleScale
    float pal2[4];     // customColor.rgb, eqScale
    float pal3[4];     // circleX, circleY, circleStyle, shockwavePhase
    float eqParams[4];  // eqStyle, eqMirror, nightDim, weatherOpacity
    float eqColor[4];   // eqCustomColor.rgb, eqColorMode
    float weather[4];   // weatherMode (0..5), weatherIntensity, windNorm, isDay
    float fxP[15][4];   // Per-effect 4-param blocks for the 15 visual GPU effects
    float vizTune0[4];  // circleAmp, circleRotSpeed, circleThickness, circleGlow
    float vizTune1[4];  // eqDensity, eqBarWidth, eqGlow, eqShowPeaks
    float fxAudio[4];   // fxAudioMask, fxAudioStrength, kickPulse, highPulse
    float gfx0[4];      // antiAliasing (0..2), postProcessing (0..2), lightingMode (0..2), reflectionMode (0..2)
    float gfx1[4];      // graphicsStrength (0.1..1.5), reserved...
    float blurCfg[4];   // blurMode (0..2), blurStrength (0..1), blurRadius (0.5..3.0), reserved
    float vigCfg[4];    // vignetteEnabled (0/1), vignetteStrength (0..1), vignetteRadius (0.1..1.2), vignetteSoftness (0.03..1.0)
    float vigColor[4];  // vignetteColor.rgb, vignetteMode (0..5)
    float userParams[4]; // Custom GLSL script @param slots 0..3
    float circleShape[4]; // sides (3..12), morph (-1..1), aspect (0.4..2.2), angleRad
    float eqShape0[4];    // mode (0..4), curve (-1..1), tiltRad, width (0.25..1.0)
    float eqShape1[4];    // offsetX (-0.45..0.45), reserved...
};
static_assert(sizeof(WallpaperUbo) == 880, "WallpaperUbo must match std140 layout");

QSGMaterialType *materialTypeForShader(const QString &qsbPath) {
    static QSGMaterialType builtinType;
    if (qsbPath.isEmpty()) {
        return &builtinType;
    }
    static QMutex mutex;
    static QHash<QString, QSGMaterialType *> customTypes;
    QMutexLocker locker(&mutex);
    auto it = customTypes.constFind(qsbPath);
    if (it != customTypes.constEnd()) {
        return it.value();
    }
    auto *t = new QSGMaterialType();
    customTypes.insert(qsbPath, t);
    return t;
}

struct RustFrameGuard {
    void *handle = nullptr;

    explicit RustFrameGuard(void *h) : handle(h) {}
    ~RustFrameGuard() {
        if (handle) {
            rwall_release_frame(handle);
        }
    }
    RustFrameGuard(const RustFrameGuard &) = delete;
    RustFrameGuard &operator=(const RustFrameGuard &) = delete;
};

void configureTexture(QSGTexture *tex) {
    if (!tex) {
        return;
    }
    tex->setFiltering(QSGTexture::Linear);
    tex->setHorizontalWrapMode(QSGTexture::ClampToEdge);
    tex->setVerticalWrapMode(QSGTexture::ClampToEdge);
}

// Persistent GPU RHI texture (supports native R8, RG8, RGBA8) that uploads raw
// decoded plane bytes in-place without QImage RGBA expansion, QThreadPool CPU
// conversion, or per-frame GPU texture allocation/destruction.
class RWallRhiTexture final : public QSGTexture {
public:
    RWallRhiTexture(QSize size, QRhiTexture::Format fmt, bool hasAlpha)
        : m_size(size), m_fmt(fmt), m_hasAlpha(hasAlpha) {
        configureTexture(this);
    }

    ~RWallRhiTexture() override = default;

    void scheduleUpload(
        const uint8_t *ptr,
        uint32_t bytes,
        uint32_t stride,
        const std::shared_ptr<RustFrameGuard> &guard
    ) {
        m_pendingPtr = ptr;
        m_pendingBytes = bytes;
        m_stride = stride;
        m_pendingGuard = guard;
        m_dirty = true;
    }

    qint64 comparisonKey() const override {
        return m_tex ? qint64(m_tex.get()) : qint64(this);
    }

    QRhiTexture *rhiTexture() const override {
        return m_tex.get();
    }

    QSize textureSize() const override {
        return m_size;
    }

    bool hasAlphaChannel() const override {
        return m_hasAlpha;
    }

    bool hasMipmaps() const override {
        return false;
    }

    void commitTextureOperations(QRhi *rhi, QRhiResourceUpdateBatch *batch) override {
        if (!rhi || !batch || m_size.isEmpty()) {
            return;
        }
        if (!m_tex || m_rhi != rhi || m_tex->pixelSize() != m_size || m_tex->format() != m_fmt) {
            m_tex.reset(rhi->newTexture(m_fmt, m_size, 1, {}));
            if (!m_tex || !m_tex->create()) {
                m_tex.reset();
                m_rhi = nullptr;
                return;
            }
            m_rhi = rhi;
            m_dirty = true;
        }
        if (m_dirty && m_pendingPtr && m_pendingBytes > 0) {
            const QByteArray raw = QByteArray::fromRawData(
                reinterpret_cast<const char *>(m_pendingPtr),
                static_cast<qsizetype>(m_pendingBytes)
            );
            QRhiTextureSubresourceUploadDescription sub(raw);
            sub.setDataStride(m_stride);
            batch->uploadTexture(
                m_tex.get(),
                QRhiTextureUploadDescription(QRhiTextureUploadEntry(0, 0, sub))
            );
            m_prevLiveGuard = std::move(m_liveGuard);
            m_liveGuard = m_pendingGuard;
            m_dirty = false;
        }
    }

private:
    std::unique_ptr<QRhiTexture> m_tex;
    QRhi *m_rhi = nullptr;
    QSize m_size;
    QRhiTexture::Format m_fmt = QRhiTexture::RGBA8;
    uint32_t m_stride = 0;
    bool m_hasAlpha = false;
    bool m_dirty = false;
    const uint8_t *m_pendingPtr = nullptr;
    uint32_t m_pendingBytes = 0;
    std::shared_ptr<RustFrameGuard> m_pendingGuard;
    std::shared_ptr<RustFrameGuard> m_liveGuard;
    std::shared_ptr<RustFrameGuard> m_prevLiveGuard;
};

struct PlaneTextures {
    std::unique_ptr<RWallRhiTexture> plane0;  // RGBA8 or Y (R8)
    std::unique_ptr<RWallRhiTexture> planeU;  // U (R8 for YUV420P) or UV (RG8 for NV12)
    std::unique_ptr<RWallRhiTexture> planeV;  // V (R8 for YUV420P only)
    uint32_t width = 0;
    uint32_t height = 0;
    uint32_t format = 0;
    uint32_t colorFlags = 0;

    void reset() {
        plane0.reset();
        planeU.reset();
        planeV.reset();
        width = 0;
        height = 0;
        format = 0;
        colorFlags = 0;
    }

    bool valid() const {
        if (format == 1) {
            return plane0 != nullptr && planeU != nullptr && planeV != nullptr;
        }
        if (format == 2) {
            return plane0 != nullptr && planeU != nullptr;
        }
        return plane0 != nullptr;
    }

    bool updateInPlace(
        const uint8_t *data,
        uint32_t w,
        uint32_t h,
        uint32_t fmt,
        uint32_t cFlags,
        bool preserveAlpha,
        const std::shared_ptr<RustFrameGuard> &guard
    ) {
        if (!data || w == 0 || h == 0) {
            return false;
        }
        const bool sameLayout = valid() && width == w && height == h && format == fmt;
        if (fmt == 1) {
            const uint32_t uvW = w / 2;
            const uint32_t uvH = h / 2;
            if (uvW == 0 || uvH == 0) {
                return false;
            }
            const size_t ySize = static_cast<size_t>(w) * static_cast<size_t>(h);
            const size_t uvSize = static_cast<size_t>(uvW) * static_cast<size_t>(uvH);
            if (!sameLayout) {
                plane0 = std::make_unique<RWallRhiTexture>(QSize(static_cast<int>(w), static_cast<int>(h)), QRhiTexture::R8, false);
                planeU = std::make_unique<RWallRhiTexture>(QSize(static_cast<int>(uvW), static_cast<int>(uvH)), QRhiTexture::R8, false);
                planeV = std::make_unique<RWallRhiTexture>(QSize(static_cast<int>(uvW), static_cast<int>(uvH)), QRhiTexture::R8, false);
            }
            plane0->scheduleUpload(data, static_cast<uint32_t>(ySize), w, guard);
            planeU->scheduleUpload(data + ySize, static_cast<uint32_t>(uvSize), uvW, guard);
            planeV->scheduleUpload(data + ySize + uvSize, static_cast<uint32_t>(uvSize), uvW, guard);
        } else if (fmt == 2) {
            const uint32_t uvW = w / 2;
            const uint32_t uvH = h / 2;
            if (uvW == 0 || uvH == 0) {
                return false;
            }
            const size_t ySize = static_cast<size_t>(w) * static_cast<size_t>(h);
            const size_t uvPlaneSize = static_cast<size_t>(w) * static_cast<size_t>(uvH);
            if (!sameLayout) {
                plane0 = std::make_unique<RWallRhiTexture>(QSize(static_cast<int>(w), static_cast<int>(h)), QRhiTexture::R8, false);
                planeU = std::make_unique<RWallRhiTexture>(QSize(static_cast<int>(uvW), static_cast<int>(uvH)), QRhiTexture::RG8, false);
                planeV.reset();
            }
            plane0->scheduleUpload(data, static_cast<uint32_t>(ySize), w, guard);
            planeU->scheduleUpload(data + ySize, static_cast<uint32_t>(uvPlaneSize), w, guard);
        } else {
            const size_t rgbaSize = static_cast<size_t>(w) * static_cast<size_t>(h) * 4u;
            if (!sameLayout) {
                plane0 = std::make_unique<RWallRhiTexture>(QSize(static_cast<int>(w), static_cast<int>(h)), QRhiTexture::RGBA8, preserveAlpha);
                planeU.reset();
                planeV.reset();
            }
            plane0->scheduleUpload(data, static_cast<uint32_t>(rgbaSize), w * 4u, guard);
        }
        width = w;
        height = h;
        format = fmt;
        colorFlags = cFlags;
        return valid();
    }
};

class RWallMaterial : public QSGMaterial {
public:
    QSGTexture *curr0 = nullptr;
    QSGTexture *currU = nullptr;
    QSGTexture *currV = nullptr;
    QSGTexture *prev0 = nullptr;
    QSGTexture *prevU = nullptr;
    QSGTexture *prevV = nullptr;
    QSGTexture *ov0 = nullptr;
    QSGTexture *ovU = nullptr;
    QSGTexture *ovV = nullptr;
    QSGTexture *fallbackTexture = nullptr;

    float progress = 1.0f;
    float transitionType = 0.0f;
    float angleRad = 0.0f;
    float dstW = 1.0f;
    float dstH = 1.0f;
    float currW = 1.0f;
    float currH = 1.0f;
    float prevW = 1.0f;
    float prevH = 1.0f;
    float currFit = 0.0f;
    float prevFit = 0.0f;
    float currFmt = 0.0f;
    float prevFmt = 0.0f;
    uint32_t currColorFlags = 0;
    uint32_t prevColorFlags = 0;
    uint32_t transformFlags = 0;
    float effectMask = 0.0f;
    float effectIntensity = 0.75f;
    float timeSec = 0.0f;
    float audioPresence = 0.0f;
    float audioBands[16] = {0.0f};
    float audioPeaks[16] = {0.0f};
    float mouseX = 0.5f;
    float mouseY = 0.5f;
    float mouseVel = 0.0f;
    float mouseParallax = 0.0f;
    float ovW = 1.0f;
    float ovH = 1.0f;
    float ovFit = 0.0f;
    float ovFmt = 0.0f;
    float ovBlend = 0.0f;
    float ovOpacity = 0.85f;
    uint32_t ovColorFlags = 0;
    float eqOpacity = 0.85f;
    float circleOpacity = 0.90f;
    float vizApplyFx = 0.0f;
    float vizColorMode = 0.0f;
    float accent1[3] = {0.45f, 0.85f, 1.0f};
    float accent2[3] = {0.85f, 0.55f, 1.0f};
    float customColor[3] = {0.35f, 0.85f, 1.0f};
    float circleX = 0.5f;
    float circleY = 0.5f;
    float circleScale = 1.0f;
    float eqScale = 1.0f;
    float circleStyle = 0.0f;
    float shockPhase = 0.0f;
    float eqStyle = 0.0f;
    float eqOffsetY = 0.0f;
    float eqMirror = 0.0f;
    float nightDim = 0.0f;
    float eqColorMode = 0.0f;
    float eqCustomColor[3] = {0.35f, 0.85f, 1.0f};
    float weatherMode = 0.0f;
    float weatherIntensity = 0.55f;
    float weatherOpacity = 0.80f;
    float weatherWindNorm = 0.25f;
    float weatherIsDay = 1.0f;
    float fxP[15][4] = {};
    float vizTune0[4] = {1.0f, 0.0f, 1.0f, 1.0f};
    float vizTune1[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    float fxAudio[4] = {81919.0f, 0.85f, 0.0f, 0.0f};
    float gfx0[4] = {0.0f, 0.0f, 0.0f, 0.0f};
    float gfx1[4] = {0.75f, 0.0f, 0.0f, 0.0f};
    float blurCfg[4] = {0.0f, 0.65f, 1.0f, 0.0f};
    float vigCfg[4] = {0.0f, 0.55f, 0.62f, 0.45f};
    float vigColor[4] = {0.0f, 0.0f, 0.0f, 0.0f};
    float userParams[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    float circleShape[4] = {6.0f, 0.0f, 1.0f, 0.0f};
    float eqShape0[4] = {0.0f, 0.0f, 0.0f, 1.0f};
    float eqShape1[4] = {0.0f, 0.0f, 0.0f, 0.0f};
    QString customFragQsb;
    bool hasOverlay = false;
    bool hasPrev = false;

    QSGMaterialType *type() const override {
        return materialTypeForShader(customFragQsb);
    }

    int compare(const QSGMaterial *other) const override {
        if (this < other) return -1;
        if (this > other) return 1;
        return 0;
    }

    QSGMaterialShader *createShader(QSGRendererInterface::RenderMode) const override;
};

class RWallShader : public QSGMaterialShader {
public:
    explicit RWallShader(const QString &customFragQsb = QString()) {
        setShaderFileName(VertexStage, QStringLiteral(":/org/rwall/shaders/shaders/wallpaper.vert.qsb"));
        if (!customFragQsb.isEmpty() && QFileInfo::exists(customFragQsb)) {
            setShaderFileName(FragmentStage, customFragQsb);
        } else {
            setShaderFileName(FragmentStage, QStringLiteral(":/org/rwall/shaders/shaders/wallpaper.frag.qsb"));
        }
    }

    bool updateUniformData(RenderState &state, QSGMaterial *newMaterial, QSGMaterial *) override {
        auto *mat = static_cast<RWallMaterial *>(newMaterial);
        QByteArray *buf = state.uniformData();
        if (!buf || buf->size() < static_cast<qsizetype>(sizeof(WallpaperUbo))) {
            return false;
        }

        WallpaperUbo ubo{};
        const QMatrix4x4 m = state.combinedMatrix();
        std::memcpy(ubo.qtMatrix, m.constData(), sizeof(ubo.qtMatrix));

        ubo.params0[0] = state.opacity();
        ubo.params0[1] = mat->progress;
        ubo.params0[2] = mat->transitionType;
        ubo.params0[3] = mat->angleRad;

        ubo.sizes0[0] = mat->dstW;
        ubo.sizes0[1] = mat->dstH;
        ubo.sizes0[2] = mat->currW;
        ubo.sizes0[3] = mat->currH;

        ubo.sizes1[0] = mat->prevW;
        ubo.sizes1[1] = mat->prevH;
        ubo.sizes1[2] = mat->currFit;
        ubo.sizes1[3] = mat->prevFit;

        ubo.flags[0] = mat->hasPrev ? 1.0f : 0.0f;
        ubo.flags[1] = mat->currFmt;
        ubo.flags[2] = mat->prevFmt;
        ubo.flags[3] = static_cast<float>(
            (mat->currColorFlags & 0xFu)
            + ((mat->prevColorFlags & 0xFu) * 16u)
            + ((mat->transformFlags & 0xFu) * 256u)
        );

        ubo.fx[0] = mat->effectMask;
        ubo.fx[1] = mat->effectIntensity;
        ubo.fx[2] = mat->timeSec;
        ubo.fx[3] = mat->audioPresence;

        for (int i = 0; i < 4; ++i) {
            ubo.audio0[i] = mat->audioBands[i];
            ubo.audio1[i] = mat->audioBands[i + 4];
            ubo.audio2[i] = mat->audioBands[i + 8];
            ubo.audio3[i] = mat->audioBands[i + 12];
            ubo.peaks0[i] = mat->audioPeaks[i];
            ubo.peaks1[i] = mat->audioPeaks[i + 4];
            ubo.peaks2[i] = mat->audioPeaks[i + 8];
            ubo.peaks3[i] = mat->audioPeaks[i + 12];
        }

        ubo.mouse[0] = mat->mouseX;
        ubo.mouse[1] = mat->mouseY;
        ubo.mouse[2] = mat->mouseVel;
        ubo.mouse[3] = mat->mouseParallax;

        ubo.ovParams[0] = mat->hasOverlay ? 1.0f : 0.0f;
        ubo.ovParams[1] = mat->ovFmt;
        ubo.ovParams[2] = mat->ovBlend;
        ubo.ovParams[3] = mat->ovOpacity;

        ubo.ovSizes[0] = mat->ovW;
        ubo.ovSizes[1] = mat->ovH;
        ubo.ovSizes[2] = mat->ovFit;
        ubo.ovSizes[3] = static_cast<float>(mat->ovColorFlags & 0xFu);

        ubo.viz[0] = mat->eqOpacity;
        ubo.viz[1] = mat->circleOpacity;
        ubo.viz[2] = mat->vizApplyFx;
        ubo.viz[3] = mat->eqOffsetY;

        ubo.pal0[0] = mat->accent1[0];
        ubo.pal0[1] = mat->accent1[1];
        ubo.pal0[2] = mat->accent1[2];
        ubo.pal0[3] = mat->vizColorMode;

        ubo.pal1[0] = mat->accent2[0];
        ubo.pal1[1] = mat->accent2[1];
        ubo.pal1[2] = mat->accent2[2];
        ubo.pal1[3] = mat->circleScale;

        ubo.pal2[0] = mat->customColor[0];
        ubo.pal2[1] = mat->customColor[1];
        ubo.pal2[2] = mat->customColor[2];
        ubo.pal2[3] = mat->eqScale;

        ubo.pal3[0] = mat->circleX;
        ubo.pal3[1] = mat->circleY;
        ubo.pal3[2] = mat->circleStyle;
        ubo.pal3[3] = mat->shockPhase;

        ubo.eqParams[0] = mat->eqStyle;
        ubo.eqParams[1] = mat->eqMirror;
        ubo.eqParams[2] = mat->nightDim;
        ubo.eqParams[3] = mat->weatherOpacity;

        ubo.eqColor[0] = mat->eqCustomColor[0];
        ubo.eqColor[1] = mat->eqCustomColor[1];
        ubo.eqColor[2] = mat->eqCustomColor[2];
        ubo.eqColor[3] = mat->eqColorMode;

        ubo.weather[0] = mat->weatherMode;
        ubo.weather[1] = mat->weatherIntensity;
        ubo.weather[2] = mat->weatherWindNorm;
        ubo.weather[3] = mat->weatherIsDay;

        std::memcpy(ubo.fxP, mat->fxP, sizeof(ubo.fxP));
        std::memcpy(ubo.vizTune0, mat->vizTune0, sizeof(ubo.vizTune0));
        std::memcpy(ubo.vizTune1, mat->vizTune1, sizeof(ubo.vizTune1));
        std::memcpy(ubo.fxAudio, mat->fxAudio, sizeof(ubo.fxAudio));
        std::memcpy(ubo.gfx0, mat->gfx0, sizeof(ubo.gfx0));
        std::memcpy(ubo.gfx1, mat->gfx1, sizeof(ubo.gfx1));
        std::memcpy(ubo.blurCfg, mat->blurCfg, sizeof(ubo.blurCfg));
        std::memcpy(ubo.vigCfg, mat->vigCfg, sizeof(ubo.vigCfg));
        std::memcpy(ubo.vigColor, mat->vigColor, sizeof(ubo.vigColor));
        std::memcpy(ubo.userParams, mat->userParams, sizeof(ubo.userParams));
        std::memcpy(ubo.circleShape, mat->circleShape, sizeof(ubo.circleShape));
        std::memcpy(ubo.eqShape0, mat->eqShape0, sizeof(ubo.eqShape0));
        std::memcpy(ubo.eqShape1, mat->eqShape1, sizeof(ubo.eqShape1));

        std::memcpy(buf->data(), &ubo, sizeof(ubo));
        return true;
    }

    void updateSampledImage(
        RenderState &state,
        int binding,
        QSGTexture **texture,
        QSGMaterial *newMaterial,
        QSGMaterial *
    ) override {
        auto *mat = static_cast<RWallMaterial *>(newMaterial);
        QSGTexture *fb = mat->fallbackTexture;
        QSGTexture *tex = fb;

        switch (binding) {
            case 1: tex = mat->curr0 ? mat->curr0 : fb; break;
            case 2: tex = mat->prev0 ? mat->prev0 : (mat->curr0 ? mat->curr0 : fb); break;
            case 3: tex = mat->currU ? mat->currU : fb; break;
            case 4: tex = mat->currV ? mat->currV : fb; break;
            case 5: tex = mat->prevU ? mat->prevU : fb; break;
            case 6: tex = mat->prevV ? mat->prevV : fb; break;
            case 7: tex = mat->ov0 ? mat->ov0 : fb; break;
            case 8: tex = mat->ovU ? mat->ovU : fb; break;
            case 9: tex = mat->ovV ? mat->ovV : fb; break;
            default: tex = fb; break;
        }
        if (tex) {
            tex->commitTextureOperations(state.rhi(), state.resourceUpdateBatch());
        }
        *texture = tex;
    }
};

QSGMaterialShader *RWallMaterial::createShader(QSGRendererInterface::RenderMode) const {
    return new RWallShader(customFragQsb);
}

class RWallNode : public QSGGeometryNode {
public:
    explicit RWallNode(QQuickWindow *window)
        : m_geometry(QSGGeometry::defaultAttributes_TexturedPoint2D(), 4) {
        setGeometry(&m_geometry);
        m_geometry.setDrawingMode(QSGGeometry::DrawTriangleStrip);

        m_material = new RWallMaterial();
        setMaterial(m_material);
        setFlag(OwnsMaterial, true);

        QImage fallbackImg(1, 1, QImage::Format_RGBA8888);
        fallbackImg.fill(QColor(18, 18, 24, 255));
        m_fallbackTexture.reset(window->createTextureFromImage(fallbackImg));
        configureTexture(m_fallbackTexture.get());
        m_material->fallbackTexture = m_fallbackTexture.get();
    }

    ~RWallNode() override {
        m_material->curr0 = nullptr;
        m_material->currU = nullptr;
        m_material->currV = nullptr;
        m_material->prev0 = nullptr;
        m_material->prevU = nullptr;
        m_material->prevV = nullptr;
        m_material->ov0 = nullptr;
        m_material->ovU = nullptr;
        m_material->ovV = nullptr;
        m_material->fallbackTexture = nullptr;
    }

    void syncMaterialTextures() {
        m_material->curr0 = currTex.plane0.get();
        m_material->currU = currTex.planeU.get();
        m_material->currV = currTex.planeV.get();
        m_material->currFmt = static_cast<float>(currTex.format);
        m_material->currColorFlags = currTex.colorFlags;

        m_material->prev0 = prevTex.plane0.get();
        m_material->prevU = prevTex.planeU.get();
        m_material->prevV = prevTex.planeV.get();
        m_material->prevFmt = static_cast<float>(prevTex.format);
        m_material->prevColorFlags = prevTex.colorFlags;

        m_material->ov0 = ovTex.plane0.get();
        m_material->ovU = ovTex.planeU.get();
        m_material->ovV = ovTex.planeV.get();
        m_material->ovFmt = static_cast<float>(ovTex.format);
        m_material->ovColorFlags = ovTex.colorFlags;
        m_material->hasOverlay = ovTex.valid();
    }

    void updateGeometry(const QRectF &rect) {
        if (rect == m_lastRect) {
            return;
        }
        m_lastRect = rect;
        QSGGeometry::updateTexturedRectGeometry(&m_geometry, rect, QRectF(0.0, 0.0, 1.0, 1.0));
        markDirty(QSGNode::DirtyGeometry);
    }

    RWallMaterial *materialPtr() const { return m_material; }

    PlaneTextures currTex;
    PlaneTextures prevTex;
    PlaneTextures ovTex;
    uint64_t uploadedMediaId = 0;
    uint64_t uploadedGen = 0;
    uint64_t uploadedOvGen = 0;

    bool transitioning = false;
    QElapsedTimer transitionTimer;
    float transitionDuration = 0.0f;
    float transitionElapsedPaused = 0.0f;
    bool wasPaused = false;

    QElapsedTimer fxTimer;
    float fxElapsedPaused = 0.0f;
    bool fxStarted = false;
    bool fxWasPaused = false;

    float bassAvg = 0.0f;
    float kickAvg = 0.0f;
    float kickEnv = 0.0f;
    float highAvg = 0.0f;
    float highEnv = 0.0f;
    QElapsedTimer audioDtTimer;
    bool audioDtStarted = false;
    bool shockActive = false;
    QElapsedTimer shockTimer;
    QElapsedTimer shockCooldown;
    bool shockCooldownStarted = false;

private:
    QSGGeometry m_geometry;
    QRectF m_lastRect;
    RWallMaterial *m_material = nullptr;
    std::unique_ptr<QSGTexture> m_fallbackTexture;
};

QString normalizeLocalPath(const QString &raw) {
    if (raw.startsWith(QStringLiteral("file://"))) {
        return QUrl(raw).toLocalFile();
    }
    return raw;
}

}  // namespace

RWallItem::RWallItem(QQuickItem *parent)
    : QQuickItem(parent),
      m_token(std::make_shared<AliveToken>()) {
    m_token->item = this;
    m_audioBandsQml.reserve(16);
    for (int i = 0; i < 16; ++i) {
        m_audioBandsQml.append(0.0);
    }
    resetDefaultEffectParams();
    setFlag(ItemHasContents, true);
    setAcceptHoverEvents(true);

    m_fxRepaintTimer.setInterval(33);
    m_fxRepaintTimer.setSingleShot(true);
    connect(&m_fxRepaintTimer, &QTimer::timeout, this, &RWallItem::requestPacedUpdate);

    m_paceDeferTimer.setSingleShot(true);
    connect(&m_paceDeferTimer, &QTimer::timeout, this, [this]() {
        m_paceTimer.restart();
        update();
    });

    m_mouseTimer.setInterval(33);
    connect(&m_mouseTimer, &QTimer::timeout, this, &RWallItem::pollMouseCursor);

    connect(MprisWatcher::instance(), &MprisWatcher::trackChanged, this, [this]() {
        if (!MprisWatcher::instance()->isPlaying()) {
            m_hasMprisPalette = false;
        }
        Q_EMIT mprisChanged();
        Q_EMIT accentColorChanged();
        update();
    });
}

RWallItem::~RWallItem() {
    m_fxRepaintTimer.stop();
    m_mouseTimer.stop();
    m_paceDeferTimer.stop();
    // Both ~RWallItem() and the queued notify lambda run on the GUI thread,
    // so clearing item & alive here guarantees zero use-after-free.
    m_token->alive.store(false, std::memory_order_release);
    m_token->item = nullptr;
    if (m_viewId != 0) {
        rwall_unregister_view(m_viewId);
        m_viewId = 0;
    }
}

void RWallItem::componentComplete() {
    QQuickItem::componentComplete();
    registerWithEngine();
    const int effMask = m_effectsMask | m_weatherEffectsMask;
    if ((m_effectsConfigured || m_weatherEffectsMask != 0) && effMask != 0) {
        const double effInt = (m_effectsMask == 0 && m_weatherEffectsMask != 0)
            ? std::max(m_effectIntensity, 0.55)
            : m_effectIntensity;
        rwall_set_effects(m_viewId, static_cast<uint32_t>(effMask), static_cast<float>(effInt));
    }
    rwall_set_hwaccel(m_hwAccel ? 1 : 0);
    if (m_fpsLimit > 0 && m_viewId != 0) {
        rwall_set_fps_limit(m_viewId, static_cast<uint32_t>(m_fpsLimit));
    }
    if (m_speedConfigured && !qFuzzyCompare(m_playbackSpeed, 1.0)) {
        rwall_set_speed(m_viewId, static_cast<float>(m_playbackSpeed));
    }
    if (m_audioBackendConfigured && !m_isPreview) {
        const QByteArray devUtf8 = m_audioAlsaDevice.toUtf8();
        rwall_set_audio_backend(m_audioAlsaMode ? 1 : 0, devUtf8.constData());
    }
    if (m_audioConfigured && m_viewId != 0) {
        rwall_set_audio(m_viewId, m_audioReactive ? 1 : 0, static_cast<float>(m_audioSensitivity));
    }
    if (m_fxAudioConfigured && m_viewId != 0) {
        rwall_set_fx_audio(m_viewId, static_cast<uint32_t>(m_fxAudioMask), static_cast<float>(m_fxAudioStrength));
    }
    if (m_vizConfigured && m_viewId != 0) {
        rwall_set_audio_viz(
            m_viewId,
            static_cast<float>(m_eqOpacity),
            static_cast<float>(m_circleOpacity),
            m_vizApplyEffects ? 1 : 0
        );
    }
    if (m_vizStyleConfigured && m_viewId != 0) {
        applyVizStyle();
    }
    if (m_paletteSyncConfigured && !m_isPreview && m_viewId != 0) {
        rwall_set_palette_sync(m_viewId, m_paletteSyncPlasma ? 1 : 0);
    }
    if (m_viewId != 0) {
        rwall_set_view_pause_policy(
            m_viewId,
            m_gameModeEnabled ? 1 : 0,
            m_pauseOnLockScreen ? 1 : 0,
            m_pauseOnBattery ? 1 : 0
        );
    }
    if (!m_customShader.isEmpty()) {
        resolveCustomShader();
    }
    if (m_overlayConfigured && !m_overlaySource.isEmpty()) {
        applyConfiguredOverlay();
    }
    if (m_playlistConfigured && !m_playlistDir.isEmpty() && !m_isPreview) {
        applyConfiguredPlaylist();
    } else {
        applyConfiguredSource();
    }
    updateMousePolling();
}

void RWallItem::registerWithEngine() {
    if (m_viewId != 0) {
        return;
    }
    // Ensure the singleton D-Bus watcher is initialized (per-monitor filtering lives in Rust Engine).
    GameModeWatcher::instance();
    auto *weakHolder = new std::weak_ptr<AliveToken>(m_token);
    const QByteArray nameUtf8 = m_outputName.toUtf8();
    m_viewId = rwall_register_view(
        nameUtf8.constData(),
        &RWallItem::onRustNotify,
        &RWallItem::onRustDrop,
        static_cast<void *>(weakHolder)
    );
    update();
}

void RWallItem::onRustDrop(void *userData) {
    delete static_cast<std::weak_ptr<AliveToken> *>(userData);
}

void RWallItem::onRustNotify(void *userData) {
    auto *weakHolder = static_cast<std::weak_ptr<AliveToken> *>(userData);
    if (!weakHolder) {
        return;
    }
    auto token = weakHolder->lock();
    if (!token || !token->alive.load(std::memory_order_acquire)) {
        return;
    }
    // Coalesce burst notifications so we never flood Qt's event queue.
    if (token->updatePending.exchange(true, std::memory_order_acq_rel)) {
        return;
    }
    QCoreApplication *app = QCoreApplication::instance();
    if (!app) {
        token->updatePending.store(false, std::memory_order_release);
        return;
    }
    // Post to QCoreApplication (process-lifetime) instead of raw `RWallItem*`,
    // eliminating the race where ~RWallItem() frees `item` before invokeMethod runs.
    QMetaObject::invokeMethod(
        app,
        [token]() {
            token->updatePending.store(false, std::memory_order_release);
            if (token->alive.load(std::memory_order_acquire) && token->item) {
                token->item->requestPacedUpdate();
            }
        },
        Qt::QueuedConnection
    );
}

int RWallItem::effectiveRepaintIntervalMs() const {
    if (m_fpsLimit > 0) {
        return std::clamp(static_cast<int>(std::lround(1000.0 / m_fpsLimit)), 7, 250);
    }
    return 33;
}

int RWallItem::effectiveMouseIntervalMs() const {
    if (m_fpsLimit > 0) {
        return std::clamp(static_cast<int>(std::lround(1000.0 / m_fpsLimit)), 16, 100);
    }
    return 16;
}

void RWallItem::requestPacedUpdate() {
    if (m_fpsLimit <= 0) {
        update();
        return;
    }
    const int minMs = std::max(4, static_cast<int>(std::lround(1000.0 / m_fpsLimit)));
    if (!m_paceTimer.isValid() || m_paceTimer.elapsed() >= minMs - 1) {
        m_paceDeferTimer.stop();
        m_paceTimer.restart();
        update();
    } else if (!m_paceDeferTimer.isActive()) {
        const int rem = std::max(1, minMs - static_cast<int>(m_paceTimer.elapsed()));
        m_paceDeferTimer.start(rem);
    }
}

void RWallItem::hoverMoveEvent(QHoverEvent *event) {
    if (!isVisible() || m_isPreview || m_paused || (m_viewId != 0 && rwall_is_paused(m_viewId) != 0)) {
        QQuickItem::hoverMoveEvent(event);
        return;
    }
    if (width() > 1.0 && height() > 1.0) {
        const QPointF p = event->position();
        m_mouseTarget = QPointF(
            std::clamp(p.x() / width(), 0.0, 1.0),
            std::clamp(p.y() / height(), 0.0, 1.0)
        );
        m_mouseIdleTicks = 0;
        const bool needsMouse = m_mouseParallax > 0.001
            || (m_effectsMask & ((1 << 13) | (1 << 3) | (1 << 16))) != 0
            || m_lightingMode >= 2
            || m_reflectionMode >= 2;
        if (needsMouse) {
            const int targetMs = effectiveMouseIntervalMs();
            if (!m_mouseTimer.isActive() || m_mouseTimer.interval() != targetMs) {
                m_mouseTimer.setInterval(targetMs);
                if (!m_mouseTimer.isActive()) {
                    m_mouseTimer.start();
                }
            }
            requestPacedUpdate();
        }
    }
    QQuickItem::hoverMoveEvent(event);
}

void RWallItem::itemChange(ItemChange change, const ItemChangeData &value) {
    QQuickItem::itemChange(change, value);
    if (change == ItemVisibleHasChanged) {
        if (!value.boolValue) {
            m_fxRepaintTimer.stop();
            m_mouseTimer.stop();
            m_paceDeferTimer.stop();
            m_mouseVel = 0.0f;
        } else {
            updateMousePolling();
            update();
        }
    }
}

void RWallItem::updateMousePolling() {
    const bool enginePaused = m_paused || (m_viewId != 0 && rwall_is_paused(m_viewId) != 0);
    const bool wantMouse =
        isVisible()
        && !m_isPreview
        && !enginePaused
        && (m_mouseParallax > 0.001
            || (m_effectsMask & ((1 << 13) | (1 << 3) | (1 << 16))) != 0
            || m_lightingMode >= 2
            || m_reflectionMode >= 2);
    if (wantMouse) {
        const int targetMs = effectiveMouseIntervalMs();
        if (!m_mouseTimer.isActive() || m_mouseTimer.interval() != targetMs) {
            m_mouseTimer.setInterval(targetMs);
            if (!m_mouseTimer.isActive()) {
                m_mouseTimer.start();
            }
        }
    } else {
        m_mouseTimer.stop();
        m_mouseVel = 0.0f;
    }
}

void RWallItem::pollMouseCursor() {
    if (!isVisible() || !window() || m_paused || (m_viewId != 0 && rwall_is_paused(m_viewId) != 0)) {
        return;
    }
    const QRect geo = window()->geometry();
    if (geo.width() > 0 && geo.height() > 0) {
        const QPoint gpos = QCursor::pos();
        const double nx = std::clamp(static_cast<double>(gpos.x() - geo.x()) / geo.width(), 0.0, 1.0);
        const double ny = std::clamp(static_cast<double>(gpos.y() - geo.y()) / geo.height(), 0.0, 1.0);
        m_mouseTarget = QPointF(nx, ny);
    }

    const QPointF diff = m_mouseTarget - m_mouseSmooth;
    const double dist = std::hypot(diff.x(), diff.y());
    if (dist > 0.0003 || m_mouseVel > 0.005f) {
        m_mouseSmooth += diff * 0.14;
        const float instantVel = static_cast<float>(std::min(dist * 18.0, 1.5));
        m_mouseVel = m_mouseVel * 0.84f + instantVel * 0.16f;
        if (m_mouseVel < 0.004f) {
            m_mouseVel = 0.0f;
        }
        m_mouseIdleTicks = 0;
        const int targetMs = effectiveMouseIntervalMs();
        if (m_mouseTimer.interval() != targetMs) {
            m_mouseTimer.setInterval(targetMs);
        }
        Q_EMIT mousePosChanged();
        requestPacedUpdate();
    } else {
        m_mouseVel = 0.0f;
        ++m_mouseIdleTicks;
        // Drop to low-power 200ms check once cursor has settled (0 GPU repaints while still).
        if (m_mouseIdleTicks > 20 && m_mouseTimer.interval() != 200) {
            m_mouseTimer.setInterval(200);
        }
    }
}

void RWallItem::setOutputName(const QString &name) {
    const QString clean = name.isEmpty() ? QStringLiteral("default") : name;
    if (m_outputName == clean) {
        return;
    }
    m_outputName = clean;
    Q_EMIT outputNameChanged();
}

void RWallItem::setSource(const QString &src) {
    if (m_source == src) {
        return;
    }
    m_source = src;
    Q_EMIT sourceChanged();
    if (isComponentComplete() && m_playlistDir.isEmpty()) {
        applyConfiguredSource();
    }
}

void RWallItem::setTransition(const QString &t) {
    if (m_transition == t) {
        return;
    }
    m_transition = t;
    Q_EMIT transitionChanged();
}

void RWallItem::setTransitionDuration(double sec) {
    if (qFuzzyCompare(m_transitionDuration, sec)) {
        return;
    }
    m_transitionDuration = sec;
    Q_EMIT transitionDurationChanged();
}

void RWallItem::setTransitionAngle(double deg) {
    if (qFuzzyCompare(m_transitionAngle, deg)) {
        return;
    }
    m_transitionAngle = deg;
    Q_EMIT transitionAngleChanged();
}

void RWallItem::setFillMode(const QString &mode) {
    if (m_fillMode == mode) {
        return;
    }
    m_fillMode = mode;
    Q_EMIT fillModeChanged();
    if (isComponentComplete() && !m_source.isEmpty()) {
        applyConfiguredSource();
    }
}

void RWallItem::setFlipHorizontal(bool flip) {
    if (m_flipHorizontal == flip) {
        return;
    }
    m_flipHorizontal = flip;
    Q_EMIT flipHorizontalChanged();
    update();
}

void RWallItem::setFlipVertical(bool flip) {
    if (m_flipVertical == flip) {
        return;
    }
    m_flipVertical = flip;
    Q_EMIT flipVerticalChanged();
    update();
}

void RWallItem::setMediaRotation(int degrees) {
    const int normalized = (((degrees % 360) + 360) % 360 / 90) * 90;
    if (m_mediaRotation == normalized) {
        return;
    }
    m_mediaRotation = normalized;
    Q_EMIT mediaRotationChanged();
    update();
}

void RWallItem::setEffectsMask(int mask) {
    const int clean = std::max(0, mask);
    if (m_effectsMask == clean && !isComponentComplete()) {
        m_effectsConfigured = true;
        return;
    }
    m_effectsMask = clean;
    m_effectsConfigured = true;
    Q_EMIT effectsMaskChanged();
    if (isComponentComplete() && m_viewId != 0) {
        const int effMask = m_effectsMask | m_weatherEffectsMask;
        const double effInt = (m_effectsMask == 0 && m_weatherEffectsMask != 0)
            ? std::max(m_effectIntensity, 0.55)
            : m_effectIntensity;
        rwall_set_effects(m_viewId, static_cast<uint32_t>(effMask), static_cast<float>(effInt));
    }
    updateMousePolling();
}

void RWallItem::setEffectIntensity(double intensity) {
    const double clamped = std::clamp(intensity, 0.0, 1.0);
    if (qFuzzyCompare(m_effectIntensity, clamped)) {
        return;
    }
    m_effectIntensity = clamped;
    Q_EMIT effectIntensityChanged();
    Q_EMIT crtBulgeChanged();
    if (isComponentComplete() && m_viewId != 0) {
        const int effMask = m_effectsMask | m_weatherEffectsMask;
        const double effInt = (m_effectsMask == 0 && m_weatherEffectsMask != 0)
            ? std::max(m_effectIntensity, 0.55)
            : m_effectIntensity;
        rwall_set_effects(m_viewId, static_cast<uint32_t>(effMask), static_cast<float>(effInt));
    }
}

void RWallItem::setNightDim(double dim) {
    const double clamped = std::clamp(dim, 0.0, 0.5);
    if (qFuzzyCompare(m_nightDim, clamped)) {
        return;
    }
    m_nightDim = clamped;
    Q_EMIT nightDimChanged();
    update();
}

void RWallItem::setWeatherEffectsMask(int mask) {
    const int clean = std::max(0, mask);
    if (m_weatherEffectsMask == clean) {
        return;
    }
    m_weatherEffectsMask = clean;
    Q_EMIT weatherEffectsMaskChanged();
    if (isComponentComplete() && m_viewId != 0) {
        const int effMask = m_effectsMask | m_weatherEffectsMask;
        const double effInt = (m_effectsMask == 0 && m_weatherEffectsMask != 0)
            ? std::max(m_effectIntensity, 0.55)
            : m_effectIntensity;
        rwall_set_effects(m_viewId, static_cast<uint32_t>(effMask), static_cast<float>(effInt));
    }
    updateMousePolling();
}

uint32_t RWallItem::parseWeatherEffect(const QString &name) {
    const QString s = name.toLower();
    if (s == QLatin1String("snow")) return 1;
    if (s == QLatin1String("fog") || s == QLatin1String("mist")) return 2;
    if (s == QLatin1String("rain") || s == QLatin1String("drizzle")) return 3;
    if (s == QLatin1String("storm") || s == QLatin1String("thunder")) return 4;
    if (s == QLatin1String("sun") || s == QLatin1String("sunbeams") || s == QLatin1String("clear")) return 5;
    return 0;
}

void RWallItem::setWeatherEffect(const QString &effect) {
    const QString clean = effect.trimmed().isEmpty() ? QStringLiteral("none") : effect.trimmed().toLower();
    if (m_weatherEffect == clean) {
        return;
    }
    m_weatherEffect = clean;
    Q_EMIT weatherEffectChanged();
    update();
}

void RWallItem::setWeatherIntensity(double intensity) {
    const double clamped = std::clamp(intensity, 0.0, 1.0);
    if (qFuzzyCompare(m_weatherIntensity, clamped)) {
        return;
    }
    m_weatherIntensity = clamped;
    Q_EMIT weatherIntensityChanged();
    update();
}

void RWallItem::setWeatherOpacity(double opacity) {
    const double clamped = std::clamp(opacity, 0.0, 1.0);
    if (qFuzzyCompare(m_weatherOpacity, clamped)) {
        return;
    }
    m_weatherOpacity = clamped;
    Q_EMIT weatherOpacityChanged();
    update();
}

void RWallItem::setWeatherWind(double kmh) {
    const double clamped = std::clamp(kmh, 0.0, 120.0);
    if (qFuzzyCompare(m_weatherWind, clamped)) {
        return;
    }
    m_weatherWind = clamped;
    Q_EMIT weatherWindChanged();
    update();
}

void RWallItem::setWeatherIsDay(bool isDay) {
    if (m_weatherIsDay == isDay) {
        return;
    }
    m_weatherIsDay = isDay;
    Q_EMIT weatherIsDayChanged();
    update();
}

void RWallItem::setHwAccel(bool enabled) {
    if (m_hwAccel == enabled) {
        return;
    }
    m_hwAccel = enabled;
    rwall_set_hwaccel(m_hwAccel ? 1 : 0);
    Q_EMIT hwAccelChanged();
}

void RWallItem::setFpsLimit(int fps) {
    const int clamped = (fps <= 0) ? 0 : std::clamp(fps, 10, 240);
    if (m_fpsLimit == clamped) {
        return;
    }
    m_fpsLimit = clamped;
    m_fxRepaintTimer.setInterval(effectiveRepaintIntervalMs());
    if (m_fpsLimit <= 0) {
        m_paceDeferTimer.stop();
    }
    if (m_viewId != 0) {
        rwall_set_fps_limit(m_viewId, static_cast<uint32_t>(m_fpsLimit));
    }
    updateMousePolling();
    Q_EMIT fpsLimitChanged();
    update();
}

void RWallItem::setAntiAliasing(int mode) {
    const int clamped = std::clamp(mode, 0, 2);
    if (m_antiAliasing == clamped) {
        return;
    }
    m_antiAliasing = clamped;
    Q_EMIT antiAliasingChanged();
    update();
}

void RWallItem::setPostProcessing(int mode) {
    const int clamped = std::clamp(mode, 0, 2);
    if (m_postProcessing == clamped) {
        return;
    }
    m_postProcessing = clamped;
    Q_EMIT postProcessingChanged();
    update();
}

void RWallItem::setLightingMode(int mode) {
    const int clamped = std::clamp(mode, 0, 2);
    if (m_lightingMode == clamped) {
        return;
    }
    m_lightingMode = clamped;
    updateMousePolling();
    Q_EMIT lightingModeChanged();
    update();
}

void RWallItem::setReflectionMode(int mode) {
    const int clamped = std::clamp(mode, 0, 2);
    if (m_reflectionMode == clamped) {
        return;
    }
    m_reflectionMode = clamped;
    updateMousePolling();
    Q_EMIT reflectionModeChanged();
    update();
}

void RWallItem::setGraphicsStrength(double strength) {
    const double clamped = std::clamp(strength, 0.1, 1.5);
    if (qFuzzyCompare(m_graphicsStrength, clamped)) {
        return;
    }
    m_graphicsStrength = clamped;
    Q_EMIT graphicsStrengthChanged();
    update();
}

void RWallItem::setBlurMode(int mode) {
    const int clamped = std::clamp(mode, 0, 5);
    if (m_blurMode == clamped) return;
    m_blurMode = clamped;
    Q_EMIT blurModeChanged();
    update();
}

void RWallItem::setBlurStrength(double strength) {
    const double clamped = std::clamp(strength, 0.0, 1.0);
    if (qFuzzyCompare(m_blurStrength, clamped)) return;
    m_blurStrength = clamped;
    Q_EMIT blurStrengthChanged();
    update();
}

void RWallItem::setBlurRadius(double radius) {
    const double clamped = std::clamp(radius, 0.4, 3.0);
    if (qFuzzyCompare(m_blurRadius, clamped)) return;
    m_blurRadius = clamped;
    Q_EMIT blurRadiusChanged();
    update();
}

void RWallItem::setVignetteEnabled(bool enabled) {
    if (m_vignetteEnabled == enabled) return;
    m_vignetteEnabled = enabled;
    Q_EMIT vignetteEnabledChanged();
    update();
}

void RWallItem::setVignetteMode(int mode) {
    const int clamped = std::clamp(mode, 0, 5);
    if (m_vignetteMode == clamped) return;
    m_vignetteMode = clamped;
    Q_EMIT vignetteModeChanged();
    update();
}

void RWallItem::setVignetteStrength(double strength) {
    const double clamped = std::clamp(strength, 0.0, 1.0);
    if (qFuzzyCompare(m_vignetteStrength, clamped)) return;
    m_vignetteStrength = clamped;
    Q_EMIT vignetteStrengthChanged();
    update();
}

void RWallItem::setVignetteRadius(double radius) {
    const double clamped = std::clamp(radius, 0.10, 1.20);
    if (qFuzzyCompare(m_vignetteRadius, clamped)) return;
    m_vignetteRadius = clamped;
    Q_EMIT vignetteRadiusChanged();
    update();
}

void RWallItem::setVignetteSoftness(double softness) {
    const double clamped = std::clamp(softness, 0.03, 1.0);
    if (qFuzzyCompare(m_vignetteSoftness, clamped)) return;
    m_vignetteSoftness = clamped;
    Q_EMIT vignetteSoftnessChanged();
    update();
}

void RWallItem::setVignetteColor(const QString &hex) {
    const QString trimmed = hex.trimmed();
    if (m_vignetteColor == trimmed) return;
    m_vignetteColor = trimmed;
    Q_EMIT vignetteColorChanged();
    update();
}

void RWallItem::resetDefaultEffectParams() {
    static constexpr float kDefaults[15][4] = {
        {1.00f, 1.15f, 1.00f, 0.00f}, // 0: bw       (strength, contrast, brightness, tint)
        {1.00f, 1.00f, 1.00f, 1.00f}, // 1: glitch   (strength, frequency, rgbSplit, sliceSize)
        {1.00f, 1.00f, 1.00f, 1.00f}, // 2: film     (strength, grain, scratches, vignette)
        {1.00f, 1.00f, 1.00f, 1.00f}, // 3: stereo   (strength, depth, parallaxBoost, saturation)
        {1.00f, 1.00f, 1.00f, 1.00f}, // 4: crt      (strength, curvature, scanlines, chromaGlint)
        {1.00f, 0.45f, 1.00f, 1.00f}, // 5: bloom    (strength, threshold, radius, saturation)
        {1.00f, 1.00f, 14.0f, 0.00f}, // 6: pixel    (strength, pixelSize, colorLevels, gridLines)
        {1.00f, 1.00f, 1.00f, 0.35f}, // 7: sepia    (strength, warmth, contrast, vignette)
        {1.00f, 1.00f, 0.00f, 0.35f}, // 8: neon     (strength, sensitivity, hueShift, bgDim)
        {1.00f, 1.00f, 1.00f, 0.00f}, // 9: vapor    (strength, pinkAccent, cyanShadow, hueShift)
        {1.00f, 1.00f, 1.00f, 1.00f}, // 10: rain    (strength, speed, density, refraction)
        {1.00f, 1.00f, 1.00f, 0.33f}, // 11: matrix  (strength, speed, density, hue)
        {1.00f, 1.00f, 0.00f, 0.00f}, // 12: thermal (strength, contrast, bias, invert)
        {1.00f, 1.00f, 1.00f, 1.00f}, // 13: ripple  (strength, speed, frequency, caustics)
        {1.00f, 1.00f, 1.00f, 0.35f}, // 14: glints  (strength, density, size, anamorphicColor)
    };
    std::memcpy(m_fxParams, kDefaults, sizeof(m_fxParams));
}

void RWallItem::parseEffectParamsJson() {
    resetDefaultEffectParams();
    if (m_effectParamsJson.trimmed().isEmpty()) {
        return;
    }
    const QJsonDocument doc = QJsonDocument::fromJson(m_effectParamsJson.toUtf8());
    if (!doc.isObject()) {
        return;
    }
    static const char *const kKeys[15] = {
        "bw", "glitch", "film", "stereo", "crt", "bloom", "pixel",
        "sepia", "neon", "vaporwave", "rain", "matrix", "thermal", "ripple", "glints"
    };
    const QJsonObject obj = doc.object();
    for (int i = 0; i < 15; ++i) {
        const QJsonValue val = obj.value(QLatin1String(kKeys[i]));
        if (!val.isArray()) {
            continue;
        }
        const QJsonArray arr = val.toArray();
        for (int j = 0; j < 4 && j < arr.size(); ++j) {
            if (arr[j].isDouble()) {
                m_fxParams[i][j] = static_cast<float>(arr[j].toDouble());
            }
        }
    }
}

void RWallItem::setEffectParamsJson(const QString &json) {
    if (m_effectParamsJson == json) {
        return;
    }
    m_effectParamsJson = json;
    parseEffectParamsJson();
    Q_EMIT effectParamsJsonChanged();
    Q_EMIT crtBulgeChanged();
    update();
}

void RWallItem::setCircleAmp(double v) {
    const double clamped = std::clamp(v, 0.2, 2.5);
    if (qFuzzyCompare(m_circleAmp, clamped)) return;
    m_circleAmp = clamped;
    Q_EMIT circleAmpChanged();
    update();
}

void RWallItem::setCircleRotSpeed(double v) {
    const double clamped = std::clamp(v, -2.5, 2.5);
    if (qFuzzyCompare(m_circleRotSpeed, clamped)) return;
    m_circleRotSpeed = clamped;
    Q_EMIT circleRotSpeedChanged();
    update();
}

void RWallItem::setCircleThickness(double v) {
    const double clamped = std::clamp(v, 0.4, 2.2);
    if (qFuzzyCompare(m_circleThickness, clamped)) return;
    m_circleThickness = clamped;
    Q_EMIT circleThicknessChanged();
    update();
}

void RWallItem::setCircleGlow(double v) {
    const double clamped = std::clamp(v, 0.0, 2.5);
    if (qFuzzyCompare(m_circleGlow, clamped)) return;
    m_circleGlow = clamped;
    Q_EMIT circleGlowChanged();
    update();
}

void RWallItem::setEqDensity(double v) {
    const double clamped = std::clamp(v, 0.5, 2.0);
    if (qFuzzyCompare(m_eqDensity, clamped)) return;
    m_eqDensity = clamped;
    Q_EMIT eqDensityChanged();
    update();
}

void RWallItem::setEqBarWidth(double v) {
    const double clamped = std::clamp(v, 0.4, 1.8);
    if (qFuzzyCompare(m_eqBarWidth, clamped)) return;
    m_eqBarWidth = clamped;
    Q_EMIT eqBarWidthChanged();
    update();
}

void RWallItem::setEqGlow(double v) {
    const double clamped = std::clamp(v, 0.0, 2.5);
    if (qFuzzyCompare(m_eqGlow, clamped)) return;
    m_eqGlow = clamped;
    Q_EMIT eqGlowChanged();
    update();
}

void RWallItem::setEqShowPeaks(bool show) {
    if (m_eqShowPeaks == show) return;
    m_eqShowPeaks = show;
    Q_EMIT eqShowPeaksChanged();
    update();
}

void RWallItem::setOverlaySource(const QString &src) {
    const QString local = normalizeLocalPath(src);
    if (m_overlaySource == local && !isComponentComplete()) {
        m_overlayConfigured = true;
        return;
    }
    m_overlaySource = local;
    m_overlayConfigured = true;
    Q_EMIT overlaySourceChanged();
    if (isComponentComplete()) {
        applyConfiguredOverlay();
    }
}

void RWallItem::setOverlayBlend(const QString &blend) {
    const QString clean = blend.isEmpty() ? QStringLiteral("screen") : blend;
    if (m_overlayBlend == clean) {
        return;
    }
    m_overlayBlend = clean;
    Q_EMIT overlayBlendChanged();
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_overlay_params(m_viewId, parseBlendMode(m_overlayBlend), static_cast<float>(m_overlayOpacity));
    }
}

void RWallItem::setOverlayOpacity(double opacity) {
    const double clamped = std::clamp(opacity, 0.0, 1.0);
    if (qFuzzyCompare(m_overlayOpacity, clamped)) {
        return;
    }
    m_overlayOpacity = clamped;
    Q_EMIT overlayOpacityChanged();
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_overlay_params(m_viewId, parseBlendMode(m_overlayBlend), static_cast<float>(m_overlayOpacity));
    }
}

void RWallItem::setOverlay(const QString &path, const QString &blend, double opacity, const QString &fitMode) {
    if (m_viewId == 0) {
        registerWithEngine();
    }
    const QByteArray localUtf8 = normalizeLocalPath(path).toUtf8();
    rwall_set_overlay(
        m_viewId,
        localUtf8.constData(),
        parseBlendMode(blend),
        static_cast<float>(std::clamp(opacity, 0.0, 1.0)),
        parseFitMode(fitMode)
    );
}

void RWallItem::clearOverlay() {
    if (m_viewId != 0) {
        rwall_clear_overlay(m_viewId);
    }
}

void RWallItem::applyConfiguredOverlay() {
    if (m_overlaySource.isEmpty()) {
        clearOverlay();
        return;
    }
    setOverlay(m_overlaySource, m_overlayBlend, m_overlayOpacity, m_fillMode);
}

void RWallItem::setPlaybackSpeed(double speed) {
    const double clamped = std::clamp(speed, 0.1, 4.0);
    if (qFuzzyCompare(m_playbackSpeed, clamped) && !isComponentComplete()) {
        m_speedConfigured = true;
        return;
    }
    m_playbackSpeed = clamped;
    m_speedConfigured = true;
    Q_EMIT playbackSpeedChanged();
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_speed(m_viewId, static_cast<float>(m_playbackSpeed));
    }
}

void RWallItem::setAudioReactive(bool enabled) {
    if (m_audioReactive == enabled && !isComponentComplete()) {
        m_audioConfigured = true;
        return;
    }
    m_audioReactive = enabled;
    m_audioConfigured = true;
    Q_EMIT audioReactiveChanged();
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_audio(m_viewId, m_audioReactive ? 1 : 0, static_cast<float>(m_audioSensitivity));
    }
}

void RWallItem::setAudioSensitivity(double sens) {
    const double clamped = std::clamp(sens, 0.1, 4.0);
    if (qFuzzyCompare(m_audioSensitivity, clamped)) {
        return;
    }
    m_audioSensitivity = clamped;
    Q_EMIT audioSensitivityChanged();
    if (isComponentComplete() && m_viewId != 0 && m_audioReactive) {
        rwall_set_audio(m_viewId, 1, static_cast<float>(m_audioSensitivity));
    }
}

void RWallItem::setAudioAlsaMode(bool enabled) {
    if (m_audioAlsaMode == enabled && !isComponentComplete()) {
        m_audioBackendConfigured = true;
        return;
    }
    m_audioAlsaMode = enabled;
    m_audioBackendConfigured = true;
    Q_EMIT audioAlsaModeChanged();
    if (isComponentComplete() && !m_isPreview) {
        const QByteArray devUtf8 = m_audioAlsaDevice.toUtf8();
        rwall_set_audio_backend(m_audioAlsaMode ? 1 : 0, devUtf8.constData());
    }
}

void RWallItem::setAudioAlsaDevice(const QString &device) {
    const QString trimmed = device.trimmed();
    if (m_audioAlsaDevice == trimmed && !isComponentComplete()) {
        m_audioBackendConfigured = true;
        return;
    }
    m_audioAlsaDevice = trimmed;
    m_audioBackendConfigured = true;
    Q_EMIT audioAlsaDeviceChanged();
    if (isComponentComplete() && !m_isPreview) {
        const QByteArray devUtf8 = m_audioAlsaDevice.toUtf8();
        rwall_set_audio_backend(m_audioAlsaMode ? 1 : 0, devUtf8.constData());
    }
}

void RWallItem::setFxAudioMask(int mask) {
    const int clean = mask & 0x13FFF;
    if (m_fxAudioMask == clean && !isComponentComplete()) {
        m_fxAudioConfigured = true;
        return;
    }
    m_fxAudioMask = clean;
    m_fxAudioConfigured = true;
    Q_EMIT fxAudioMaskChanged();
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_fx_audio(m_viewId, static_cast<uint32_t>(m_fxAudioMask), static_cast<float>(m_fxAudioStrength));
    }
    update();
}

void RWallItem::setFxAudioStrength(double strength) {
    const double clamped = std::clamp(strength, 0.0, 2.0);
    if (qFuzzyCompare(m_fxAudioStrength, clamped) && !isComponentComplete()) {
        m_fxAudioConfigured = true;
        return;
    }
    m_fxAudioStrength = clamped;
    m_fxAudioConfigured = true;
    Q_EMIT fxAudioStrengthChanged();
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_fx_audio(m_viewId, static_cast<uint32_t>(m_fxAudioMask), static_cast<float>(m_fxAudioStrength));
    }
    update();
}

void RWallItem::setEqOpacity(double opacity) {
    const double clamped = std::clamp(opacity, 0.0, 1.0);
    if (qFuzzyCompare(m_eqOpacity, clamped) && !isComponentComplete()) {
        m_vizConfigured = true;
        return;
    }
    m_eqOpacity = clamped;
    m_vizConfigured = true;
    Q_EMIT eqOpacityChanged();
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_audio_viz(
            m_viewId,
            static_cast<float>(m_eqOpacity),
            static_cast<float>(m_circleOpacity),
            m_vizApplyEffects ? 1 : 0
        );
    }
}

void RWallItem::setCircleOpacity(double opacity) {
    const double clamped = std::clamp(opacity, 0.0, 1.0);
    if (qFuzzyCompare(m_circleOpacity, clamped) && !isComponentComplete()) {
        m_vizConfigured = true;
        return;
    }
    m_circleOpacity = clamped;
    m_vizConfigured = true;
    Q_EMIT circleOpacityChanged();
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_audio_viz(
            m_viewId,
            static_cast<float>(m_eqOpacity),
            static_cast<float>(m_circleOpacity),
            m_vizApplyEffects ? 1 : 0
        );
    }
}

void RWallItem::setVizApplyEffects(bool apply) {
    if (m_vizApplyEffects == apply && !isComponentComplete()) {
        m_vizConfigured = true;
        return;
    }
    m_vizApplyEffects = apply;
    m_vizConfigured = true;
    Q_EMIT vizApplyEffectsChanged();
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_audio_viz(
            m_viewId,
            static_cast<float>(m_eqOpacity),
            static_cast<float>(m_circleOpacity),
            m_vizApplyEffects ? 1 : 0
        );
    }
}

void RWallItem::setMouseParallax(double strength) {
    const double clamped = std::clamp(strength, 0.0, 1.0);
    if (qFuzzyCompare(m_mouseParallax, clamped)) {
        return;
    }
    m_mouseParallax = clamped;
    Q_EMIT mouseParallaxChanged();
    updateMousePolling();
    update();
}

void RWallItem::setPlaylistDir(const QString &dir) {
    const QString local = normalizeLocalPath(dir);
    if (m_playlistDir == local && !isComponentComplete()) {
        m_playlistConfigured = true;
        return;
    }
    m_playlistDir = local;
    m_playlistConfigured = true;
    Q_EMIT playlistDirChanged();
    if (isComponentComplete()) {
        applyConfiguredPlaylist();
    }
}

void RWallItem::setPlaylistInterval(int sec) {
    const int clean = std::max(0, sec);
    if (m_playlistInterval == clean) {
        return;
    }
    m_playlistInterval = clean;
    Q_EMIT playlistIntervalChanged();
    if (isComponentComplete() && !m_playlistDir.isEmpty()) {
        applyConfiguredPlaylist();
    }
}

void RWallItem::setPlaylistShuffle(bool shuffle) {
    if (m_playlistShuffle == shuffle) {
        return;
    }
    m_playlistShuffle = shuffle;
    Q_EMIT playlistShuffleChanged();
    if (isComponentComplete() && !m_playlistDir.isEmpty()) {
        applyConfiguredPlaylist();
    }
}

void RWallItem::setEffects(int mask, double intensity) {
    m_effectsMask = std::max(0, mask);
    m_effectIntensity = std::clamp(intensity, 0.0, 1.0);
    m_effectsConfigured = true;
    Q_EMIT effectsMaskChanged();
    Q_EMIT effectIntensityChanged();
    if (m_viewId == 0) {
        registerWithEngine();
    }
    rwall_set_effects(m_viewId, static_cast<uint32_t>(m_effectsMask), static_cast<float>(m_effectIntensity));
    updateMousePolling();
}

void RWallItem::nextWallpaper() {
    rwall_playlist_step(1);
}

void RWallItem::prevWallpaper() {
    rwall_playlist_step(-1);
}

void RWallItem::setPausedProp(bool p) {
    setPaused(p, QStringLiteral("manual"));
}

void RWallItem::setGameModeEnabled(bool enabled) {
    if (m_gameModeEnabled == enabled) {
        return;
    }
    m_gameModeEnabled = enabled;
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_view_pause_policy(
            m_viewId,
            m_gameModeEnabled ? 1 : 0,
            m_pauseOnLockScreen ? 1 : 0,
            m_pauseOnBattery ? 1 : 0
        );
    }
    Q_EMIT gameModeEnabledChanged();
}

void RWallItem::setPauseOnLockScreen(bool enabled) {
    if (m_pauseOnLockScreen == enabled) {
        return;
    }
    m_pauseOnLockScreen = enabled;
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_view_pause_policy(
            m_viewId,
            m_gameModeEnabled ? 1 : 0,
            m_pauseOnLockScreen ? 1 : 0,
            m_pauseOnBattery ? 1 : 0
        );
    }
    Q_EMIT pauseOnLockScreenChanged();
}

void RWallItem::setPauseOnBattery(bool enabled) {
    if (m_pauseOnBattery == enabled) {
        return;
    }
    m_pauseOnBattery = enabled;
    if (isComponentComplete() && m_viewId != 0) {
        rwall_set_view_pause_policy(
            m_viewId,
            m_gameModeEnabled ? 1 : 0,
            m_pauseOnLockScreen ? 1 : 0,
            m_pauseOnBattery ? 1 : 0
        );
    }
    Q_EMIT pauseOnBatteryChanged();
}

void RWallItem::setIsPreview(bool preview) {
    if (m_isPreview == preview) {
        return;
    }
    m_isPreview = preview;
    updateMousePolling();
    Q_EMIT isPreviewChanged();
}

void RWallItem::setPaletteSyncPlasma(bool enabled) {
    if (m_paletteSyncPlasma == enabled && !isComponentComplete()) {
        m_paletteSyncConfigured = true;
        return;
    }
    m_paletteSyncPlasma = enabled;
    m_paletteSyncConfigured = true;
    Q_EMIT paletteSyncPlasmaChanged();
    if (isComponentComplete() && !m_isPreview && m_viewId != 0) {
        rwall_set_palette_sync(m_viewId, m_paletteSyncPlasma ? 1 : 0);
    }
}

uint32_t RWallItem::parseVizColorMode(const QString &name) {
    const QString s = name.toLower();
    if (s == QLatin1String("auto") || s == QLatin1String("palette") || s == QLatin1String("wallpaper")) return 1;
    if (s == QLatin1String("custom") || s == QLatin1String("hex")) return 2;
    if (s == QLatin1String("rainbow") || s == QLatin1String("rgb")) return 3;
    return 0;
}

uint32_t RWallItem::parseCircleStyle(const QString &name) {
    const QString s = name.toLower();
    if (s == QLatin1String("bars") || s == QLatin1String("radial") || s == QLatin1String("ncs")) return 1;
    if (s == QLatin1String("shockwave") || s == QLatin1String("pulse")) return 2;
    if (s == QLatin1String("dual_bars") || s == QLatin1String("dual")) return 3;
    if (s == QLatin1String("led_ring") || s == QLatin1String("led")) return 4;
    if (s == QLatin1String("dots_orbit") || s == QLatin1String("dots")) return 5;
    if (s == QLatin1String("sunburst") || s == QLatin1String("corona")) return 6;
    if (s == QLatin1String("polygon") || s == QLatin1String("hex")) return 7;
    if (s == QLatin1String("helix") || s == QLatin1String("double_helix")) return 8;
    if (s == QLatin1String("radar") || s == QLatin1String("sonar")) return 9;
    if (s == QLatin1String("eclipse") || s == QLatin1String("solar")) return 10;
    if (s == QLatin1String("needles") || s == QLatin1String("needles_ring")) return 11;
    return 0;
}

uint32_t RWallItem::parseEqStyle(const QString &name) {
    const QString s = name.toLower();
    if (s == QLatin1String("led") || s == QLatin1String("retro") || s == QLatin1String("segments")) return 1;
    if (s == QLatin1String("wave") || s == QLatin1String("smooth") || s == QLatin1String("spline")) return 2;
    if (s == QLatin1String("classic") || s == QLatin1String("old") || s == QLatin1String("wide")) return 3;
    if (s == QLatin1String("reflection") || s == QLatin1String("mirror_vert")) return 4;
    if (s == QLatin1String("dots") || s == QLatin1String("beads")) return 5;
    if (s == QLatin1String("mountain") || s == QLatin1String("peaks_fill")) return 6;
    if (s == QLatin1String("blocks") || s == QLatin1String("studio")) return 7;
    if (s == QLatin1String("cyber_grid") || s == QLatin1String("grid")) return 8;
    if (s == QLatin1String("oscilloscope") || s == QLatin1String("scope")) return 9;
    if (s == QLatin1String("flame") || s == QLatin1String("fire")) return 10;
    if (s == QLatin1String("needles") || s == QLatin1String("laser")) return 11;
    if (s == QLatin1String("horizon") || s == QLatin1String("center_line") || s == QLatin1String("midline")) return 12;
    return 0;
}

void RWallItem::applyVizStyle() {
    if (m_viewId == 0) {
        return;
    }
    const QColor c(m_vizCustomColor);
    const float r = c.isValid() ? static_cast<float>(c.redF()) : 0.35f;
    const float g = c.isValid() ? static_cast<float>(c.greenF()) : 0.85f;
    const float b = c.isValid() ? static_cast<float>(c.blueF()) : 1.0f;
    const QColor eqC(m_eqCustomColor);
    const float eqR = eqC.isValid() ? static_cast<float>(eqC.redF()) : 0.35f;
    const float eqG = eqC.isValid() ? static_cast<float>(eqC.greenF()) : 0.85f;
    const float eqB = eqC.isValid() ? static_cast<float>(eqC.blueF()) : 1.0f;
    rwall_set_viz_style(
        m_viewId,
        parseVizColorMode(m_vizColorMode),
        r,
        g,
        b,
        static_cast<float>(std::clamp(m_circleX, 0.05, 0.95)),
        static_cast<float>(std::clamp(m_circleY, 0.05, 0.95)),
        static_cast<float>(std::clamp(m_circleScale, 0.35, 2.2)),
        static_cast<float>(std::clamp(m_eqScale, 0.3, 3.0)),
        parseCircleStyle(m_circleStyle),
        parseEqStyle(m_eqStyle),
        static_cast<float>(std::clamp(m_eqOffsetY, 0.0, 200.0)),
        m_eqMirror ? 1 : 0,
        parseVizColorMode(m_eqColorMode),
        eqR,
        eqG,
        eqB
    );
}

void RWallItem::setVizColorMode(const QString &mode) {
    const QString clean = mode.isEmpty() ? QStringLiteral("white") : mode;
    if (m_vizColorMode == clean && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_vizColorMode = clean;
    m_vizStyleConfigured = true;
    Q_EMIT vizColorModeChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setVizCustomColor(const QString &hex) {
    const QString clean = hex.isEmpty() ? QStringLiteral("#59D9FF") : hex;
    if (m_vizCustomColor == clean && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_vizCustomColor = clean;
    m_vizStyleConfigured = true;
    Q_EMIT vizCustomColorChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setCircleX(double x) {
    const double clamped = std::clamp(x, 0.05, 0.95);
    if (qFuzzyCompare(m_circleX, clamped) && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_circleX = clamped;
    m_vizStyleConfigured = true;
    Q_EMIT circleXChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setCircleY(double y) {
    const double clamped = std::clamp(y, 0.05, 0.95);
    if (qFuzzyCompare(m_circleY, clamped) && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_circleY = clamped;
    m_vizStyleConfigured = true;
    Q_EMIT circleYChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setCircleScale(double scale) {
    const double clamped = std::clamp(scale, 0.35, 2.2);
    if (qFuzzyCompare(m_circleScale, clamped) && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_circleScale = clamped;
    m_vizStyleConfigured = true;
    Q_EMIT circleScaleChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setEqScale(double scale) {
    const double clamped = std::clamp(scale, 0.3, 3.0);
    if (qFuzzyCompare(m_eqScale, clamped) && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_eqScale = clamped;
    m_vizStyleConfigured = true;
    Q_EMIT eqScaleChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setCircleStyle(const QString &style) {
    const QString clean = style.isEmpty() ? QStringLiteral("wave") : style;
    if (m_circleStyle == clean && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_circleStyle = clean;
    m_vizStyleConfigured = true;
    Q_EMIT circleStyleChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setEqStyle(const QString &style) {
    const QString clean = style.isEmpty() ? QStringLiteral("bars") : style;
    if (m_eqStyle == clean && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_eqStyle = clean;
    m_vizStyleConfigured = true;
    Q_EMIT eqStyleChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setEqOffsetY(double px) {
    const double clamped = std::clamp(px, 0.0, 200.0);
    if (qFuzzyCompare(m_eqOffsetY, clamped) && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_eqOffsetY = clamped;
    m_vizStyleConfigured = true;
    Q_EMIT eqOffsetYChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setEqMirror(bool mirror) {
    if (m_eqMirror == mirror && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_eqMirror = mirror;
    m_vizStyleConfigured = true;
    Q_EMIT eqMirrorChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setEqColorMode(const QString &mode) {
    const QString clean = mode.isEmpty() ? QStringLiteral("white") : mode;
    if (m_eqColorMode == clean && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_eqColorMode = clean;
    m_vizStyleConfigured = true;
    Q_EMIT eqColorModeChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setEqCustomColor(const QString &hex) {
    const QString clean = hex.isEmpty() ? QStringLiteral("#59D9FF") : hex;
    if (m_eqCustomColor == clean && !isComponentComplete()) {
        m_vizStyleConfigured = true;
        return;
    }
    m_eqCustomColor = clean;
    m_vizStyleConfigured = true;
    Q_EMIT eqCustomColorChanged();
    if (isComponentComplete() && m_viewId != 0) {
        applyVizStyle();
    }
}

void RWallItem::setCircleSides(int sides) {
    const int clamped = std::clamp(sides, 3, 12);
    if (m_circleSides == clamped) return;
    m_circleSides = clamped;
    Q_EMIT circleSidesChanged();
    update();
}

void RWallItem::setCircleMorph(double morph) {
    const double clamped = std::clamp(morph, -1.0, 1.0);
    if (qFuzzyCompare(m_circleMorph + 2.0, clamped + 2.0)) return;
    m_circleMorph = clamped;
    Q_EMIT circleMorphChanged();
    update();
}

void RWallItem::setCircleAspect(double aspect) {
    const double clamped = std::clamp(aspect, 0.4, 2.2);
    if (qFuzzyCompare(m_circleAspect, clamped)) return;
    m_circleAspect = clamped;
    Q_EMIT circleAspectChanged();
    update();
}

void RWallItem::setCircleAngle(double deg) {
    const double clamped = std::clamp(deg, -180.0, 180.0);
    if (qFuzzyCompare(m_circleAngle + 360.0, clamped + 360.0)) return;
    m_circleAngle = clamped;
    Q_EMIT circleAngleChanged();
    update();
}

void RWallItem::setEqShapeMode(int mode) {
    const int clamped = std::clamp(mode, 0, 4);
    if (m_eqShapeMode == clamped) return;
    m_eqShapeMode = clamped;
    Q_EMIT eqShapeModeChanged();
    update();
}

void RWallItem::setEqCurve(double curve) {
    const double clamped = std::clamp(curve, -1.0, 1.0);
    if (qFuzzyCompare(m_eqCurve + 2.0, clamped + 2.0)) return;
    m_eqCurve = clamped;
    Q_EMIT eqCurveChanged();
    update();
}

void RWallItem::setEqTilt(double deg) {
    const double clamped = std::clamp(deg, -45.0, 45.0);
    if (qFuzzyCompare(m_eqTilt + 90.0, clamped + 90.0)) return;
    m_eqTilt = clamped;
    Q_EMIT eqTiltChanged();
    update();
}

void RWallItem::setEqWidth(double w) {
    const double clamped = std::clamp(w, 0.25, 1.0);
    if (qFuzzyCompare(m_eqWidth, clamped)) return;
    m_eqWidth = clamped;
    Q_EMIT eqWidthChanged();
    update();
}

void RWallItem::setEqOffsetX(double x) {
    const double clamped = std::clamp(x, -0.45, 0.45);
    if (qFuzzyCompare(m_eqOffsetX + 1.0, clamped + 1.0)) return;
    m_eqOffsetX = clamped;
    Q_EMIT eqOffsetXChanged();
    update();
}

void RWallItem::setMprisArtColor(bool enabled) {
    if (m_mprisArtColor == enabled) {
        return;
    }
    m_mprisArtColor = enabled;
    Q_EMIT mprisArtColorChanged();
    Q_EMIT accentColorChanged();
    update();
}

void RWallItem::setMprisPalette(const QColor &primary, const QColor &secondary) {
    if (!primary.isValid()) {
        return;
    }
    m_mprisAccent1 = primary;
    m_mprisAccent2 = secondary.isValid() ? secondary : primary.lighter(120);
    m_hasMprisPalette = true;
    if (m_mprisArtColor) {
        Q_EMIT accentColorChanged();
        update();
    }
}

void RWallItem::clearMprisPalette() {
    if (!m_hasMprisPalette) {
        return;
    }
    m_hasMprisPalette = false;
    if (m_mprisArtColor) {
        Q_EMIT accentColorChanged();
        update();
    }
}

QColor RWallItem::accentColor() const {
    if (m_mprisArtColor && m_hasMprisPalette && MprisWatcher::instance()->isPlaying()) {
        return m_mprisAccent1;
    }
    return m_accentColor;
}

QColor RWallItem::accentColor2() const {
    if (m_mprisArtColor && m_hasMprisPalette && MprisWatcher::instance()->isPlaying()) {
        return m_mprisAccent2;
    }
    return m_accentColor2;
}

void RWallItem::setCustomShader(const QString &path) {
    const QString local = normalizeLocalPath(path).trimmed();
    if (m_customShader == local) {
        return;
    }
    m_customShader = local;
    Q_EMIT customShaderChanged();
    resolveCustomShader(false);
}

void RWallItem::setCustomShaderParamsJson(const QString &json) {
    if (m_customShaderParamsJson == json) {
        return;
    }
    m_customShaderParamsJson = json;
    parseCustomShaderParamsJson();
    Q_EMIT customShaderParamsJsonChanged();
    update();
}

void RWallItem::parseCustomShaderParamsJson() {
    if (m_customShaderParamsJson.trimmed().isEmpty()) {
        return;
    }
    const QJsonDocument doc = QJsonDocument::fromJson(m_customShaderParamsJson.toUtf8());
    if (!doc.isArray()) {
        return;
    }
    const QJsonArray arr = doc.array();
    for (int i = 0; i < 4 && i < arr.size(); ++i) {
        if (arr[i].isDouble()) {
            m_userParams[i] = static_cast<float>(arr[i].toDouble());
        }
    }
}

void RWallItem::reloadCustomShader() {
    resolveCustomShader(true);
}

void RWallItem::resolveCustomShader(bool forceRebuild) {
    const uint64_t gen = ++m_customShaderGen;
    auto setErr = [this](const QString &err) {
        if (m_customShaderError != err) {
            m_customShaderError = err;
            Q_EMIT customShaderErrorChanged();
        }
    };

    if (m_customShader.isEmpty()) {
        setErr(QString());
        if (!m_resolvedCustomQsb.isEmpty()) {
            m_resolvedCustomQsb.clear();
            update();
        }
        return;
    }

    const QFileInfo fi(m_customShader);
    if (!fi.exists() || !fi.isFile()) {
        setErr(QStringLiteral("Файл шейдера не знайдено: ") + m_customShader);
        if (!m_resolvedCustomQsb.isEmpty()) {
            m_resolvedCustomQsb.clear();
            update();
        }
        return;
    }

    if (m_customShader.endsWith(QStringLiteral(".qsb"), Qt::CaseInsensitive)) {
        setErr(QString());
        m_resolvedCustomQsb = fi.absoluteFilePath();
        update();
        return;
    }

    QString qsbBin = QStandardPaths::findExecutable(QStringLiteral("qsb"));
    if (qsbBin.isEmpty() && QFileInfo::exists(QStringLiteral("/usr/lib/qt6/bin/qsb"))) {
        qsbBin = QStringLiteral("/usr/lib/qt6/bin/qsb");
    }
    if (qsbBin.isEmpty()) {
        setErr(QStringLiteral("Не знайдено утиліту Qt6 `qsb` (пакет qt6-shadertools)"));
        m_resolvedCustomQsb.clear();
        update();
        return;
    }

    QFile f(fi.absoluteFilePath());
    if (!f.open(QIODevice::ReadOnly)) {
        setErr(QStringLiteral("Не вдалося прочитати файл шейдера"));
        return;
    }
    const QByteArray rawSrc = f.readAll();
    const QString srcText = QString::fromUtf8(rawSrc);

    // Detect simple ShaderToy-style RWall script (`vec3 rwallMain(vec2 uv, vec3 bg)` without `#version`)
    // and wrap it cleanly with the full 832-byte UBO, live wallpaper sampler, 16-band FFT & @param macros!
    QByteArray compileSource = rawSrc;
    const bool isSimpleScript = !srcText.contains(QStringLiteral("#version"))
        && srcText.contains(QStringLiteral("rwallMain"));

    if (isSimpleScript) {
        if (m_customShaderParamsJson.trimmed().isEmpty()) {
            for (float &v : m_userParams) {
                v = 1.0f;
            }
        }
        static const char *const kSwizzles[4] = {"x", "y", "z", "w"};
        QString paramDefines;
        int paramIdx = 0;
        const QStringList lines = srcText.split(QLatin1Char('\n'));
        for (const QString &line : lines) {
            const QString t = line.trimmed();
            if (!t.startsWith(QLatin1String("//")) || !t.contains(QLatin1String("@param"))) {
                continue;
            }
            const int at = t.indexOf(QLatin1String("@param"));
            const QStringList parts = t.mid(at + 6).trimmed().split(QLatin1Char(' '), Qt::SkipEmptyParts);
            if (parts.size() >= 4 && paramIdx < 4) {
                QString key;
                for (QChar ch : parts[0]) {
                    if (ch.isLetterOrNumber() || ch == QLatin1Char('_')) key.append(ch);
                }
                if (!key.isEmpty()) {
                    if (m_customShaderParamsJson.trimmed().isEmpty()) {
                        bool okDef = false;
                        const float defVal = parts[3].toFloat(&okDef);
                        if (okDef) {
                            m_userParams[paramIdx] = defVal;
                        }
                    }
                    paramDefines += QStringLiteral("#define p_%1 ubuf.userParams.%2\n")
                        .arg(key, QLatin1String(kSwizzles[paramIdx]));
                    ++paramIdx;
                }
            }
        }

        const QString wrapperHeader = QStringLiteral(R"GLSL(#version 440
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 params0;
    vec4 sizes0;
    vec4 sizes1;
    vec4 flags;
    vec4 fx;
    vec4 audio0;
    vec4 audio1;
    vec4 audio2;
    vec4 audio3;
    vec4 peaks0;
    vec4 peaks1;
    vec4 peaks2;
    vec4 peaks3;
    vec4 mouse;
    vec4 ovParams;
    vec4 ovSizes;
    vec4 viz;
    vec4 pal0;
    vec4 pal1;
    vec4 pal2;
    vec4 pal3;
    vec4 eqParams;
    vec4 eqColor;
    vec4 weather;
    vec4 fxP[15];
    vec4 vizTune0;
    vec4 vizTune1;
    vec4 fxAudio;
    vec4 gfx0;
    vec4 gfx1;
    vec4 blurCfg;
    vec4 vigCfg;
    vec4 vigColor;
    vec4 userParams;
    vec4 circleShape;
    vec4 eqShape0;
    vec4 eqShape1;
} ubuf;

layout(binding = 1) uniform sampler2D texCurr0;
layout(binding = 2) uniform sampler2D texPrev0;
layout(binding = 3) uniform sampler2D texCurrU;
layout(binding = 4) uniform sampler2D texCurrV;
layout(binding = 5) uniform sampler2D texPrevU;
layout(binding = 6) uniform sampler2D texPrevV;
layout(binding = 7) uniform sampler2D texOv0;
layout(binding = 8) uniform sampler2D texOvU;
layout(binding = 9) uniform sampler2D texOvV;

#define iTime          (ubuf.fx.z)
#define iResolution    (max(ubuf.sizes0.xy, vec2(1.0)))
#define iAspect        (iResolution.x / iResolution.y)
#define iMouse         (ubuf.mouse.xy)
#define iMouseVel      (ubuf.mouse.z)
#define iIntensity     (clamp(ubuf.fx.y, 0.0, 1.0))
#define iAudioPresence (clamp(ubuf.fx.w, 0.0, 1.0))
#define iBass          ((ubuf.audio0.x * 0.30 + ubuf.audio0.y * 0.35 + ubuf.audio0.z * 0.25 + ubuf.audio0.w * 0.10) * iAudioPresence)
#define iMid           ((ubuf.audio1.x + ubuf.audio1.y + ubuf.audio1.z + ubuf.audio1.w + ubuf.audio2.x + ubuf.audio2.y) * 0.1667 * iAudioPresence)
#define iHigh          ((ubuf.audio2.z + ubuf.audio2.w + ubuf.audio3.x + ubuf.audio3.y + ubuf.audio3.z + ubuf.audio3.w) * 0.1667 * iAudioPresence)
#define iKick          (clamp(ubuf.fxAudio.z, 0.0, 1.5))
#define iHighPulse     (clamp(ubuf.fxAudio.w, 0.0, 1.5))
#define iAccent1       (ubuf.pal0.rgb)
#define iAccent2       (ubuf.pal1.rgb)
#define iParam0        (ubuf.userParams.x)
#define iParam1        (ubuf.userParams.y)
#define iParam2        (ubuf.userParams.z)
#define iParam3        (ubuf.userParams.w)
)GLSL") + paramDefines + QStringLiteral(R"GLSL(
float rwallHash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec3 rwallHue(float h) {
    vec3 k = fract(vec3(h) + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0));
    return clamp(abs(k * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

float _rwSample16(vec4 v0, vec4 v1, vec4 v2, vec4 v3, float pos01) {
    float idx = clamp(pos01, 0.0, 1.0) * 15.0;
    float i0 = floor(idx);
    float f = fract(idx);
    float s = f * f * (3.0 - 2.0 * f);
    if (i0 < 7.5) {
        if (i0 < 3.5) {
            if (i0 < 1.5) return (i0 < 0.5) ? mix(v0.x, v0.y, s) : mix(v0.y, v0.z, s);
            return (i0 < 2.5) ? mix(v0.z, v0.w, s) : mix(v0.w, v1.x, s);
        }
        if (i0 < 5.5) return (i0 < 4.5) ? mix(v1.x, v1.y, s) : mix(v1.y, v1.z, s);
        return (i0 < 6.5) ? mix(v1.z, v1.w, s) : mix(v1.w, v2.x, s);
    }
    if (i0 < 11.5) {
        if (i0 < 9.5) return (i0 < 8.5) ? mix(v2.x, v2.y, s) : mix(v2.y, v2.z, s);
        return (i0 < 10.5) ? mix(v2.z, v2.w, s) : mix(v2.w, v3.x, s);
    }
    if (i0 < 13.5) return (i0 < 12.5) ? mix(v3.x, v3.y, s) : mix(v3.y, v3.z, s);
    return mix(v3.z, v3.w, s);
}

float rwallBand(float x01) {
    return _rwSample16(ubuf.audio0, ubuf.audio1, ubuf.audio2, ubuf.audio3, x01) * iAudioPresence;
}

float rwallPeak(float x01) {
    return _rwSample16(ubuf.peaks0, ubuf.peaks1, ubuf.peaks2, ubuf.peaks3, x01) * iAudioPresence;
}

vec3 _rwYuvToRgb(float yRaw, float uRaw, float vRaw, float colorFlags) {
    float fullRange = mod(colorFlags, 2.0);
    float bt601 = mod(floor(colorFlags / 2.0), 2.0);
    float y = (fullRange > 0.5) ? yRaw : (yRaw - 0.0627451) * 1.1643836;
    float u = (fullRange > 0.5) ? (uRaw - 0.5) : (uRaw - 0.5019608) * 1.1383929;
    float v = (fullRange > 0.5) ? (vRaw - 0.5) : (vRaw - 0.5019608) * 1.1383929;
    vec3 rgb = (bt601 > 0.5)
        ? vec3(y + 1.402 * v, y - 0.344136 * u - 0.714136 * v, y + 1.772 * u)
        : vec3(y + 1.5748 * v, y - 0.187324 * u - 0.468124 * v, y + 1.8556 * u);
    return clamp(rgb, 0.0, 1.0);
}

vec3 rwallBg(vec2 uv) {
    vec2 dst = iResolution;
    vec2 src = max(ubuf.sizes0.zw, vec2(1.0));
    float fitMode = ubuf.sizes1.z;
    float dstA = dst.x / dst.y;
    float srcA = src.x / src.y;
    vec2 fuv = uv;
    if (fitMode < 0.5) {
        vec2 sc = srcA > dstA ? vec2(dstA / srcA, 1.0) : vec2(1.0, srcA / dstA);
        fuv = (uv - 0.5) * sc + 0.5;
    } else if (fitMode < 1.5) {
        vec2 sc = srcA > dstA ? vec2(1.0, srcA / dstA) : vec2(dstA / srcA, 1.0);
        fuv = (uv - 0.5) * sc + 0.5;
    } else if (fitMode > 2.5) {
        fuv = (uv - 0.5) * (dst / src) + 0.5;
    }
    if (fuv.x < 0.0 || fuv.x > 1.0 || fuv.y < 0.0 || fuv.y > 1.0) {
        return vec3(0.05, 0.05, 0.07);
    }
    float fmt = ubuf.flags.y;
    float cFlags = mod(ubuf.flags.w, 16.0);
    if (fmt > 1.5) {
        float y = texture(texCurr0, fuv).r;
        vec2 uvc = texture(texCurrU, fuv).rg;
        return _rwYuvToRgb(y, uvc.x, uvc.y, cFlags);
    }
    if (fmt > 0.5) {
        return _rwYuvToRgb(texture(texCurr0, fuv).r, texture(texCurrU, fuv).r, texture(texCurrV, fuv).r, cFlags);
    }
    return texture(texCurr0, fuv).rgb;
}

)GLSL");

        const QString wrapperFooter = QStringLiteral(R"GLSL(

void main() {
    float opacity = ubuf.params0.x;
    vec3 bg = rwallBg(vTexCoord);
    vec3 outRgb = clamp(rwallMain(vTexCoord, bg), 0.0, 1.0);
    fragColor = vec4(outRgb * opacity, opacity);
}
)GLSL");

        compileSource = (wrapperHeader + srcText + wrapperFooter).toUtf8();
    }

    const QByteArray hashInput =
        QStringLiteral("rwall-glsl-v2-ubo%1:").arg(sizeof(WallpaperUbo)).toLatin1() + compileSource;
    const QByteArray hash = QCryptographicHash::hash(hashInput, QCryptographicHash::Sha1).toHex().left(16);
    const QString cacheDir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/rwall-shaders");
    QDir().mkpath(cacheDir);
    const QString outQsb = cacheDir + QStringLiteral("/") + QString::fromLatin1(hash) + QStringLiteral(".qsb");
    if (!forceRebuild && QFileInfo::exists(outQsb)) {
        setErr(QString());
        m_resolvedCustomQsb = outQsb;
        update();
        return;
    }

    QString inputFragPath = fi.absoluteFilePath();
    if (isSimpleScript) {
        inputFragPath = cacheDir + QStringLiteral("/") + QString::fromLatin1(hash) + QStringLiteral(".frag");
        QFile wf(inputFragPath);
        if (wf.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            wf.write(compileSource);
            wf.close();
        }
    }

    auto token = m_token;
    auto *proc = new QProcess(this);
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
        [token, gen, outQsb, proc](int exitCode, QProcess::ExitStatus status) {
            if (token->alive.load(std::memory_order_acquire)
                && token->item
                && token->item->m_customShaderGen == gen) {
                if (status == QProcess::NormalExit && exitCode == 0 && QFileInfo::exists(outQsb)) {
                    if (!token->item->m_customShaderError.isEmpty()) {
                        token->item->m_customShaderError.clear();
                        Q_EMIT token->item->customShaderErrorChanged();
                    }
                    token->item->m_resolvedCustomQsb = outQsb;
                    token->item->update();
                } else {
                    const QString errOut = QString::fromUtf8(proc->readAllStandardError()).trimmed();
                    token->item->m_customShaderError = errOut.isEmpty()
                        ? QStringLiteral("Помилка компіляції GLSL шейдера (код %1)").arg(exitCode)
                        : errOut.left(420);
                    Q_EMIT token->item->customShaderErrorChanged();
                }
            }
            proc->deleteLater();
        }
    );
    proc->start(qsbBin, {
        QStringLiteral("--glsl"),
        QStringLiteral("100 es,120,150,300 es,330,410"),
        QStringLiteral("-o"),
        outQsb,
        inputFragPath
    });
}

bool RWallItem::mprisPlaying() const { return MprisWatcher::instance()->isPlaying(); }
QString RWallItem::mprisTitle() const { return MprisWatcher::instance()->title(); }
QString RWallItem::mprisArtist() const { return MprisWatcher::instance()->artist(); }
QString RWallItem::mprisArtUrl() const { return MprisWatcher::instance()->artUrl(); }

void RWallItem::applyConfiguredSource() {
    if (m_source.isEmpty()) {
        return;
    }
    setWallpaper(m_source, m_transition, m_transitionDuration, m_transitionAngle, m_fillMode);
}

void RWallItem::applyConfiguredPlaylist() {
    if (m_viewId == 0 || m_isPreview) {
        return;
    }
    if (m_playlistDir.isEmpty()) {
        rwall_set_playlist(m_viewId, nullptr, 0, 0, 1, 0.7f, 30.0f, 0);
        return;
    }
    const QByteArray dirUtf8 = m_playlistDir.toUtf8();
    rwall_set_playlist(
        m_viewId,
        dirUtf8.constData(),
        static_cast<uint64_t>(std::max(0, m_playlistInterval)),
        m_playlistShuffle ? 1 : 0,
        parseTransition(m_transition),
        static_cast<float>(m_transitionDuration),
        static_cast<float>(m_transitionAngle),
        parseFitMode(m_fillMode)
    );
}

void RWallItem::setWallpaper(
    const QString &path,
    const QString &transition,
    double durationSec,
    double angleDeg,
    const QString &fitMode
) {
    if (m_viewId == 0) {
        registerWithEngine();
    }
    const QByteArray localUtf8 = normalizeLocalPath(path).toUtf8();
    rwall_set_wallpaper_ex(
        m_viewId,
        localUtf8.constData(),
        parseTransition(transition),
        static_cast<float>(durationSec),
        static_cast<float>(angleDeg),
        parseFitMode(fitMode),
        m_isPreview ? 0 : 1
    );
}

void RWallItem::setPaused(bool paused, const QString &reason) {
    const QByteArray reasonUtf8 = reason.toUtf8();
    rwall_set_paused(paused ? 1 : 0, reasonUtf8.constData());
    const bool actuallyPaused = rwall_is_paused(m_viewId) != 0;
    if (m_paused != actuallyPaused) {
        m_paused = actuallyPaused;
        Q_EMIT pausedChanged();
    }
    updateMousePolling();
}

uint32_t RWallItem::parseTransition(const QString &name) {
    const QString s = name.toLower();
    if (s == QLatin1String("none") || s == QLatin1String("simple")) return 0;
    if (s == QLatin1String("fade")) return 1;
    if (s == QLatin1String("wipe")) return 2;
    if (s == QLatin1String("grow") || s == QLatin1String("outer")) return 3;
    if (s == QLatin1String("wave")) return 4;
    if (s == QLatin1String("pixelate") || s == QLatin1String("pixel")) return 5;
    return 1;
}

uint32_t RWallItem::parseFitMode(const QString &name) {
    const QString s = name.toLower();
    if (s == QLatin1String("cover") || s == QLatin1String("fill") || s == QLatin1String("crop")) return 0;
    if (s == QLatin1String("contain") || s == QLatin1String("fit")) return 1;
    if (s == QLatin1String("stretch")) return 2;
    if (s == QLatin1String("center") || s == QLatin1String("no")) return 3;
    return 0;
}

uint32_t RWallItem::parseBlendMode(const QString &name) {
    const QString s = name.toLower();
    if (s == QLatin1String("screen")) return 0;
    if (s == QLatin1String("add") || s == QLatin1String("glow")) return 1;
    if (s == QLatin1String("alpha") || s == QLatin1String("normal")) return 2;
    if (s == QLatin1String("multiply") || s == QLatin1String("mult")) return 3;
    if (s == QLatin1String("overlay")) return 4;
    return 0;
}

QSGNode *RWallItem::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *) {
    if (!window()) {
        return oldNode;
    }

    auto *node = static_cast<RWallNode *>(oldNode);
    if (!node) {
        node = new RWallNode(window());
    }

    const QRectF rect = boundingRect();
    node->updateGeometry(rect);

    auto *mat = node->materialPtr();
    if (mat->customFragQsb != m_resolvedCustomQsb) {
        // Recreate node when fragment shader QSB changes so Qt Quick binds the new QSGMaterialShader cleanly.
        delete node;
        node = new RWallNode(window());
        mat = node->materialPtr();
        mat->customFragQsb = m_resolvedCustomQsb;
        node->updateGeometry(rect);
    }
    const qreal dpr = window()->effectiveDevicePixelRatio();
    mat->dstW = std::max(1.0f, static_cast<float>(rect.width() * dpr));
    mat->dstH = std::max(1.0f, static_cast<float>(rect.height() * dpr));

    mat->mouseX = static_cast<float>(m_mouseSmooth.x());
    mat->mouseY = static_cast<float>(m_mouseSmooth.y());
    mat->mouseVel = m_mouseVel;
    mat->mouseParallax = static_cast<float>(m_mouseParallax);
    const uint32_t rotSteps = static_cast<uint32_t>((m_mediaRotation / 90) & 3);
    mat->transformFlags = (m_flipHorizontal ? 1u : 0u)
        | (m_flipVertical ? 2u : 0u)
        | (rotSteps << 2);
    mat->nightDim = static_cast<float>(m_nightDim);
    mat->weatherMode = static_cast<float>(parseWeatherEffect(m_weatherEffect));
    mat->weatherIntensity = static_cast<float>(m_weatherIntensity);
    mat->weatherOpacity = static_cast<float>(m_weatherOpacity);
    mat->weatherWindNorm = static_cast<float>(std::clamp(m_weatherWind / 45.0, 0.0, 1.4));
    mat->weatherIsDay = m_weatherIsDay ? 1.0f : 0.0f;
    std::memcpy(mat->fxP, m_fxParams, sizeof(mat->fxP));
    mat->vizTune0[0] = static_cast<float>(m_circleAmp);
    mat->vizTune0[1] = static_cast<float>(m_circleRotSpeed);
    mat->vizTune0[2] = static_cast<float>(m_circleThickness);
    mat->vizTune0[3] = static_cast<float>(m_circleGlow);
    mat->vizTune1[0] = static_cast<float>(m_eqDensity);
    mat->vizTune1[1] = static_cast<float>(m_eqBarWidth);
    mat->vizTune1[2] = static_cast<float>(m_eqGlow);
    mat->vizTune1[3] = m_eqShowPeaks ? 1.0f : 0.0f;
    mat->gfx0[0] = static_cast<float>(m_antiAliasing);
    mat->gfx0[1] = static_cast<float>(m_postProcessing);
    mat->gfx0[2] = static_cast<float>(m_lightingMode);
    mat->gfx0[3] = static_cast<float>(m_reflectionMode);
    mat->gfx1[0] = static_cast<float>(m_graphicsStrength);
    mat->gfx1[1] = 0.0f;
    mat->gfx1[2] = 0.0f;
    mat->gfx1[3] = 0.0f;
    mat->blurCfg[0] = static_cast<float>(m_blurMode);
    mat->blurCfg[1] = static_cast<float>(m_blurStrength);
    mat->blurCfg[2] = static_cast<float>(m_blurRadius);
    mat->blurCfg[3] = 0.0f;
    mat->vigCfg[0] = m_vignetteEnabled ? 1.0f : 0.0f;
    mat->vigCfg[1] = static_cast<float>(m_vignetteStrength);
    mat->vigCfg[2] = static_cast<float>(m_vignetteRadius);
    mat->vigCfg[3] = static_cast<float>(m_vignetteSoftness);
    const QColor vc = QColor::isValidColorName(m_vignetteColor) ? QColor(m_vignetteColor) : QColor(0, 0, 0);
    mat->vigColor[0] = static_cast<float>(vc.redF());
    mat->vigColor[1] = static_cast<float>(vc.greenF());
    mat->vigColor[2] = static_cast<float>(vc.blueF());
    mat->vigColor[3] = static_cast<float>(m_vignetteMode);
    std::memcpy(mat->userParams, m_userParams, sizeof(mat->userParams));
    constexpr float kDegToRad = 3.14159265f / 180.0f;
    mat->circleShape[0] = static_cast<float>(m_circleSides);
    mat->circleShape[1] = static_cast<float>(m_circleMorph);
    mat->circleShape[2] = static_cast<float>(m_circleAspect);
    mat->circleShape[3] = static_cast<float>(m_circleAngle) * kDegToRad;
    mat->eqShape0[0] = static_cast<float>(m_eqShapeMode);
    mat->eqShape0[1] = static_cast<float>(m_eqCurve);
    mat->eqShape0[2] = static_cast<float>(m_eqTilt) * kDegToRad;
    mat->eqShape0[3] = static_cast<float>(m_eqWidth);
    mat->eqShape1[0] = static_cast<float>(m_eqOffsetX);
    mat->eqShape1[1] = 0.0f;
    mat->eqShape1[2] = 0.0f;
    mat->eqShape1[3] = 0.0f;

    RWallRenderState state{};
    if (m_viewId != 0 && rwall_acquire_frame(m_viewId, &state) != 0) {
        auto frameGuard = std::make_shared<RustFrameGuard>(state.handle);
        const bool isPaused = state.paused != 0;

        // Keep QML `paused` property synced with Rust-side pause reasons
        // (GameMode, LockScreen, Battery, CLI `rwall pause`) so ALL QML animations
        // (vinyl spin, widget effects, timers) drop cleanly to 0% GPU while paused!
        if (isPaused != m_paused) {
            auto token = m_token;
            if (QCoreApplication *app = QCoreApplication::instance()) {
                QMetaObject::invokeMethod(
                    app,
                    [token, isPaused]() {
                        if (token->alive.load(std::memory_order_acquire) && token->item) {
                            if (token->item->m_paused != isPaused) {
                                token->item->m_paused = isPaused;
                                if (isPaused) {
                                    token->item->m_fxRepaintTimer.stop();
                                }
                                token->item->updateMousePolling();
                                Q_EMIT token->item->pausedChanged();
                            }
                        }
                    },
                    Qt::QueuedConnection
                );
            }
        }

        if (state.generation != node->uploadedGen && state.data != nullptr && state.width > 0 && state.height > 0) {
            const bool isNewMedia = (state.media_id != node->uploadedMediaId);
            if (isNewMedia) {
                if (node->currTex.valid() && state.transition_type != 0 && state.transition_duration_sec > 0.001f) {
                    node->prevTex = std::move(node->currTex);
                    node->currTex.reset();
                    mat->prevW = mat->currW;
                    mat->prevH = mat->currH;
                    mat->prevFit = mat->currFit;
                    mat->hasPrev = true;
                    mat->transitionType = static_cast<float>(state.transition_type);
                    mat->angleRad = state.transition_angle_rad;
                    node->transitionDuration = state.transition_duration_sec;
                    node->transitionElapsedPaused = 0.0f;
                    node->transitionTimer.restart();
                    node->transitioning = true;
                } else {
                    node->prevTex.reset();
                    mat->hasPrev = false;
                    mat->progress = 1.0f;
                    node->transitioning = false;
                }
                node->uploadedMediaId = state.media_id;
            }

            if (node->currTex.updateInPlace(
                    state.data, state.width, state.height, state.format, state.color_flags, false, frameGuard)) {
                node->syncMaterialTextures();
                mat->currW = static_cast<float>(state.width);
                mat->currH = static_cast<float>(state.height);
                mat->currFit = static_cast<float>(state.fit_mode);
                node->uploadedGen = state.generation;
            }
        } else {
            mat->currFit = static_cast<float>(state.fit_mode);
        }

        mat->effectMask = static_cast<float>(state.effect_mask);
        mat->effectIntensity = state.effect_intensity;
        const bool audioActive = (state.audio_enabled != 0) && !isPaused;
        mat->audioPresence = audioActive ? state.audio_presence : 0.0f;
        for (int i = 0; i < 16; ++i) {
            mat->audioBands[i] = audioActive ? state.audio_bands[i] : 0.0f;
            mat->audioPeaks[i] = audioActive ? state.audio_peaks[i] : 0.0f;
        }
        mat->eqOpacity = state.eq_opacity;
        mat->circleOpacity = state.circle_opacity;
        mat->vizApplyFx = state.viz_apply_effects ? 1.0f : 0.0f;
        mat->vizColorMode = static_cast<float>(state.viz_color_mode);
        const bool useMprisArtPal = m_mprisArtColor && m_hasMprisPalette && MprisWatcher::instance()->isPlaying();
        if (useMprisArtPal) {
            mat->accent1[0] = static_cast<float>(m_mprisAccent1.redF());
            mat->accent1[1] = static_cast<float>(m_mprisAccent1.greenF());
            mat->accent1[2] = static_cast<float>(m_mprisAccent1.blueF());
            mat->accent2[0] = static_cast<float>(m_mprisAccent2.redF());
            mat->accent2[1] = static_cast<float>(m_mprisAccent2.greenF());
            mat->accent2[2] = static_cast<float>(m_mprisAccent2.blueF());
        } else {
            for (int i = 0; i < 3; ++i) {
                mat->accent1[i] = state.accent1[i];
                mat->accent2[i] = state.accent2[i];
            }
        }
        for (int i = 0; i < 3; ++i) {
            mat->customColor[i] = state.viz_custom_color[i];
        }
        mat->circleX = state.circle_x;
        mat->circleY = state.circle_y;
        mat->circleScale = state.circle_scale;
        mat->eqScale = state.eq_scale;
        mat->circleStyle = static_cast<float>(state.circle_style);
        mat->eqStyle = static_cast<float>(state.eq_style);
        mat->eqOffsetY = state.eq_offset_y * static_cast<float>(dpr);
        mat->eqMirror = state.eq_mirror ? 1.0f : 0.0f;
        mat->eqColorMode = static_cast<float>(state.eq_color_mode);
        for (int i = 0; i < 3; ++i) {
            mat->eqCustomColor[i] = state.eq_custom_color[i];
        }

        // Live bass energy + snappy kick/hihat transient detector (for Circle shockwave, GPU FX & widgets)
        const float liveBass = (mat->audioBands[0] * 0.30f + mat->audioBands[1] * 0.35f + mat->audioBands[2] * 0.25f + mat->audioBands[3] * 0.10f) * mat->audioPresence;
        const float liveKick = (mat->audioBands[0] * 0.35f + mat->audioBands[1] * 0.45f + mat->audioBands[2] * 0.20f) * mat->audioPresence;
        const float liveHigh = (mat->audioBands[11] + mat->audioBands[12] + mat->audioBands[13] + mat->audioBands[14] + mat->audioBands[15]) * 0.20f * mat->audioPresence;

        float dtSec = 0.033f;
        if (node->audioDtStarted) {
            dtSec = std::clamp(static_cast<float>(node->audioDtTimer.restart()) / 1000.0f, 0.004f, 0.12f);
        } else {
            node->audioDtTimer.start();
            node->audioDtStarted = true;
        }

        const bool wantRippleShock = (state.effect_mask & (1u << 13)) != 0u
            && (state.fx_audio_mask & (1u << 13)) != 0u
            && state.fx_audio_strength > 0.01f;
        const bool wantShock = (state.circle_style == 2) || wantRippleShock;

        if (audioActive && mat->audioPresence > 0.02f) {
            const float delta = liveBass - node->bassAvg;
            node->bassAvg = node->bassAvg * 0.87f + liveBass * 0.13f;

            const float kDelta = std::max(0.0f, liveKick - node->kickAvg * 1.05f);
            node->kickAvg = node->kickAvg * 0.86f + liveKick * 0.14f;
            node->kickEnv *= std::exp(-dtSec * 6.8f);
            if (kDelta > 0.035f) {
                const float hit = std::clamp(kDelta * 3.8f + liveKick * 0.50f, 0.0f, 1.45f);
                if (hit > node->kickEnv) {
                    node->kickEnv = hit;
                }
            }

            const float hDelta = std::max(0.0f, liveHigh - node->highAvg * 1.07f);
            node->highAvg = node->highAvg * 0.86f + liveHigh * 0.14f;
            node->highEnv *= std::exp(-dtSec * 8.5f);
            if (hDelta > 0.035f) {
                const float hit = std::clamp(hDelta * 3.4f + liveHigh * 0.45f, 0.0f, 1.35f);
                if (hit > node->highEnv) {
                    node->highEnv = hit;
                }
            }

            const bool cooldownReady = !node->shockCooldownStarted || node->shockCooldown.elapsed() >= 220;
            if (wantShock && liveBass > 0.25f && delta > 0.075f && cooldownReady) {
                node->shockActive = true;
                node->shockTimer.restart();
                node->shockCooldown.restart();
                node->shockCooldownStarted = true;
            }
        } else {
            node->bassAvg = 0.0f;
            node->kickAvg = 0.0f;
            node->kickEnv = 0.0f;
            node->highAvg = 0.0f;
            node->highEnv = 0.0f;
            node->shockActive = false;
        }

        const float kickPulse = std::clamp(node->kickEnv + liveKick * 0.35f, 0.0f, 1.5f);
        const float highPulse = std::clamp(node->highEnv + liveHigh * 0.30f, 0.0f, 1.5f);
        mat->fxAudio[0] = static_cast<float>(state.fx_audio_mask & 0x13FFFu);
        mat->fxAudio[1] = std::clamp(state.fx_audio_strength, 0.0f, 2.0f);
        mat->fxAudio[2] = kickPulse;
        mat->fxAudio[3] = highPulse;

        if (node->shockActive) {
            const float sp = static_cast<float>(node->shockTimer.elapsed()) / 620.0f;
            if (sp >= 1.0f) {
                node->shockActive = false;
                mat->shockPhase = 0.0f;
            } else {
                mat->shockPhase = std::max(0.001f, sp);
            }
        } else {
            mat->shockPhase = 0.0f;
        }

        const bool bassChanged = std::abs(static_cast<double>(liveBass) - m_audioBass) > 0.015
            || (liveBass < 0.002f && m_audioBass > 0.0);
        const bool kickChanged = std::abs(static_cast<double>(kickPulse) - m_audioKick) > 0.015
            || (kickPulse < 0.002f && m_audioKick > 0.0);
        if (bassChanged || kickChanged) {
            const double nextBass = liveBass < 0.002f ? 0.0 : static_cast<double>(liveBass);
            const double nextKick = kickPulse < 0.002f ? 0.0 : static_cast<double>(kickPulse);
            QVariantList bandsCopy;
            bandsCopy.reserve(16);
            for (int i = 0; i < 16; ++i) {
                bandsCopy.append(static_cast<double>(mat->audioBands[i] * mat->audioPresence));
            }
            auto token = m_token;
            if (QCoreApplication *app = QCoreApplication::instance()) {
                QMetaObject::invokeMethod(
                    app,
                    [token, nextBass, nextKick, bassChanged, kickChanged, bandsCopy]() {
                        if (token->alive.load(std::memory_order_acquire) && token->item) {
                            if (bassChanged) {
                                token->item->m_audioBass = nextBass;
                                Q_EMIT token->item->audioBassChanged();
                            }
                            if (kickChanged) {
                                token->item->m_audioKick = nextKick;
                                Q_EMIT token->item->audioKickChanged();
                            }
                            token->item->m_audioBandsQml = bandsCopy;
                            Q_EMIT token->item->audioBandsChanged();
                        }
                    },
                    Qt::QueuedConnection
                );
            }
        }

        const QColor newAcc1 = QColor::fromRgbF(
            std::clamp(state.accent1[0], 0.0f, 1.0f),
            std::clamp(state.accent1[1], 0.0f, 1.0f),
            std::clamp(state.accent1[2], 0.0f, 1.0f)
        );
        const QColor newAcc2 = QColor::fromRgbF(
            std::clamp(state.accent2[0], 0.0f, 1.0f),
            std::clamp(state.accent2[1], 0.0f, 1.0f),
            std::clamp(state.accent2[2], 0.0f, 1.0f)
        );
        if (newAcc1 != m_accentColor || newAcc2 != m_accentColor2) {
            m_accentColor = newAcc1;
            m_accentColor2 = newAcc2;
            auto token = m_token;
            if (QCoreApplication *app = QCoreApplication::instance()) {
                QMetaObject::invokeMethod(
                    app,
                    [token]() {
                        if (token->alive.load(std::memory_order_acquire) && token->item) {
                            Q_EMIT token->item->accentColorChanged();
                        }
                    },
                    Qt::QueuedConnection
                );
            }
        }

        // Animated effects: Glitch (1<<1), Film (1<<2), Rain (1<<10), Matrix (1<<11), Ripple (1<<13),
        // plus EQ (1<<14) & Circle (1<<15) ONLY while music is actually audible (presence > 0).
        // Audio visualizers are already pushed at 30 Hz by `rwall-audio`, so only always-animated
        // shaders need the local m_fxRepaintTimer (avoids double-pumping QSGRenderThread to 60+ FPS).
        constexpr uint32_t kAlwaysAnimFxMask =
            (1u << 1) | (1u << 2) | (1u << 10) | (1u << 11) | (1u << 13) | (1u << 16);
        constexpr uint32_t kAudioAnimFxMask = (1u << 14) | (1u << 15);
        const bool hasAlwaysAnim = (state.effect_mask & kAlwaysAnimFxMask) != 0u && state.effect_intensity > 0.001f;
        const bool hasWeatherAnim = mat->weatherMode > 0.5f && mat->weatherIntensity > 0.005f && mat->weatherOpacity > 0.005f;
        const bool hasGfxAnim = (m_reflectionMode >= 1) || !m_resolvedCustomQsb.isEmpty();
        const bool hasFxAudioAnim = ((state.effect_mask & state.fx_audio_mask & 0x13FFFu) != 0u)
            && state.fx_audio_strength > 0.005f
            && mat->audioPresence > 0.002f;
        const bool hasAudioAnim = (((state.effect_mask & kAudioAnimFxMask) != 0u) && mat->audioPresence > 0.002f)
            || hasFxAudioAnim
            || (m_lightingMode >= 2 && mat->audioPresence > 0.002f);
        const bool hasAnimatedFx = hasAlwaysAnim || hasWeatherAnim || hasAudioAnim || hasGfxAnim;
        bool needVsyncFrame = false;
        bool needThrottledFxFrame = false;

        if (hasAnimatedFx) {
            if (!node->fxStarted) {
                node->fxTimer.start();
                node->fxElapsedPaused = 0.0f;
                node->fxWasPaused = false;
                node->fxStarted = true;
            }
            if (isPaused) {
                if (!node->fxWasPaused) {
                    node->fxElapsedPaused += static_cast<float>(node->fxTimer.elapsed()) / 1000.0f;
                    node->fxWasPaused = true;
                }
                mat->timeSec = node->fxElapsedPaused;
            } else {
                if (node->fxWasPaused) {
                    node->fxTimer.restart();
                    node->fxWasPaused = false;
                }
                mat->timeSec = node->fxElapsedPaused + static_cast<float>(node->fxTimer.elapsed()) / 1000.0f;
                if (hasAlwaysAnim || hasWeatherAnim || hasGfxAnim) {
                    needThrottledFxFrame = true;
                }
            }
        } else {
            node->fxStarted = false;
            node->fxWasPaused = false;
            mat->timeSec = 0.0f;
        }

        if (node->transitioning) {
            if (isPaused) {
                if (!node->wasPaused) {
                    node->transitionElapsedPaused += static_cast<float>(node->transitionTimer.elapsed()) / 1000.0f;
                    node->wasPaused = true;
                }
                mat->progress = std::clamp(
                    node->transitionElapsedPaused / std::max(node->transitionDuration, 0.001f),
                    0.0f,
                    1.0f
                );
            } else {
                if (node->wasPaused) {
                    node->transitionTimer.restart();
                    node->wasPaused = false;
                }
                const float elapsed = node->transitionElapsedPaused
                                      + static_cast<float>(node->transitionTimer.elapsed()) / 1000.0f;
                const float p = std::clamp(elapsed / std::max(node->transitionDuration, 0.001f), 0.0f, 1.0f);
                mat->progress = p;

                if (p >= 1.0f) {
                    node->transitioning = false;
                    node->prevTex.reset();
                    node->syncMaterialTextures();
                    mat->hasPrev = false;
                } else {
                    needVsyncFrame = true;
                }
            }
        }

        if (needVsyncFrame) {
            auto token = m_token;
            if (QCoreApplication *app = QCoreApplication::instance()) {
                QMetaObject::invokeMethod(
                    app,
                    [token]() {
                        if (token->alive.load(std::memory_order_acquire) && token->item) {
                            token->item->update();
                        }
                    },
                    Qt::QueuedConnection
                );
            }
        } else if (needThrottledFxFrame) {
            auto token = m_token;
            if (QCoreApplication *app = QCoreApplication::instance()) {
                QMetaObject::invokeMethod(
                    app,
                    [token]() {
                        if (token->alive.load(std::memory_order_acquire) && token->item) {
                            const int targetMs = token->item->effectiveRepaintIntervalMs();
                            if (token->item->m_fxRepaintTimer.interval() != targetMs) {
                                token->item->m_fxRepaintTimer.setInterval(targetMs);
                            }
                            if (!token->item->m_fxRepaintTimer.isActive()) {
                                token->item->m_fxRepaintTimer.start();
                            }
                        }
                    },
                    Qt::QueuedConnection
                );
            }
        }
    }

    RWallOverlayState ovState{};
    if (m_viewId != 0 && rwall_acquire_overlay(m_viewId, &ovState) != 0) {
        auto ovGuard = std::make_shared<RustFrameGuard>(ovState.handle);
        if (ovState.generation != node->uploadedOvGen && ovState.data != nullptr && ovState.width > 0 && ovState.height > 0) {
            if (node->ovTex.updateInPlace(
                    ovState.data,
                    ovState.width,
                    ovState.height,
                    ovState.format,
                    ovState.color_flags,
                    true,  // preserve alpha for transparent GIF/WebP/APNG/PNG overlays!
                    ovGuard)) {
                node->uploadedOvGen = ovState.generation;
                mat->ovW = static_cast<float>(ovState.width);
                mat->ovH = static_cast<float>(ovState.height);
            }
        }
        mat->ovFit = static_cast<float>(ovState.fit_mode);
        mat->ovBlend = static_cast<float>(ovState.blend_mode);
        mat->ovOpacity = ovState.opacity;
        node->syncMaterialTextures();
    } else if (node->ovTex.valid() || mat->hasOverlay) {
        node->ovTex.reset();
        node->uploadedOvGen = 0;
        node->syncMaterialTextures();
    }

    node->markDirty(QSGNode::DirtyMaterial);
    return node;
}
