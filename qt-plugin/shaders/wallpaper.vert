#version 440

layout(location = 0) in vec4 qt_VertexPosition;
layout(location = 1) in vec2 qt_VertexTexCoord;
layout(location = 0) out vec2 vTexCoord;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec4 params0;  // x = opacity, y = progress, z = transitionType, w = angle
    vec4 sizes0;   // xy = dstSize, zw = currSize
    vec4 sizes1;   // xy = prevSize, z = currFit, w = prevFit
    vec4 flags;    // x = hasPrev, y = currFmt, z = prevFmt, w = packedColorFlags
    vec4 fx;       // x = effectMask, y = effectIntensity, z = timeSec, w = audioPresence
    vec4 audio0;   // bands 0..3
    vec4 audio1;   // bands 4..7
    vec4 audio2;   // bands 8..11
    vec4 audio3;   // bands 12..15
    vec4 peaks0;   // peaks 0..3
    vec4 peaks1;   // peaks 4..7
    vec4 peaks2;   // peaks 8..11
    vec4 peaks3;   // peaks 12..15
    vec4 mouse;    // x = mouseX, y = mouseY, z = mouseVel, w = parallaxStrength
    vec4 ovParams; // x = hasOverlay, y = ovFmt, z = ovBlend, w = ovOpacity
    vec4 ovSizes;  // xy = ovSize, z = ovFit, w = ovColorFlags
    vec4 viz;      // x = eqOpacity, y = circleOpacity, z = vizApplyFx, w = eqOffsetPx
    vec4 pal0;     // rgb = accent1, w = vizColorMode
    vec4 pal1;     // rgb = accent2, w = circleScale
    vec4 pal2;     // rgb = customColor, w = eqScale
    vec4 pal3;     // x = circleX, y = circleY, z = circleStyle, w = shockwavePhase
    vec4 eqParams; // x = eqStyle, y = eqMirror, z = nightDim, w = weatherOpacity
    vec4 eqColor;  // rgb = eqCustomColor, w = eqColorMode
    vec4 weather;  // x = weatherMode (0..5), y = weatherIntensity, z = windNorm, w = isDay
    vec4 fxP[15];  // Per-effect 4-parameter blocks for the 15 visual GPU effects
    vec4 vizTune0; // x = circleAmp, y = circleRotSpeed, z = circleThickness, w = circleGlow
    vec4 vizTune1; // x = eqDensity, y = eqBarWidth, z = eqGlow, w = eqShowPeaks
    vec4 fxAudio;  // x = fxAudioMask (bits 0..13), y = fxAudioStrength (0..2), z = kickPulse, w = highPulse
    vec4 gfx0;     // x = antiAliasing (0..2), y = postProcessing (0..2), z = lightingMode (0..2), w = reflectionMode (0..2)
    vec4 gfx1;     // x = graphicsStrength (0.1..1.5), yzw = reserved
    vec4 blurCfg;  // x = blurMode (0..2), y = blurStrength (0..1), z = blurRadius (0.4..3.0), w = reserved
    vec4 vigCfg;     // x = vignetteEnabled (0/1), y = vignetteStrength, z = vignetteRadius, w = vignetteSoftness
    vec4 vigColor;   // rgb = vignetteColor, w = vignetteMode (0..5)
    vec4 userParams; // Custom GLSL script @param slots 0..3
    vec4 circleShape;// x = sides (3..12), y = morph (-1..1), z = aspect (0.4..2.2), w = angleRad
    vec4 eqShape0;   // x = mode (0..4), y = curve (-1..1), z = tiltRad, w = width (0.25..1.0)
    vec4 eqShape1;   // x = offsetX (-0.45..0.45), yzw = reserved
} ubuf;

void main() {
    vTexCoord = qt_VertexTexCoord;
    gl_Position = ubuf.qt_Matrix * qt_VertexPosition;
}
