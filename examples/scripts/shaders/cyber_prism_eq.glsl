// @name Cyber Prism Equalizer (Reflected Spectrum)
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
