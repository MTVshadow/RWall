import QtQuick

Item {
    id: mprisRoot

    property var engineView: null
    property bool showArt: false
    property bool showTrackText: false
    property bool vinylSpin: false
    property bool extractArtPalette: false
    property bool playing: false
    property bool paused: false
    property string title: ""
    property string artist: ""
    property string artUrl: ""
    property double circleX: 0.5
    property double circleY: 0.5
    property double circleScale: 1.0
    property double circleOpacity: 0.90
    property double audioBass: 0.0
    property double audioKick: 0.0
    property double mouseX: 0.5
    property double mouseY: 0.5
    property double mouseParallax: 0.0
    property double fxAudioStrength: 0.85
    property bool crtActive: false
    property double crtIntensity: 0.0
    property double crtBulge: -1.0
    property bool vizApplyEffects: false
    property color accentColor: "#73D9FF"

    readonly property bool shouldShow: playing && (showArt || showTrackText) && width > 160 && height > 160
    readonly property double clampedCx: Math.max(0.05, Math.min(0.95, circleX))
    readonly property double clampedCy: Math.max(0.05, Math.min(0.95, circleY))

    // Exact inverse of wallpaper.frag parallax + audio zoom + convex CRT dome when vizApplyEffects is on
    readonly property double effectiveBulge: (crtActive && vizApplyEffects)
        ? (crtBulge >= 0.0 ? crtBulge : 0.18 * Math.max(0.0, Math.min(1.0, crtIntensity)))
        : 0.0

    readonly property double vizZoomPad: {
        if (!vizApplyEffects) return 1.0
        const p = Math.max(0.0, Math.min(1.0, mouseParallax))
        const bassZoomScale = fxAudioStrength > 0.001
            ? Math.max(0.25, Math.min(1.6, fxAudioStrength))
            : 0.65
        const z = 1.0 + p * 0.055 + (Math.max(0.0, audioBass) * 0.040 + Math.max(0.0, audioKick) * 0.022) * bassZoomScale
        return z > 1.0005 ? z : 1.0
    }

    readonly property var warpedCenter: {
        if (!vizApplyEffects) {
            return { x: clampedCx, y: clampedCy, mag: 1.0 }
        }
        const p = Math.max(0.0, Math.min(1.0, mouseParallax))
        const z = vizZoomPad
        // Invert: uv = (crtUv - 0.5) / z + 0.5 + (0.5 - mousePos) * (0.042 * p)
        let tx = 0.5 + ((clampedCx - 0.5) + (mouseX - 0.5) * (0.042 * p)) * z
        let ty = 0.5 + ((clampedCy - 0.5) + (mouseY - 0.5) * (0.042 * p)) * z
        let crtScale = 1.0
        if (effectiveBulge > 0.0001) {
            // Invert: warped = c * (1 - bulge * (1 - c.x^2) * (1 - c.y^2))
            const wx = tx * 2.0 - 1.0
            const wy = ty * 2.0 - 1.0
            let cxn = wx
            let cyn = wy
            for (let it = 0; it < 2; ++it) {
                const dome = Math.max(0.0, (1.0 - cxn * cxn) * (1.0 - cyn * cyn))
                const denom = Math.max(0.70, 1.0 - effectiveBulge * dome)
                cxn = wx / denom
                cyn = wy / denom
            }
            const finalDome = Math.max(0.0, (1.0 - cxn * cxn) * (1.0 - cyn * cyn))
            crtScale = 1.0 / Math.max(0.70, 1.0 - effectiveBulge * finalDome)
            tx = cxn * 0.5 + 0.5
            ty = cyn * 0.5 + 0.5
        }
        return { x: tx, y: ty, mag: z * crtScale }
    }

    readonly property double circleDiameter: Math.max(
        48,
        Math.round(height * 0.312 * Math.max(0.35, Math.min(2.2, circleScale)))
    )
    readonly property double cx: width * warpedCenter.x
    readonly property double cy: height * warpedCenter.y

    visible: opacity > 0.01
    opacity: shouldShow ? Math.max(0.0, Math.min(1.0, circleOpacity)) : 0.0
    Behavior on opacity {
        NumberAnimation { duration: 350; easing.type: Easing.InOutQuad }
    }

    function rgbToHsv(r, g, b) {
        const mx = Math.max(r, g, b)
        const mn = Math.min(r, g, b)
        const d = mx - mn
        const s = mx > 0.001 ? d / mx : 0.0
        let h = 0.0
        if (d > 0.001) {
            if (mx === r) h = (((g - b) / d) % 6 + 6) % 6 / 6.0
            else if (mx === g) h = (((b - r) / d) + 2.0) / 6.0
            else h = (((r - g) / d) + 4.0) / 6.0
        }
        return [h, s, mx]
    }

    function hsvToColor(h, s, v) {
        const h6 = ((h % 1.0) + 1.0) % 1.0 * 6.0
        const c = v * s
        const x = c * (1.0 - Math.abs((h6 % 2.0) - 1.0))
        const m = v - c
        let r = 0, g = 0, b = 0
        const sector = Math.floor(h6)
        if (sector === 0) { r = c; g = x; }
        else if (sector === 1) { r = x; g = c; }
        else if (sector === 2) { g = c; b = x; }
        else if (sector === 3) { g = x; b = c; }
        else if (sector === 4) { r = x; b = c; }
        else { r = c; b = x; }
        return Qt.rgba(r + m, g + m, b + m, 1.0)
    }

    function extractAndPublishArtPalette(ctx, w, h) {
        if (!mprisRoot.engineView || !mprisRoot.extractArtPalette || w < 16 || h < 16) {
            return
        }
        try {
            const imgData = ctx.getImageData(0, 0, w, h)
            const data = imgData.data
            const buckets = 12
            const wt = new Array(buckets).fill(0)
            const sr = new Array(buckets).fill(0)
            const sg = new Array(buckets).fill(0)
            const sb = new Array(buckets).fill(0)
            const stepX = Math.max(1, Math.floor(w / 18))
            const stepY = Math.max(1, Math.floor(h / 18))

            for (let y = stepY; y < h - stepY; y += stepY) {
                for (let x = stepX; x < w - stepX; x += stepX) {
                    const idx = (y * w + x) * 4
                    if (data[idx + 3] < 200) continue
                    const r = data[idx] / 255.0
                    const g = data[idx + 1] / 255.0
                    const b = data[idx + 2] / 255.0
                    const hsv = rgbToHsv(r, g, b)
                    if (hsv[1] > 0.18 && hsv[2] > 0.18) {
                        const weight = hsv[1] * hsv[1] * (0.35 + 0.65 * hsv[2])
                        const bi = Math.min(buckets - 1, Math.floor(hsv[0] * buckets))
                        wt[bi] += weight
                        sr[bi] += r * weight
                        sg[bi] += g * weight
                        sb[bi] += b * weight
                    }
                }
            }

            let b1 = -1, maxW1 = 0
            for (let i = 0; i < buckets; ++i) {
                if (wt[i] > maxW1) { maxW1 = wt[i]; b1 = i; }
            }
            if (b1 < 0) return

            const hsv1 = rgbToHsv(sr[b1] / wt[b1], sg[b1] / wt[b1], sb[b1] / wt[b1])
            const c1 = hsvToColor(hsv1[0], Math.max(0.40, Math.min(0.92, hsv1[1])), Math.max(0.72, Math.min(0.98, hsv1[2])))

            let b2 = -1, maxW2 = 0
            for (let i = 0; i < buckets; ++i) {
                const dist = Math.min(Math.abs(i - b1), buckets - Math.abs(i - b1))
                if (dist >= 2 && wt[i] > maxW2) { maxW2 = wt[i]; b2 = i; }
            }
            let c2
            if (b2 >= 0) {
                const hsv2 = rgbToHsv(sr[b2] / wt[b2], sg[b2] / wt[b2], sb[b2] / wt[b2])
                c2 = hsvToColor(hsv2[0], Math.max(0.40, Math.min(0.92, hsv2[1])), Math.max(0.72, Math.min(0.98, hsv2[2])))
            } else {
                c2 = hsvToColor((hsv1[0] + 0.14) % 1.0, Math.max(0.40, hsv1[1]), 0.94)
            }
            mprisRoot.engineView.setMprisPalette(c1, c2)
        } catch (e) {
            // Gracefully ignore if image cannot be sampled
        }
    }

    // Hidden loader image feeds zero-FBO Canvas circular mask (repaints ONLY when album art changes!)
    Image {
        id: artLoader
        visible: false
        asynchronous: true
        cache: true
        source: ((mprisRoot.showArt || mprisRoot.extractArtPalette) && mprisRoot.playing) ? mprisRoot.artUrl : ""
        onStatusChanged: {
            if (status === Image.Ready) {
                artCanvas.requestPaint()
            } else if (status === Image.Null || status === Image.Error) {
                if (mprisRoot.engineView) {
                    mprisRoot.engineView.clearMprisPalette()
                }
                artCanvas.requestPaint()
            }
        }
    }

    // Elastic beat-pulsing + optional vinyl-spinning container for circular album cover
    Item {
        id: coverHolder
        visible: mprisRoot.showArt && artLoader.status === Image.Ready
        width: mprisRoot.circleDiameter
        height: mprisRoot.circleDiameter
        x: mprisRoot.cx - width * 0.5
        y: mprisRoot.cy - height * 0.5

        // Elastic kick pump synchronized with shader's `kickPump` + exact parallax/CRT magnification (GPU transform, 0 Canvas repaints!)
        scale: mprisRoot.warpedCenter.mag * (1.0 + Math.min(1.25, Math.max(0.0, mprisRoot.audioBass)) * 0.115)
        Behavior on scale {
            NumberAnimation { duration: 40; easing.type: Easing.OutQuad }
        }

        Canvas {
            id: artCanvas
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                if (artLoader.status !== Image.Ready || width < 8) {
                    return
                }
                const r = width * 0.5 - 2
                ctx.save()
                ctx.beginPath()
                ctx.arc(width * 0.5, height * 0.5, r, 0, Math.PI * 2)
                ctx.closePath()
                ctx.clip()

                // Center-crop cover fill inside the circle
                const iw = artLoader.implicitWidth || width
                const ih = artLoader.implicitHeight || height
                const sc = Math.max(width / iw, height / ih)
                const dw = iw * sc
                const dh = ih * sc
                ctx.drawImage(artLoader, (width - dw) * 0.5, (height - dh) * 0.5, dw, dh)

                // Extract album art dominant palette once per track when enabled
                mprisRoot.extractAndPublishArtPalette(ctx, Math.round(width), Math.round(height))

                // Subtle inner dark vignette for depth inside the pulsing audio ring
                const grad = ctx.createRadialGradient(width * 0.5, height * 0.5, r * 0.55, width * 0.5, height * 0.5, r)
                grad.addColorStop(0.0, "rgba(0,0,0,0.0)")
                grad.addColorStop(1.0, "rgba(0,0,0,0.36)")
                ctx.fillStyle = grad
                ctx.fillRect(0, 0, width, height)
                ctx.restore()

                // Crisp subtle luminous rim along the circular album cover edge
                ctx.beginPath()
                ctx.arc(width * 0.5, height * 0.5, r - 0.5, 0, Math.PI * 2)
                ctx.lineWidth = 1.5
                ctx.strokeStyle = "rgba(255, 255, 255, 0.35)"
                ctx.stroke()
            }

            RotationAnimation on rotation {
                from: 0
                to: 360
                duration: 20000
                loops: Animation.Infinite
                running: mprisRoot.vinylSpin && mprisRoot.playing && !mprisRoot.paused && coverHolder.visible
            }
        }
    }

    // Track title & artist positioned cleanly BELOW peak wave amplitude with soft contrast backdrop
    Rectangle {
        id: trackBackdrop
        visible: mprisRoot.showTrackText && (mprisRoot.title.length > 0 || mprisRoot.artist.length > 0)
        readonly property double maxTextW: Math.max(220, mprisRoot.width * 0.54)
        readonly property double measuredTitleW: Math.max(titleMetrics.advanceWidth, titleMetrics.boundingRect.width) + 28
        readonly property double measuredArtistW: Math.max(artistMetrics.advanceWidth, artistMetrics.boundingRect.width) + 24
        readonly property double contentW: Math.min(maxTextW, Math.max(measuredTitleW, measuredArtistW, 160))
        width: Math.round(contentW + 36)
        height: trackCol.implicitHeight + 16
        radius: height * 0.5
        color: Qt.rgba(0.02, 0.02, 0.05, 0.52)
        x: mprisRoot.cx - width * 0.5
        y: mprisRoot.cy + mprisRoot.circleDiameter * mprisRoot.warpedCenter.mag * 0.85

        Column {
            id: trackCol
            anchors.centerIn: parent
            width: trackBackdrop.contentW
            spacing: 2

            TextMetrics {
                id: titleMetrics
                font: titleLabel.font
                text: mprisRoot.title
            }
            TextMetrics {
                id: artistMetrics
                font: artistLabel.font
                text: mprisRoot.artist
            }

            Text {
                id: titleLabel
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: mprisRoot.title
                color: "#FFFFFF"
                font.pixelSize: Math.max(12, Math.round(mprisRoot.height * 0.020))
                font.weight: Font.DemiBold
                style: Text.Outline
                styleColor: Qt.rgba(0, 0, 0, 0.60)
            }

            Text {
                id: artistLabel
                visible: mprisRoot.artist.length > 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: mprisRoot.artist
                color: Qt.rgba(1.0, 1.0, 1.0, 0.84)
                font.pixelSize: Math.max(10, Math.round(mprisRoot.height * 0.015))
                style: Text.Outline
                styleColor: Qt.rgba(0, 0, 0, 0.55)
            }
        }
    }
}
