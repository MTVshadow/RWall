// @name Neon Spectrum Ring (360° Audio Circle)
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
