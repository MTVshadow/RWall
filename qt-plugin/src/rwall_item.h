#pragma once

#include <QColor>
#include <QElapsedTimer>
#include <QPointF>
#include <QQuickItem>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <atomic>
#include <cstdint>
#include <memory>

class RWallItem : public QQuickItem {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString outputName READ outputName WRITE setOutputName NOTIFY outputNameChanged)
    Q_PROPERTY(QString source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(QString transition READ transition WRITE setTransition NOTIFY transitionChanged)
    Q_PROPERTY(double transitionDuration READ transitionDuration WRITE setTransitionDuration NOTIFY transitionDurationChanged)
    Q_PROPERTY(double transitionAngle READ transitionAngle WRITE setTransitionAngle NOTIFY transitionAngleChanged)
    Q_PROPERTY(QString fillMode READ fillMode WRITE setFillMode NOTIFY fillModeChanged)
    Q_PROPERTY(bool flipHorizontal READ flipHorizontal WRITE setFlipHorizontal NOTIFY flipHorizontalChanged)
    Q_PROPERTY(bool flipVertical READ flipVertical WRITE setFlipVertical NOTIFY flipVerticalChanged)
    Q_PROPERTY(int mediaRotation READ mediaRotation WRITE setMediaRotation NOTIFY mediaRotationChanged)
    Q_PROPERTY(int effectsMask READ effectsMask WRITE setEffectsMask NOTIFY effectsMaskChanged)
    Q_PROPERTY(double effectIntensity READ effectIntensity WRITE setEffectIntensity NOTIFY effectIntensityChanged)
    Q_PROPERTY(QString effectParamsJson READ effectParamsJson WRITE setEffectParamsJson NOTIFY effectParamsJsonChanged)
    Q_PROPERTY(double circleAmp READ circleAmp WRITE setCircleAmp NOTIFY circleAmpChanged)
    Q_PROPERTY(double circleRotSpeed READ circleRotSpeed WRITE setCircleRotSpeed NOTIFY circleRotSpeedChanged)
    Q_PROPERTY(double circleThickness READ circleThickness WRITE setCircleThickness NOTIFY circleThicknessChanged)
    Q_PROPERTY(double circleGlow READ circleGlow WRITE setCircleGlow NOTIFY circleGlowChanged)
    Q_PROPERTY(double eqDensity READ eqDensity WRITE setEqDensity NOTIFY eqDensityChanged)
    Q_PROPERTY(double eqBarWidth READ eqBarWidth WRITE setEqBarWidth NOTIFY eqBarWidthChanged)
    Q_PROPERTY(double eqGlow READ eqGlow WRITE setEqGlow NOTIFY eqGlowChanged)
    Q_PROPERTY(bool eqShowPeaks READ eqShowPeaks WRITE setEqShowPeaks NOTIFY eqShowPeaksChanged)
    Q_PROPERTY(QString overlaySource READ overlaySource WRITE setOverlaySource NOTIFY overlaySourceChanged)
    Q_PROPERTY(QString overlayBlend READ overlayBlend WRITE setOverlayBlend NOTIFY overlayBlendChanged)
    Q_PROPERTY(double overlayOpacity READ overlayOpacity WRITE setOverlayOpacity NOTIFY overlayOpacityChanged)
    Q_PROPERTY(double playbackSpeed READ playbackSpeed WRITE setPlaybackSpeed NOTIFY playbackSpeedChanged)
    Q_PROPERTY(bool audioReactive READ audioReactive WRITE setAudioReactive NOTIFY audioReactiveChanged)
    Q_PROPERTY(double audioSensitivity READ audioSensitivity WRITE setAudioSensitivity NOTIFY audioSensitivityChanged)
    Q_PROPERTY(bool audioAlsaMode READ audioAlsaMode WRITE setAudioAlsaMode NOTIFY audioAlsaModeChanged)
    Q_PROPERTY(QString audioAlsaDevice READ audioAlsaDevice WRITE setAudioAlsaDevice NOTIFY audioAlsaDeviceChanged)
    Q_PROPERTY(int fxAudioMask READ fxAudioMask WRITE setFxAudioMask NOTIFY fxAudioMaskChanged)
    Q_PROPERTY(double fxAudioStrength READ fxAudioStrength WRITE setFxAudioStrength NOTIFY fxAudioStrengthChanged)
    Q_PROPERTY(double eqOpacity READ eqOpacity WRITE setEqOpacity NOTIFY eqOpacityChanged)
    Q_PROPERTY(double circleOpacity READ circleOpacity WRITE setCircleOpacity NOTIFY circleOpacityChanged)
    Q_PROPERTY(bool vizApplyEffects READ vizApplyEffects WRITE setVizApplyEffects NOTIFY vizApplyEffectsChanged)
    Q_PROPERTY(double mouseParallax READ mouseParallax WRITE setMouseParallax NOTIFY mouseParallaxChanged)
    Q_PROPERTY(QString playlistDir READ playlistDir WRITE setPlaylistDir NOTIFY playlistDirChanged)
    Q_PROPERTY(int playlistInterval READ playlistInterval WRITE setPlaylistInterval NOTIFY playlistIntervalChanged)
    Q_PROPERTY(bool playlistShuffle READ playlistShuffle WRITE setPlaylistShuffle NOTIFY playlistShuffleChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPausedProp NOTIFY pausedChanged)
    Q_PROPERTY(bool gameModeEnabled READ gameModeEnabled WRITE setGameModeEnabled NOTIFY gameModeEnabledChanged)
    Q_PROPERTY(bool pauseOnLockScreen READ pauseOnLockScreen WRITE setPauseOnLockScreen NOTIFY pauseOnLockScreenChanged)
    Q_PROPERTY(bool pauseOnBattery READ pauseOnBattery WRITE setPauseOnBattery NOTIFY pauseOnBatteryChanged)
    Q_PROPERTY(bool isPreview READ isPreview WRITE setIsPreview NOTIFY isPreviewChanged)
    Q_PROPERTY(bool paletteSyncPlasma READ paletteSyncPlasma WRITE setPaletteSyncPlasma NOTIFY paletteSyncPlasmaChanged)
    Q_PROPERTY(QString vizColorMode READ vizColorMode WRITE setVizColorMode NOTIFY vizColorModeChanged)
    Q_PROPERTY(QString vizCustomColor READ vizCustomColor WRITE setVizCustomColor NOTIFY vizCustomColorChanged)
    Q_PROPERTY(double circleX READ circleX WRITE setCircleX NOTIFY circleXChanged)
    Q_PROPERTY(double circleY READ circleY WRITE setCircleY NOTIFY circleYChanged)
    Q_PROPERTY(double circleScale READ circleScale WRITE setCircleScale NOTIFY circleScaleChanged)
    Q_PROPERTY(double eqScale READ eqScale WRITE setEqScale NOTIFY eqScaleChanged)
    Q_PROPERTY(QString circleStyle READ circleStyle WRITE setCircleStyle NOTIFY circleStyleChanged)
    Q_PROPERTY(QString eqStyle READ eqStyle WRITE setEqStyle NOTIFY eqStyleChanged)
    Q_PROPERTY(double eqOffsetY READ eqOffsetY WRITE setEqOffsetY NOTIFY eqOffsetYChanged)
    Q_PROPERTY(bool eqMirror READ eqMirror WRITE setEqMirror NOTIFY eqMirrorChanged)
    Q_PROPERTY(QString eqColorMode READ eqColorMode WRITE setEqColorMode NOTIFY eqColorModeChanged)
    Q_PROPERTY(QString eqCustomColor READ eqCustomColor WRITE setEqCustomColor NOTIFY eqCustomColorChanged)
    Q_PROPERTY(int circleSides READ circleSides WRITE setCircleSides NOTIFY circleSidesChanged)
    Q_PROPERTY(double circleMorph READ circleMorph WRITE setCircleMorph NOTIFY circleMorphChanged)
    Q_PROPERTY(double circleAspect READ circleAspect WRITE setCircleAspect NOTIFY circleAspectChanged)
    Q_PROPERTY(double circleAngle READ circleAngle WRITE setCircleAngle NOTIFY circleAngleChanged)
    Q_PROPERTY(int eqShapeMode READ eqShapeMode WRITE setEqShapeMode NOTIFY eqShapeModeChanged)
    Q_PROPERTY(double eqCurve READ eqCurve WRITE setEqCurve NOTIFY eqCurveChanged)
    Q_PROPERTY(double eqTilt READ eqTilt WRITE setEqTilt NOTIFY eqTiltChanged)
    Q_PROPERTY(double eqWidth READ eqWidth WRITE setEqWidth NOTIFY eqWidthChanged)
    Q_PROPERTY(double eqOffsetX READ eqOffsetX WRITE setEqOffsetX NOTIFY eqOffsetXChanged)
    Q_PROPERTY(bool mprisArtColor READ mprisArtColor WRITE setMprisArtColor NOTIFY mprisArtColorChanged)
    Q_PROPERTY(QString customShader READ customShader WRITE setCustomShader NOTIFY customShaderChanged)
    Q_PROPERTY(QString customShaderParamsJson READ customShaderParamsJson WRITE setCustomShaderParamsJson NOTIFY customShaderParamsJsonChanged)
    Q_PROPERTY(QString customShaderError READ customShaderError NOTIFY customShaderErrorChanged)
    Q_PROPERTY(double nightDim READ nightDim WRITE setNightDim NOTIFY nightDimChanged)
    Q_PROPERTY(int weatherEffectsMask READ weatherEffectsMask WRITE setWeatherEffectsMask NOTIFY weatherEffectsMaskChanged)
    Q_PROPERTY(QString weatherEffect READ weatherEffect WRITE setWeatherEffect NOTIFY weatherEffectChanged)
    Q_PROPERTY(double weatherIntensity READ weatherIntensity WRITE setWeatherIntensity NOTIFY weatherIntensityChanged)
    Q_PROPERTY(double weatherOpacity READ weatherOpacity WRITE setWeatherOpacity NOTIFY weatherOpacityChanged)
    Q_PROPERTY(double weatherWind READ weatherWind WRITE setWeatherWind NOTIFY weatherWindChanged)
    Q_PROPERTY(bool weatherIsDay READ weatherIsDay WRITE setWeatherIsDay NOTIFY weatherIsDayChanged)
    Q_PROPERTY(bool hwAccel READ hwAccel WRITE setHwAccel NOTIFY hwAccelChanged)
    Q_PROPERTY(int fpsLimit READ fpsLimit WRITE setFpsLimit NOTIFY fpsLimitChanged)
    Q_PROPERTY(int antiAliasing READ antiAliasing WRITE setAntiAliasing NOTIFY antiAliasingChanged)
    Q_PROPERTY(int postProcessing READ postProcessing WRITE setPostProcessing NOTIFY postProcessingChanged)
    Q_PROPERTY(int lightingMode READ lightingMode WRITE setLightingMode NOTIFY lightingModeChanged)
    Q_PROPERTY(int reflectionMode READ reflectionMode WRITE setReflectionMode NOTIFY reflectionModeChanged)
    Q_PROPERTY(double graphicsStrength READ graphicsStrength WRITE setGraphicsStrength NOTIFY graphicsStrengthChanged)
    Q_PROPERTY(int blurMode READ blurMode WRITE setBlurMode NOTIFY blurModeChanged)
    Q_PROPERTY(double blurStrength READ blurStrength WRITE setBlurStrength NOTIFY blurStrengthChanged)
    Q_PROPERTY(double blurRadius READ blurRadius WRITE setBlurRadius NOTIFY blurRadiusChanged)
    Q_PROPERTY(bool vignetteEnabled READ vignetteEnabled WRITE setVignetteEnabled NOTIFY vignetteEnabledChanged)
    Q_PROPERTY(int vignetteMode READ vignetteMode WRITE setVignetteMode NOTIFY vignetteModeChanged)
    Q_PROPERTY(double vignetteStrength READ vignetteStrength WRITE setVignetteStrength NOTIFY vignetteStrengthChanged)
    Q_PROPERTY(double vignetteRadius READ vignetteRadius WRITE setVignetteRadius NOTIFY vignetteRadiusChanged)
    Q_PROPERTY(double vignetteSoftness READ vignetteSoftness WRITE setVignetteSoftness NOTIFY vignetteSoftnessChanged)
    Q_PROPERTY(QString vignetteColor READ vignetteColor WRITE setVignetteColor NOTIFY vignetteColorChanged)
    Q_PROPERTY(QColor accentColor READ accentColor NOTIFY accentColorChanged)
    Q_PROPERTY(QColor accentColor2 READ accentColor2 NOTIFY accentColorChanged)
    Q_PROPERTY(double audioBass READ audioBass NOTIFY audioBassChanged)
    Q_PROPERTY(double audioKick READ audioKick NOTIFY audioKickChanged)
    Q_PROPERTY(QVariantList audioBands READ audioBands NOTIFY audioBandsChanged)
    Q_PROPERTY(double mouseX READ mouseX NOTIFY mousePosChanged)
    Q_PROPERTY(double mouseY READ mouseY NOTIFY mousePosChanged)
    Q_PROPERTY(double crtBulge READ crtBulge NOTIFY crtBulgeChanged)
    Q_PROPERTY(bool mprisPlaying READ mprisPlaying NOTIFY mprisChanged)
    Q_PROPERTY(QString mprisTitle READ mprisTitle NOTIFY mprisChanged)
    Q_PROPERTY(QString mprisArtist READ mprisArtist NOTIFY mprisChanged)
    Q_PROPERTY(QString mprisArtUrl READ mprisArtUrl NOTIFY mprisChanged)

public:
    explicit RWallItem(QQuickItem *parent = nullptr);
    ~RWallItem() override;

    void componentComplete() override;

    QString outputName() const { return m_outputName; }
    void setOutputName(const QString &name);

    QString source() const { return m_source; }
    void setSource(const QString &src);

    QString transition() const { return m_transition; }
    void setTransition(const QString &t);

    double transitionDuration() const { return m_transitionDuration; }
    void setTransitionDuration(double sec);

    double transitionAngle() const { return m_transitionAngle; }
    void setTransitionAngle(double deg);

    QString fillMode() const { return m_fillMode; }
    void setFillMode(const QString &mode);

    bool flipHorizontal() const { return m_flipHorizontal; }
    void setFlipHorizontal(bool flip);

    bool flipVertical() const { return m_flipVertical; }
    void setFlipVertical(bool flip);

    int mediaRotation() const { return m_mediaRotation; }
    void setMediaRotation(int degrees);

    int effectsMask() const { return m_effectsMask; }
    void setEffectsMask(int mask);

    double effectIntensity() const { return m_effectIntensity; }
    void setEffectIntensity(double intensity);

    QString effectParamsJson() const { return m_effectParamsJson; }
    void setEffectParamsJson(const QString &json);

    double circleAmp() const { return m_circleAmp; }
    void setCircleAmp(double v);

    double circleRotSpeed() const { return m_circleRotSpeed; }
    void setCircleRotSpeed(double v);

    double circleThickness() const { return m_circleThickness; }
    void setCircleThickness(double v);

    double circleGlow() const { return m_circleGlow; }
    void setCircleGlow(double v);

    double eqDensity() const { return m_eqDensity; }
    void setEqDensity(double v);

    double eqBarWidth() const { return m_eqBarWidth; }
    void setEqBarWidth(double v);

    double eqGlow() const { return m_eqGlow; }
    void setEqGlow(double v);

    bool eqShowPeaks() const { return m_eqShowPeaks; }
    void setEqShowPeaks(bool show);

    QString overlaySource() const { return m_overlaySource; }
    void setOverlaySource(const QString &src);

    QString overlayBlend() const { return m_overlayBlend; }
    void setOverlayBlend(const QString &blend);

    double overlayOpacity() const { return m_overlayOpacity; }
    void setOverlayOpacity(double opacity);

    double playbackSpeed() const { return m_playbackSpeed; }
    void setPlaybackSpeed(double speed);

    bool audioReactive() const { return m_audioReactive; }
    void setAudioReactive(bool enabled);

    double audioSensitivity() const { return m_audioSensitivity; }
    void setAudioSensitivity(double sens);

    bool audioAlsaMode() const { return m_audioAlsaMode; }
    void setAudioAlsaMode(bool enabled);

    QString audioAlsaDevice() const { return m_audioAlsaDevice; }
    void setAudioAlsaDevice(const QString &device);

    int fxAudioMask() const { return m_fxAudioMask; }
    void setFxAudioMask(int mask);

    double fxAudioStrength() const { return m_fxAudioStrength; }
    void setFxAudioStrength(double strength);

    double eqOpacity() const { return m_eqOpacity; }
    void setEqOpacity(double opacity);

    double circleOpacity() const { return m_circleOpacity; }
    void setCircleOpacity(double opacity);

    bool vizApplyEffects() const { return m_vizApplyEffects; }
    void setVizApplyEffects(bool apply);

    double mouseParallax() const { return m_mouseParallax; }
    void setMouseParallax(double strength);

    QString playlistDir() const { return m_playlistDir; }
    void setPlaylistDir(const QString &dir);

    int playlistInterval() const { return m_playlistInterval; }
    void setPlaylistInterval(int sec);

    bool playlistShuffle() const { return m_playlistShuffle; }
    void setPlaylistShuffle(bool shuffle);

    bool paused() const { return m_paused; }
    void setPausedProp(bool p);

    bool gameModeEnabled() const { return m_gameModeEnabled; }
    void setGameModeEnabled(bool enabled);

    bool pauseOnLockScreen() const { return m_pauseOnLockScreen; }
    void setPauseOnLockScreen(bool enabled);

    bool pauseOnBattery() const { return m_pauseOnBattery; }
    void setPauseOnBattery(bool enabled);

    bool isPreview() const { return m_isPreview; }
    void setIsPreview(bool preview);

    bool paletteSyncPlasma() const { return m_paletteSyncPlasma; }
    void setPaletteSyncPlasma(bool enabled);

    QString vizColorMode() const { return m_vizColorMode; }
    void setVizColorMode(const QString &mode);

    QString vizCustomColor() const { return m_vizCustomColor; }
    void setVizCustomColor(const QString &hex);

    double circleX() const { return m_circleX; }
    void setCircleX(double x);

    double circleY() const { return m_circleY; }
    void setCircleY(double y);

    double circleScale() const { return m_circleScale; }
    void setCircleScale(double scale);

    double eqScale() const { return m_eqScale; }
    void setEqScale(double scale);

    QString circleStyle() const { return m_circleStyle; }
    void setCircleStyle(const QString &style);

    QString eqStyle() const { return m_eqStyle; }
    void setEqStyle(const QString &style);

    double eqOffsetY() const { return m_eqOffsetY; }
    void setEqOffsetY(double px);

    bool eqMirror() const { return m_eqMirror; }
    void setEqMirror(bool mirror);

    QString eqColorMode() const { return m_eqColorMode; }
    void setEqColorMode(const QString &mode);

    QString eqCustomColor() const { return m_eqCustomColor; }
    void setEqCustomColor(const QString &hex);

    int circleSides() const { return m_circleSides; }
    void setCircleSides(int sides);

    double circleMorph() const { return m_circleMorph; }
    void setCircleMorph(double morph);

    double circleAspect() const { return m_circleAspect; }
    void setCircleAspect(double aspect);

    double circleAngle() const { return m_circleAngle; }
    void setCircleAngle(double deg);

    int eqShapeMode() const { return m_eqShapeMode; }
    void setEqShapeMode(int mode);

    double eqCurve() const { return m_eqCurve; }
    void setEqCurve(double curve);

    double eqTilt() const { return m_eqTilt; }
    void setEqTilt(double deg);

    double eqWidth() const { return m_eqWidth; }
    void setEqWidth(double w);

    double eqOffsetX() const { return m_eqOffsetX; }
    void setEqOffsetX(double x);

    bool mprisArtColor() const { return m_mprisArtColor; }
    void setMprisArtColor(bool enabled);

    QString customShader() const { return m_customShader; }
    void setCustomShader(const QString &path);

    QString customShaderParamsJson() const { return m_customShaderParamsJson; }
    void setCustomShaderParamsJson(const QString &json);

    QString customShaderError() const { return m_customShaderError; }
    Q_INVOKABLE void reloadCustomShader();

    double nightDim() const { return m_nightDim; }
    void setNightDim(double dim);

    int weatherEffectsMask() const { return m_weatherEffectsMask; }
    void setWeatherEffectsMask(int mask);

    QString weatherEffect() const { return m_weatherEffect; }
    void setWeatherEffect(const QString &effect);

    double weatherIntensity() const { return m_weatherIntensity; }
    void setWeatherIntensity(double intensity);

    double weatherOpacity() const { return m_weatherOpacity; }
    void setWeatherOpacity(double opacity);

    double weatherWind() const { return m_weatherWind; }
    void setWeatherWind(double kmh);

    bool weatherIsDay() const { return m_weatherIsDay; }
    void setWeatherIsDay(bool isDay);

    bool hwAccel() const { return m_hwAccel; }
    void setHwAccel(bool enabled);

    int fpsLimit() const { return m_fpsLimit; }
    void setFpsLimit(int fps);

    int antiAliasing() const { return m_antiAliasing; }
    void setAntiAliasing(int mode);

    int postProcessing() const { return m_postProcessing; }
    void setPostProcessing(int mode);

    int lightingMode() const { return m_lightingMode; }
    void setLightingMode(int mode);

    int reflectionMode() const { return m_reflectionMode; }
    void setReflectionMode(int mode);

    double graphicsStrength() const { return m_graphicsStrength; }
    void setGraphicsStrength(double strength);

    int blurMode() const { return m_blurMode; }
    void setBlurMode(int mode);

    double blurStrength() const { return m_blurStrength; }
    void setBlurStrength(double strength);

    double blurRadius() const { return m_blurRadius; }
    void setBlurRadius(double radius);

    bool vignetteEnabled() const { return m_vignetteEnabled; }
    void setVignetteEnabled(bool enabled);

    int vignetteMode() const { return m_vignetteMode; }
    void setVignetteMode(int mode);

    double vignetteStrength() const { return m_vignetteStrength; }
    void setVignetteStrength(double strength);

    double vignetteRadius() const { return m_vignetteRadius; }
    void setVignetteRadius(double radius);

    double vignetteSoftness() const { return m_vignetteSoftness; }
    void setVignetteSoftness(double softness);

    QString vignetteColor() const { return m_vignetteColor; }
    void setVignetteColor(const QString &hex);

    QColor accentColor() const;
    QColor accentColor2() const;
    double audioBass() const { return m_audioBass; }
    double audioKick() const { return m_audioKick; }
    QVariantList audioBands() const { return m_audioBandsQml; }

    Q_INVOKABLE void setMprisPalette(const QColor &primary, const QColor &secondary);
    Q_INVOKABLE void clearMprisPalette();

    double mouseX() const { return m_mouseSmooth.x(); }
    double mouseY() const { return m_mouseSmooth.y(); }
    double crtBulge() const {
        const double iCrt = std::clamp(m_effectIntensity * static_cast<double>(m_fxParams[4][0]), 0.0, 1.0);
        const double curve = std::clamp(static_cast<double>(m_fxParams[4][1]), 0.0, 2.0);
        return 0.18 * iCrt * curve;
    }

    bool mprisPlaying() const;
    QString mprisTitle() const;
    QString mprisArtist() const;
    QString mprisArtUrl() const;

    Q_INVOKABLE void setWallpaper(
        const QString &path,
        const QString &transition = QStringLiteral("fade"),
        double durationSec = 0.7,
        double angleDeg = 30.0,
        const QString &fitMode = QStringLiteral("cover")
    );

    Q_INVOKABLE void setEffects(int mask, double intensity = 0.75);
    Q_INVOKABLE void setOverlay(const QString &path, const QString &blend = QStringLiteral("screen"), double opacity = 0.85, const QString &fitMode = QStringLiteral("cover"));
    Q_INVOKABLE void clearOverlay();
    Q_INVOKABLE void nextWallpaper();
    Q_INVOKABLE void prevWallpaper();
    Q_INVOKABLE void setPaused(bool paused, const QString &reason = QStringLiteral("manual"));

Q_SIGNALS:
    void outputNameChanged();
    void sourceChanged();
    void transitionChanged();
    void transitionDurationChanged();
    void transitionAngleChanged();
    void fillModeChanged();
    void flipHorizontalChanged();
    void flipVerticalChanged();
    void mediaRotationChanged();
    void effectsMaskChanged();
    void effectIntensityChanged();
    void effectParamsJsonChanged();
    void circleAmpChanged();
    void circleRotSpeedChanged();
    void circleThicknessChanged();
    void circleGlowChanged();
    void eqDensityChanged();
    void eqBarWidthChanged();
    void eqGlowChanged();
    void eqShowPeaksChanged();
    void overlaySourceChanged();
    void overlayBlendChanged();
    void overlayOpacityChanged();
    void playbackSpeedChanged();
    void audioReactiveChanged();
    void audioSensitivityChanged();
    void audioAlsaModeChanged();
    void audioAlsaDeviceChanged();
    void fxAudioMaskChanged();
    void fxAudioStrengthChanged();
    void eqOpacityChanged();
    void circleOpacityChanged();
    void vizApplyEffectsChanged();
    void mouseParallaxChanged();
    void playlistDirChanged();
    void playlistIntervalChanged();
    void playlistShuffleChanged();
    void pausedChanged();
    void gameModeEnabledChanged();
    void pauseOnLockScreenChanged();
    void pauseOnBatteryChanged();
    void isPreviewChanged();
    void paletteSyncPlasmaChanged();
    void vizColorModeChanged();
    void vizCustomColorChanged();
    void circleXChanged();
    void circleYChanged();
    void circleScaleChanged();
    void eqScaleChanged();
    void circleStyleChanged();
    void eqStyleChanged();
    void eqOffsetYChanged();
    void eqMirrorChanged();
    void eqColorModeChanged();
    void eqCustomColorChanged();
    void circleSidesChanged();
    void circleMorphChanged();
    void circleAspectChanged();
    void circleAngleChanged();
    void eqShapeModeChanged();
    void eqCurveChanged();
    void eqTiltChanged();
    void eqWidthChanged();
    void eqOffsetXChanged();
    void mprisArtColorChanged();
    void customShaderChanged();
    void customShaderParamsJsonChanged();
    void customShaderErrorChanged();
    void nightDimChanged();
    void weatherEffectsMaskChanged();
    void weatherEffectChanged();
    void weatherIntensityChanged();
    void weatherOpacityChanged();
    void weatherWindChanged();
    void weatherIsDayChanged();
    void hwAccelChanged();
    void fpsLimitChanged();
    void antiAliasingChanged();
    void postProcessingChanged();
    void lightingModeChanged();
    void reflectionModeChanged();
    void graphicsStrengthChanged();
    void blurModeChanged();
    void blurStrengthChanged();
    void blurRadiusChanged();
    void vignetteEnabledChanged();
    void vignetteModeChanged();
    void vignetteStrengthChanged();
    void vignetteRadiusChanged();
    void vignetteSoftnessChanged();
    void vignetteColorChanged();
    void accentColorChanged();
    void audioBassChanged();
    void audioKickChanged();
    void audioBandsChanged();
    void mousePosChanged();
    void crtBulgeChanged();
    void mprisChanged();

protected:
    QSGNode *updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *data) override;
    void hoverMoveEvent(QHoverEvent *event) override;
    void itemChange(ItemChange change, const ItemChangeData &value) override;

private:
    struct AliveToken {
        std::atomic<bool> alive{true};
        std::atomic<bool> updatePending{false};
        RWallItem *item = nullptr;
    };

    static void onRustNotify(void *userData);
    static void onRustDrop(void *userData);
    void registerWithEngine();
    void applyConfiguredSource();
    void applyConfiguredOverlay();
    void applyConfiguredPlaylist();
    void applyVizStyle();
    void resetDefaultEffectParams();
    void parseEffectParamsJson();
    void parseCustomShaderParamsJson();
    void resolveCustomShader(bool forceRebuild = false);
    void updateMousePolling();
    void pollMouseCursor();
    void requestPacedUpdate();
    int effectiveRepaintIntervalMs() const;
    int effectiveMouseIntervalMs() const;
    static uint32_t parseTransition(const QString &name);
    static uint32_t parseFitMode(const QString &name);
    static uint32_t parseBlendMode(const QString &name);
    static uint32_t parseVizColorMode(const QString &name);
    static uint32_t parseCircleStyle(const QString &name);
    static uint32_t parseEqStyle(const QString &name);
    static uint32_t parseWeatherEffect(const QString &name);

    std::shared_ptr<AliveToken> m_token;
    uint64_t m_viewId = 0;

    QString m_outputName = QStringLiteral("default");
    QString m_source;
    QString m_transition = QStringLiteral("fade");
    double m_transitionDuration = 0.7;
    double m_transitionAngle = 30.0;
    QString m_fillMode = QStringLiteral("cover");
    bool m_flipHorizontal = false;
    bool m_flipVertical = false;
    int m_mediaRotation = 0;
    int m_effectsMask = 0;
    double m_effectIntensity = 0.75;
    QString m_effectParamsJson;
    float m_fxParams[15][4] = {};
    double m_circleAmp = 1.0;
    double m_circleRotSpeed = 0.0;
    double m_circleThickness = 1.0;
    double m_circleGlow = 1.0;
    double m_eqDensity = 1.0;
    double m_eqBarWidth = 1.0;
    double m_eqGlow = 1.0;
    bool m_eqShowPeaks = true;
    bool m_effectsConfigured = false;
    QString m_overlaySource;
    QString m_overlayBlend = QStringLiteral("screen");
    double m_overlayOpacity = 0.85;
    bool m_overlayConfigured = false;
    double m_playbackSpeed = 1.0;
    bool m_speedConfigured = false;
    bool m_audioReactive = false;
    double m_audioSensitivity = 1.0;
    bool m_audioConfigured = false;
    bool m_audioAlsaMode = false;
    QString m_audioAlsaDevice;
    bool m_audioBackendConfigured = false;
    int m_fxAudioMask = 0x13FFF;
    double m_fxAudioStrength = 0.85;
    bool m_fxAudioConfigured = false;
    double m_eqOpacity = 0.85;
    double m_circleOpacity = 0.90;
    bool m_vizApplyEffects = false;
    bool m_vizConfigured = false;
    double m_mouseParallax = 0.0;
    QString m_playlistDir;
    int m_playlistInterval = 600;
    bool m_playlistShuffle = false;
    bool m_playlistConfigured = false;
    bool m_paused = false;
    bool m_gameModeEnabled = true;
    bool m_pauseOnLockScreen = true;
    bool m_pauseOnBattery = false;
    bool m_isPreview = false;
    bool m_paletteSyncPlasma = false;
    bool m_paletteSyncConfigured = false;
    QString m_vizColorMode = QStringLiteral("white");
    QString m_vizCustomColor = QStringLiteral("#59D9FF");
    double m_circleX = 0.5;
    double m_circleY = 0.5;
    double m_circleScale = 1.0;
    double m_eqScale = 1.0;
    QString m_circleStyle = QStringLiteral("wave");
    QString m_eqStyle = QStringLiteral("bars");
    double m_eqOffsetY = 0.0;
    bool m_eqMirror = false;
    QString m_eqColorMode = QStringLiteral("white");
    QString m_eqCustomColor = QStringLiteral("#59D9FF");
    int m_circleSides = 6;
    double m_circleMorph = 0.0;
    double m_circleAspect = 1.0;
    double m_circleAngle = 0.0;
    int m_eqShapeMode = 0;
    double m_eqCurve = 0.0;
    double m_eqTilt = 0.0;
    double m_eqWidth = 1.0;
    double m_eqOffsetX = 0.0;
    bool m_mprisArtColor = false;
    bool m_hasMprisPalette = false;
    QColor m_mprisAccent1;
    QColor m_mprisAccent2;
    double m_audioBass = 0.0;
    double m_audioKick = 0.0;
    QVariantList m_audioBandsQml;
    bool m_vizStyleConfigured = false;
    QString m_customShader;
    QString m_customShaderParamsJson;
    float m_userParams[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    QString m_customShaderError;
    QString m_resolvedCustomQsb;
    uint64_t m_customShaderGen = 0;
    double m_nightDim = 0.0;
    int m_weatherEffectsMask = 0;
    QString m_weatherEffect = QStringLiteral("none");
    double m_weatherIntensity = 0.55;
    double m_weatherOpacity = 0.80;
    double m_weatherWind = 14.0;
    bool m_weatherIsDay = true;
    bool m_hwAccel = true;
    int m_fpsLimit = 0;
    int m_antiAliasing = 0;
    int m_postProcessing = 0;
    int m_lightingMode = 0;
    int m_reflectionMode = 0;
    double m_graphicsStrength = 0.75;
    int m_blurMode = 0;
    double m_blurStrength = 0.65;
    double m_blurRadius = 1.0;
    bool m_vignetteEnabled = false;
    int m_vignetteMode = 0;
    double m_vignetteStrength = 0.55;
    double m_vignetteRadius = 0.62;
    double m_vignetteSoftness = 0.45;
    QString m_vignetteColor = QStringLiteral("#000000");
    QColor m_accentColor = QColor(115, 217, 255);
    QColor m_accentColor2 = QColor(217, 140, 255);

    QTimer m_fxRepaintTimer;
    QTimer m_mouseTimer;
    QTimer m_paceDeferTimer;
    QElapsedTimer m_paceTimer;
    QPointF m_mouseTarget{0.5, 0.5};
    QPointF m_mouseSmooth{0.5, 0.5};
    float m_mouseVel = 0.0f;
    int m_mouseIdleTicks = 0;
};
