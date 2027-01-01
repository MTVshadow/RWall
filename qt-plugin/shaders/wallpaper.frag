#version 440

layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 fragColor;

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

layout(binding = 1) uniform sampler2D texCurr0;
layout(binding = 2) uniform sampler2D texPrev0;
layout(binding = 3) uniform sampler2D texCurrU;
layout(binding = 4) uniform sampler2D texCurrV;
layout(binding = 5) uniform sampler2D texPrevU;
layout(binding = 6) uniform sampler2D texPrevV;
layout(binding = 7) uniform sampler2D texOv0;
layout(binding = 8) uniform sampler2D texOvU;
layout(binding = 9) uniform sampler2D texOvV;

float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

bool hasEffectBit(float mask, float bitVal) {
    return mod(floor((mask + 0.5) / bitVal), 2.0) > 0.5;
}

vec3 hueToRgb(float h) {
    vec3 k = fract(vec3(h) + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0));
    return clamp(abs(k * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

vec2 computeFitUv(vec2 uv, vec2 dstSize, vec2 srcSize, float fitMode) {
    vec2 dst = max(dstSize, vec2(1.0));
    vec2 src = max(srcSize, vec2(1.0));
    float dstAspect = dst.x / dst.y;
    float srcAspect = src.x / src.y;

    if (fitMode < 0.5) {
        vec2 scale = vec2(1.0);
        if (srcAspect > dstAspect) {
            scale.x = dstAspect / srcAspect;
        } else {
            scale.y = srcAspect / dstAspect;
        }
        return (uv - 0.5) * scale + 0.5;
    } else if (fitMode < 1.5) {
        vec2 scale = vec2(1.0);
        if (srcAspect > dstAspect) {
            scale.y = srcAspect / dstAspect;
        } else {
            scale.x = dstAspect / srcAspect;
        }
        return (uv - 0.5) * scale + 0.5;
    } else if (fitMode < 2.5) {
        return uv;
    } else {
        vec2 scale = dst / src;
        return (uv - 0.5) * scale + 0.5;
    }
}

vec3 yuvToRgb(float yRaw, float uRaw, float vRaw, float colorFlags) {
    float fullRange = mod(colorFlags, 2.0);
    float bt601 = mod(floor(colorFlags / 2.0), 2.0);

    float y;
    float u;
    float v;
    if (fullRange > 0.5) {
        y = yRaw;
        u = uRaw - 0.5;
        v = vRaw - 0.5;
    } else {
        y = (yRaw - 0.0627451) * 1.1643836;
        u = (uRaw - 0.5019608) * 1.1383929;
        v = (vRaw - 0.5019608) * 1.1383929;
    }

    vec3 rgb;
    if (bt601 > 0.5) {
        rgb.r = y + 1.402000 * v;
        rgb.g = y - 0.344136 * u - 0.714136 * v;
        rgb.b = y + 1.772000 * u;
    } else {
        rgb.r = y + 1.574800 * v;
        rgb.g = y - 0.187324 * u - 0.468124 * v;
        rgb.b = y + 1.855600 * u;
    }
    return clamp(rgb, 0.0, 1.0);
}

vec4 sampleMedia(
    sampler2D tex0,
    sampler2D texU,
    sampler2D texV,
    vec2 uv,
    vec2 dstSize,
    vec2 srcSize,
    float fitMode,
    float fmt,
    float colorFlags,
    float transformFlags
) {
    vec2 fuv;
    if (transformFlags < 0.5) {
        fuv = computeFitUv(uv, dstSize, srcSize, fitMode);
        if (fuv.x < 0.0 || fuv.x > 1.0 || fuv.y < 0.0 || fuv.y > 1.0) {
            return vec4(0.05, 0.05, 0.07, 1.0);
        }
    } else {
        float flipX = mod(transformFlags, 2.0);
        float flipY = mod(floor(transformFlags / 2.0), 2.0);
        float rot90 = mod(floor(transformFlags / 4.0), 4.0);
        vec2 effSrcSize = ((rot90 > 0.5 && rot90 < 1.5) || (rot90 > 2.5))
            ? vec2(srcSize.y, srcSize.x)
            : srcSize;
        fuv = computeFitUv(uv, dstSize, effSrcSize, fitMode);
        if (fuv.x < 0.0 || fuv.x > 1.0 || fuv.y < 0.0 || fuv.y > 1.0) {
            return vec4(0.05, 0.05, 0.07, 1.0);
        }
        if (flipX > 0.5) fuv.x = 1.0 - fuv.x;
        if (flipY > 0.5) fuv.y = 1.0 - fuv.y;
        if (rot90 > 0.5 && rot90 < 1.5) {
            fuv = vec2(fuv.y, 1.0 - fuv.x);
        } else if (rot90 > 1.5 && rot90 < 2.5) {
            fuv = vec2(1.0 - fuv.x, 1.0 - fuv.y);
        } else if (rot90 > 2.5) {
            fuv = vec2(1.0 - fuv.y, fuv.x);
        }
    }
    if (fmt > 1.5) {
        // Native NV12: Y in R8 (tex0.r) + interleaved UV in RG8 (texU.rg) — only 2 texture fetches!
        float y = texture(tex0, fuv).r;
        vec2 uvChroma = texture(texU, fuv).rg;
        return vec4(yuvToRgb(y, uvChroma.x, uvChroma.y, colorFlags), 1.0);
    }
    if (fmt > 0.5) {
        float y = texture(tex0, fuv).r;
        float u = texture(texU, fuv).r;
        float v = texture(texV, fuv).r;
        return vec4(yuvToRgb(y, u, v, colorFlags), 1.0);
    }
    return texture(tex0, fuv);
}

float easeInOutCubic(float t) {
    return t < 0.5 ? 4.0 * t * t * t : 1.0 - pow(-2.0 * t + 2.0, 3.0) / 2.0;
}

float sample16(vec4 v0, vec4 v1, vec4 v2, vec4 v3, float pos01) {
    float idx = clamp(pos01, 0.0, 1.0) * 15.0;
    float i0 = floor(idx);
    float f = fract(idx);
    // Smoothstep interpolation avoids sharp linear kinks between adjacent FFT bands
    float s = f * f * (3.0 - 2.0 * f);

    // Binary tree lookup (max 4 comparisons instead of 15 linear branches)
    if (i0 < 7.5) {
        if (i0 < 3.5) {
            if (i0 < 1.5) return (i0 < 0.5) ? mix(v0.x, v0.y, s) : mix(v0.y, v0.z, s);
            return (i0 < 2.5) ? mix(v0.z, v0.w, s) : mix(v0.w, v1.x, s);
        } else {
            if (i0 < 5.5) return (i0 < 4.5) ? mix(v1.x, v1.y, s) : mix(v1.y, v1.z, s);
            return (i0 < 6.5) ? mix(v1.z, v1.w, s) : mix(v1.w, v2.x, s);
        }
    } else {
        if (i0 < 11.5) {
            if (i0 < 9.5) return (i0 < 8.5) ? mix(v2.x, v2.y, s) : mix(v2.y, v2.z, s);
            return (i0 < 10.5) ? mix(v2.z, v2.w, s) : mix(v2.w, v3.x, s);
        } else {
            if (i0 < 13.5) return (i0 < 12.5) ? mix(v3.x, v3.y, s) : mix(v3.y, v3.z, s);
            return mix(v3.z, v3.w, s);
        }
    }
}

float sampleAudioBand(float pos01) {
    return sample16(ubuf.audio0, ubuf.audio1, ubuf.audio2, ubuf.audio3, pos01);
}

float sampleAudioPeak(float pos01) {
    return sample16(ubuf.peaks0, ubuf.peaks1, ubuf.peaks2, ubuf.peaks3, pos01);
}

vec3 vizPaletteColor(float t, float timeSec, bool isCircle) {
    float mode = isCircle ? ubuf.pal0.w : ubuf.eqColor.w;
    if (mode < 0.5) {
        return isCircle
            ? vec3(0.97, 0.98, 1.0)
            : mix(vec3(0.84, 0.96, 1.0), vec3(0.95, 0.87, 1.0), clamp(t, 0.0, 1.0));
    }
    if (mode < 1.5) {
        return mix(ubuf.pal0.rgb, ubuf.pal1.rgb, clamp(t, 0.0, 1.0));
    }
    if (mode < 2.5) {
        vec3 customRgb = isCircle ? ubuf.pal2.rgb : ubuf.eqColor.rgb;
        return mix(customRgb, min(customRgb * 1.25 + vec3(0.12), vec3(1.0)), clamp(t * 0.5, 0.0, 1.0));
    }
    return 0.58 + 0.42 * cos(6.2831853 * (t + timeSec * 0.09 + vec3(0.0, 0.33, 0.67)));
}

vec3 composeAudioViz(vec3 rgb, vec2 vizUv) {
    float audioPresence = clamp(ubuf.fx.w, 0.0, 1.0);
    float effectMask = ubuf.fx.x;
    float intensity = clamp(ubuf.fx.y, 0.0, 1.0);
    if (audioPresence <= 0.002 || effectMask < 0.5 || intensity <= 0.001) {
        return rgb;
    }

    bool fxVisualizer = hasEffectBit(effectMask, 16384.0);
    bool fxCircle     = hasEffectBit(effectMask, 32768.0);
    if (!fxVisualizer && !fxCircle) {
        return rgb;
    }

    float timeSec = ubuf.fx.z;
    vec2 dstSize = max(ubuf.sizes0.xy, vec2(1.0));
    float aspect = dstSize.x / dstSize.y;
    float eqOpacity = clamp(ubuf.viz.x, 0.0, 1.0);
    float circleOpacity = clamp(ubuf.viz.y, 0.0, 1.0);

    float audioBass = (ubuf.audio0.x * 0.30 + ubuf.audio0.y * 0.35 + ubuf.audio0.z * 0.25 + ubuf.audio0.w * 0.10) * audioPresence;
    float audioMid  = (ubuf.audio1.x + ubuf.audio1.y + ubuf.audio1.z + ubuf.audio1.w + ubuf.audio2.x + ubuf.audio2.y) * 0.1667 * audioPresence;
    float audioHigh = (ubuf.audio2.z + ubuf.audio2.w + ubuf.audio3.x + ubuf.audio3.y + ubuf.audio3.z + ubuf.audio3.w) * 0.1667 * audioPresence;

    // Bottom Equalizer (16-band real FFT + Peak Hold, 12 selectable styles, taskbar offset, mirror & soft corners)
    if (fxVisualizer && eqOpacity > 0.002) {
        float eqScale = clamp(ubuf.pal2.w > 0.01 ? ubuf.pal2.w : 1.0, 0.3, 3.0);
        float eqStyle = ubuf.eqParams.x;
        bool eqMirror = ubuf.eqParams.y > 0.5;
        float eqDensity = clamp(ubuf.vizTune1.x > 0.05 ? ubuf.vizTune1.x : 1.0, 0.5, 2.0);
        float eqBarW    = clamp(ubuf.vizTune1.y > 0.05 ? ubuf.vizTune1.y : 1.0, 0.4, 1.8);
        float eqGlow    = clamp(ubuf.vizTune1.z, 0.0, 2.5);
        bool eqPeaks    = ubuf.vizTune1.w > 0.5;
        float offsetUv = clamp(ubuf.viz.w / dstSize.y, 0.0, 0.35);
        float pxY = 1.0 / dstSize.y;

        // Real-time parametric Equalizer Shape Constructor (works across ALL 13 styles!)
        float eqShapeMode = floor(ubuf.eqShape0.x + 0.5);
        float eqCurve     = clamp(ubuf.eqShape0.y, -1.0, 1.0);
        float eqTilt      = clamp(ubuf.eqShape0.z, -0.786, 0.786);
        float eqWidth     = clamp(ubuf.eqShape0.w > 0.05 ? ubuf.eqShape0.w : 1.0, 0.25, 1.0);
        float eqOffX      = clamp(ubuf.eqShape1.x, -0.45, 0.45);

        float baseYScreen = 1.0 - offsetUv;
        vec2 eqRel = vec2(vizUv.x - (0.5 + eqOffX), vizUv.y - baseYScreen);
        if (abs(eqTilt) > 0.001) {
            vec2 pA = vec2(eqRel.x * aspect, eqRel.y);
            float ct = cos(-eqTilt);
            float st = sin(-eqTilt);
            vec2 pR = vec2(pA.x * ct - pA.y * st, pA.x * st + pA.y * ct);
            eqRel = vec2(pR.x / aspect, pR.y);
        }
        float eqUvX = eqRel.x / eqWidth + 0.5;
        float eqU = eqUvX * 2.0 - 1.0;
        float eqCurveLift = 0.0;
        float eqPerspScale = 1.0;
        if (abs(eqCurve) > 0.002) {
            if (eqShapeMode < 0.5) {
                // 0: Arc / Dome / Smile
                eqCurveLift = (1.0 - eqU * eqU) * eqCurve * 0.22;
            } else if (eqShapeMode < 1.5) {
                // 1: Wedge / V / Roof
                eqCurveLift = (1.0 - abs(eqU)) * eqCurve * 0.24;
            } else if (eqShapeMode < 2.5) {
                // 2: S-Wave (Sinusoid)
                eqCurveLift = sin(eqU * 3.14159265) * eqCurve * 0.14;
            } else if (eqShapeMode < 3.5) {
                // 3: 3D Perspective / Trapezoid
                float z = clamp(1.0 + eqU * eqCurve * 0.55, 0.35, 2.2);
                eqUvX = clamp(0.5 + (eqUvX - 0.5) / mix(1.0, z, 0.45), -0.05, 1.05);
                eqPerspScale = mix(1.0, 1.0 / z, 0.65);
                eqCurveLift = (1.0 - z) * 0.08;
            } else {
                // 4: Cyberpunk Zigzag (3 peaks)
                float zt = abs(fract(clamp(eqUvX, 0.0, 1.0) * 3.0) * 2.0 - 1.0);
                eqCurveLift = (zt - 0.5) * eqCurve * 0.18;
            }
        }
        float yFromBase = (-eqRel.y - eqCurveLift) / max(eqPerspScale, 0.35);

        // Soft margin fade on outer 3% left & right edges so desktop corner icons stay clean
        float edgeFade = smoothstep(0.005, 0.045, eqUvX) * smoothstep(0.005, 0.045, 1.0 - eqUvX);
        float allowBelow = (eqStyle > 3.5 && eqStyle < 4.5) ? -0.095 * eqScale : -0.004;
        float heightGain = eqScale * (0.45 + 0.65 * intensity) * audioPresence;

        // STYLE 12: Center Horizon Pulse Line (`-^--^_-O-^-^---`) — runs horizontally along circle midline
        // and cleanly breaks around the Audio Circle (including morphed polygons/stars)!
        if (eqStyle > 11.5) {
            vec2 cPos = clamp(ubuf.pal3.xy, vec2(0.05), vec2(0.95));
            float lineY = clamp(cPos.y - offsetUv * 0.5, 0.08, 0.92);
            vec2 hRel = vec2(vizUv.x - (cPos.x + eqOffX), vizUv.y - lineY);
            if (abs(eqTilt) > 0.001) {
                vec2 pA = vec2(hRel.x * aspect, hRel.y);
                float ct = cos(-eqTilt);
                float st = sin(-eqTilt);
                vec2 pR = vec2(pA.x * ct - pA.y * st, pA.x * st + pA.y * ct);
                hRel = vec2(pR.x / aspect, pR.y);
            }
            float hUvX = hRel.x / eqWidth + 0.5;
            float hU = hUvX * 2.0 - 1.0;
            float hLift = 0.0;
            if (abs(eqCurve) > 0.002) {
                if (eqShapeMode < 0.5) hLift = (1.0 - hU * hU) * eqCurve * 0.18;
                else if (eqShapeMode < 1.5) hLift = (1.0 - abs(hU)) * eqCurve * 0.20;
                else if (eqShapeMode < 2.5) hLift = sin(hU * 3.14159265) * eqCurve * 0.14;
                else if (eqShapeMode < 3.5) hLift = -hU * eqCurve * 0.10;
                else hLift = (abs(fract(clamp(hUvX, 0.0, 1.0) * 3.0) * 2.0 - 1.0) - 0.5) * eqCurve * 0.16;
            }
            float dy = hRel.y + hLift;
            float hEdgeFade = smoothstep(0.005, 0.045, hUvX) * smoothstep(0.005, 0.045, 1.0 - hUvX);
            float maxBandH = 0.145 * heightGain + 0.068 * sqrt(eqScale);

            if (abs(dy) <= maxBandH && hEdgeFade > 0.001) {
                float outsideMask = 1.0;
                float joinTaper = 1.0;
                if (fxCircle && circleOpacity > 0.002) {
                    float cScale = clamp(ubuf.pal1.w, 0.35, 2.2);
                    float cAmp = clamp(ubuf.vizTune0.x > 0.05 ? ubuf.vizTune0.x : 1.0, 0.2, 2.5);
                    float kickPump = audioBass * 0.036 * (0.45 + 0.80 * intensity) * cAmp * audioPresence * cScale;
                    float holeR = (0.160 * cScale + kickPump) + 0.022 * cScale;
                    vec2 hp = (vizUv - cPos) * vec2(aspect, 1.0);
                    float hcAng = ubuf.circleShape.w;
                    if (abs(hcAng) > 0.001) {
                        float cs = cos(-hcAng), sn = sin(-hcAng);
                        hp = vec2(hp.x * cs - hp.y * sn, hp.x * sn + hp.y * cs);
                    }
                    float hcAsp = clamp(ubuf.circleShape.z > 0.05 ? ubuf.circleShape.z : 1.0, 0.4, 2.2);
                    hp.x /= hcAsp;
                    float distFromC = length(hp);
                    float hcMorph = clamp(ubuf.circleShape.y, -1.0, 1.0);
                    if (abs(hcMorph) > 0.002) {
                        float hcSides = clamp(ubuf.circleShape.x > 1.5 ? floor(ubuf.circleShape.x + 0.5) : 6.0, 3.0, 12.0);
                        float hcRot = clamp(ubuf.vizTune0.y, -2.5, 2.5);
                        float sec = 6.2831853 / hcSides;
                        float la = mod(atan(hp.y, hp.x) - timeSec * hcRot + 1.5707963, sec) - sec * 0.5;
                        if (hcMorph > 0.0) {
                            float ch = cos(sec * 0.5);
                            distFromC *= mix(1.0, (cos(la) / max(ch, 0.15)) * mix(1.0, ch, 0.40), hcMorph);
                        } else {
                            float t = abs(la) / (sec * 0.5);
                            float sr = mix(0.50, 1.32, pow(t, 1.65));
                            distFromC *= mix(1.0, 1.0 / sr, -hcMorph);
                        }
                    }
                    outsideMask = smoothstep(holeR - 0.006 * cScale, holeR + 0.022 * cScale, distFromC);
                    joinTaper = smoothstep(holeR, holeR + 0.075 * cScale, distFromC);
                }

                if (outsideMask > 0.001) {
                    float eqAlphaBase = hEdgeFade * outsideMask * eqOpacity * audioPresence;

                    float dxFromC = hUvX - 0.5;
                    float distX = abs(dxFromC);
                    float samplePos = eqMirror
                        ? clamp(distX * 2.0, 0.0, 1.0)
                        : clamp(hUvX, 0.0, 1.0);
                    float spec = sampleAudioBand(samplePos);
                    float peak = max(spec, sampleAudioPeak(samplePos));

                    // Calm down gently near the far left/right edges into a clean horizontal string `---`
                    float outerTaper = smoothstep(0.015, 0.14, hUvX) * smoothstep(0.015, 0.14, 1.0 - hUvX);

                    float freq = 22.0 * eqDensity;
                    float travel = distX * freq - timeSec * 8.5;
                    float asym = eqMirror ? 0.0 : (dxFromC >= 0.0 ? 0.0 : 1.85);
                    float w1 = sin(travel + asym);
                    float w2 = sin(travel * 2.13 - timeSec * 4.2 + asym * 0.7) * 0.55;
                    float w3 = cos(travel * 3.67 + timeSec * 6.5 - asym * 1.1) * 0.28;
                    float rawShape = (w1 + w2 + w3) * 0.58;
                    float spiky = sign(rawShape) * pow(abs(rawShape), 1.35);

                    float waveAmp = (0.002 + spec * 0.088 + audioBass * 0.016) * heightGain * joinTaper * outerTaper;
                    float yMain = spiky * waveAmp;
                    float yEcho = (sin(travel * 1.45 - timeSec * 5.5 + 1.2 + asym) * 0.72
                                 + cos(travel * 2.85 + timeSec * 4.8) * 0.34) * waveAmp * 0.58;

                    float stroke = max(pxY * 1.85 * eqBarW, 0.0015 * eqBarW);
                    float dMain = abs(dy - yMain);
                    float dEcho = abs(dy - yEcho);

                    float lineMain = 1.0 - smoothstep(stroke * 0.40, stroke * 1.65, dMain);
                    float lineEcho = (1.0 - smoothstep(stroke * 0.35, stroke * 1.45, dEcho)) * 0.52;
                    float glowMain = exp(-dMain * (76.0 / sqrt(eqScale))) * (0.38 + 0.65 * peak) * eqGlow;
                    float glowEcho = exp(-dEcho * (90.0 / sqrt(eqScale))) * (0.20 + 0.35 * spec) * eqGlow;

                    // Subtle translucent energy ribbon between baseline and main wave
                    float loY = min(0.0, yMain);
                    float hiY = max(0.0, yMain);
                    float ribbon = smoothstep(loY - pxY, loY + pxY, dy)
                                 * smoothstep(hiY + pxY, hiY - pxY, dy)
                                 * (0.12 + 0.14 * spec);

                    vec3 colMain = vizPaletteColor(samplePos, timeSec, false);
                    vec3 colEcho = vizPaletteColor(1.0 - samplePos, timeSec + 0.9, false);
                    vec3 coreCol = mix(colMain, vec3(1.0), 0.62);

                    rgb = mix(rgb, colMain, clamp(ribbon, 0.0, 1.0) * eqAlphaBase);
                    rgb = mix(rgb, mix(colEcho, vec3(1.0), 0.35), clamp(lineEcho, 0.0, 1.0) * eqAlphaBase);
                    rgb = mix(rgb, coreCol, clamp(lineMain, 0.0, 1.0) * eqAlphaBase);
                    rgb += (colMain * glowMain + colEcho * glowEcho) * eqAlphaBase;
                }
            }
        } else if (yFromBase >= allowBelow
                   && yFromBase <= (0.185 * heightGain + 0.095 * sqrt(eqScale) + 0.055 * eqScale)
                   && edgeFade > 0.001) {
            float eqAlphaBase = edgeFade * eqOpacity * audioPresence;

            if (eqStyle < 1.5 || (eqStyle > 2.5 && eqStyle < 3.5) || (eqStyle > 6.5 && eqStyle < 7.5) || (eqStyle > 10.5 && eqStyle < 11.5)) {
                // STYLE 0: Bars + Peak Hold | STYLE 1: Retro LED | STYLE 3: Classic Wide Bars (old style)
                // STYLE 7: 16 Studio Blocks | STYLE 11: 128 Hi-Res Laser Needles
                bool isLed     = (eqStyle > 0.5 && eqStyle < 1.5);
                bool isClassic = (eqStyle > 2.5 && eqStyle < 3.5);
                bool isBlocks  = (eqStyle > 6.5 && eqStyle < 7.5);
                bool isNeedles = (eqStyle > 10.5 && eqStyle < 11.5);

                float baseCount = isBlocks ? 16.0 : (isClassic ? 56.0 : (isNeedles ? 128.0 : 64.0));
                float barCount = max(8.0, floor(baseCount * eqDensity + 0.5));
                float barX = eqUvX * barCount;
                float barIdx = floor(barX);
                float barLocal = fract(barX);
                float normX = (barIdx + 0.5) / barCount;
                float samplePos = eqMirror ? abs(normX * 2.0 - 1.0) : normX;

                float band = sampleAudioBand(samplePos);
                float peak = max(band, sampleAudioPeak(samplePos));
                float barHeight = (0.003 + clamp(band * 0.110, 0.0, 0.135)) * heightGain;
                float peakHeight = (0.003 + clamp(peak * 0.110, 0.0, 0.135)) * heightGain;

                float halfW = clamp((isBlocks ? 0.37 : (isClassic ? 0.30 : (isNeedles ? 0.16 : 0.25))) * eqBarW, 0.06, 0.47);
                float distX = abs(barLocal - 0.5);
                float inBarX = 1.0 - smoothstep(halfW - 0.05, halfW + 0.03, distX);
                float aboveBase = smoothstep(-0.0015, 0.0015, yFromBase);

                float topEdge = barHeight;
                if (!isClassic && !isBlocks) {
                    float barWUv = (2.0 * halfW) / barCount;
                    float capRad = min(barWUv * 0.5 * aspect, barHeight * 0.5);
                    float dxCap = max(0.0, distX / max(halfW, 0.01));
                    float capDrop = capRad * (1.0 - sqrt(max(0.0, 1.0 - min(dxCap * dxCap, 1.0))));
                    topEdge = barHeight - capDrop * 0.65;
                }

                float inBarY = smoothstep(topEdge + 0.0025, topEdge - 0.0015, yFromBase) * aboveBase;
                float barMask = inBarX * inBarY;

                if (isLed) {
                    float segStep = 0.0095 * sqrt(eqScale);
                    float segLocal = fract(yFromBase / segStep);
                    barMask *= smoothstep(0.08, 0.18, segLocal) * smoothstep(0.92, 0.80, segLocal);
                } else if (isBlocks) {
                    // Subtle studio meter horizontal divider ticks
                    float tickStep = 0.014 * sqrt(eqScale);
                    float tickLocal = fract(yFromBase / tickStep);
                    barMask *= 0.84 + 0.16 * smoothstep(0.0, 0.12, tickLocal) * smoothstep(1.0, 0.88, tickLocal);
                }

                vec3 baseCol = vizPaletteColor(samplePos, timeSec, false);
                vec3 tipCol = mix(baseCol, vec3(1.0), 0.58);
                float heightFrac = clamp(yFromBase / max(barHeight, 0.001), 0.0, 1.0);
                vec3 barCol = mix(baseCol, tipCol, heightFrac * 0.65);

                float glow = exp(-max(0.0, yFromBase - barHeight) * (56.0 / sqrt(eqScale)))
                             * (isClassic ? 1.0 : inBarX) * band * (isNeedles ? 0.36 : 0.26) * eqGlow * eqAlphaBase;
                rgb = mix(rgb, barCol, clamp(barMask, 0.0, 1.0) * eqAlphaBase);

                if (!isClassic && eqPeaks) {
                    float capThick = max(pxY * (isBlocks ? 3.2 : 2.3), 0.0022);
                    float peakY = max(peakHeight, barHeight + capThick * 1.3);
                    float inPeak = inBarX
                                 * smoothstep(capThick, capThick * 0.35, abs(yFromBase - peakY))
                                 * smoothstep(0.006, 0.014, peakHeight);
                    rgb = mix(rgb, tipCol, clamp(inPeak * 0.94, 0.0, 1.0) * eqAlphaBase);
                }
                rgb += barCol * glow;
            } else if (eqStyle < 2.5) {
                // STYLE 2: Smooth Neon Wave (continuous spline ridge + translucent gradient fill)
                float samplePos = eqMirror ? abs(eqUvX * 2.0 - 1.0) : eqUvX;
                float band = sampleAudioBand(samplePos);
                float waveH = (0.004 + clamp(band * 0.112, 0.0, 0.135)) * heightGain;

                float inFill = smoothstep(waveH + pxY * 1.5, waveH - pxY * 1.5, yFromBase)
                             * smoothstep(-0.002, 0.002, yFromBase);
                float grad = clamp(yFromBase / max(waveH, 0.001), 0.0, 1.0);
                float ridge = 1.0 - smoothstep(pxY * 1.2 * eqBarW, pxY * 3.2 * eqBarW, abs(yFromBase - waveH));
                float halo = exp(-abs(yFromBase - waveH) * (58.0 / sqrt(eqScale))) * band * 0.35 * eqGlow;

                vec3 baseCol = vizPaletteColor(samplePos, timeSec, false);
                vec3 ridgeCol = mix(baseCol, vec3(1.0), 0.62);
                float fillAlpha = inFill * (0.14 + 0.52 * grad * grad);
                float totalAlpha = clamp(max(fillAlpha, ridge * 0.96), 0.0, 1.0) * eqAlphaBase;
                vec3 col = mix(baseCol, ridgeCol, max(ridge, grad * 0.45));
                rgb = mix(rgb, col, totalAlpha) + ridgeCol * (halo * eqAlphaBase);
            } else if (eqStyle < 4.5) {
                // STYLE 4: Double Vertical Reflection (bars up + watery mirrored reflection below baseline)
                float barCount = 60.0;
                float barX = eqUvX * barCount;
                float barIdx = floor(barX);
                float barLocal = fract(barX);
                float normX = (barIdx + 0.5) / barCount;
                float samplePos = eqMirror ? abs(normX * 2.0 - 1.0) : normX;

                float band = sampleAudioBand(samplePos);
                float barH = (0.003 + clamp(band * 0.100, 0.0, 0.125)) * heightGain;
                float reflH = barH * 0.52;

                float halfW = 0.26;
                float inBarX = 1.0 - smoothstep(halfW - 0.05, halfW + 0.03, abs(barLocal - 0.5));
                float upMask = inBarX * smoothstep(-0.0015, 0.0015, yFromBase)
                             * smoothstep(barH + 0.002, barH - 0.002, yFromBase);
                float downMask = inBarX * smoothstep(0.0015, -0.0015, yFromBase)
                               * smoothstep(reflH + 0.002, reflH - 0.002, -yFromBase);
                float downFade = clamp(1.0 - (-yFromBase) / max(reflH, 0.001), 0.0, 1.0) * 0.45;
                float horizon = 1.0 - smoothstep(pxY * 0.8, pxY * 2.2, abs(yFromBase));

                vec3 baseCol = vizPaletteColor(samplePos, timeSec, false);
                vec3 tipCol = mix(baseCol, vec3(1.0), 0.55);
                float upFrac = clamp(yFromBase / max(barH, 0.001), 0.0, 1.0);
                vec3 col = mix(baseCol, tipCol, upFrac * 0.6);

                float alpha = clamp(max(upMask, max(downMask * downFade, horizon * 0.35)), 0.0, 1.0) * eqAlphaBase;
                rgb = mix(rgb, col, alpha);
            } else if (eqStyle < 5.5) {
                // STYLE 5: Floating Light Beads / Dots (minimalist glowing orbs + peak dots)
                float barCount = 52.0;
                float barX = eqUvX * barCount;
                float barIdx = floor(barX);
                float barLocal = fract(barX);
                float normX = (barIdx + 0.5) / barCount;
                float samplePos = eqMirror ? abs(normX * 2.0 - 1.0) : normX;

                float band = sampleAudioBand(samplePos);
                float peak = max(band, sampleAudioPeak(samplePos));
                float hMain = (0.008 + clamp(band * 0.112, 0.0, 0.14)) * heightGain;
                float hPeak = (0.008 + clamp(peak * 0.112, 0.0, 0.14)) * heightGain;

                vec2 dMain = vec2((barLocal - 0.5) / barCount * aspect, yFromBase - hMain);
                vec2 dPeak = vec2((barLocal - 0.5) / barCount * aspect, yFromBase - (hPeak + 0.008));
                float rDot = 0.0048 * sqrt(eqScale);
                float mainDot = 1.0 - smoothstep(rDot * 0.55, rDot * 1.25, length(dMain));
                float peakDot = 1.0 - smoothstep(rDot * 0.30, rDot * 0.85, length(dPeak));
                float stem = (1.0 - smoothstep(0.04, 0.09, abs(barLocal - 0.5)))
                           * smoothstep(-0.001, 0.002, yFromBase)
                           * smoothstep(hMain, hMain - 0.004, yFromBase) * 0.22;
                float halo = exp(-length(dMain) * (135.0 / sqrt(eqScale))) * (0.4 + 0.6 * band);

                vec3 baseCol = vizPaletteColor(samplePos, timeSec, false);
                vec3 tipCol = mix(baseCol, vec3(1.0), 0.65);
                float a = clamp(max(mainDot, max(peakDot * 0.8, stem)), 0.0, 1.0) * eqAlphaBase;
                rgb = mix(rgb, mix(baseCol, tipCol, mainDot), a) + baseCol * (halo * 0.45 * eqAlphaBase);
            } else if (eqStyle < 6.5) {
                // STYLE 6: Double Layered Mountain Ranges (live spectrum front + peak-hold back ridge)
                float samplePos = eqMirror ? abs(eqUvX * 2.0 - 1.0) : eqUvX;
                float band = sampleAudioBand(samplePos);
                float peak = max(band, sampleAudioPeak(samplePos));
                float hFront = (0.004 + clamp(band * 0.108, 0.0, 0.135)) * heightGain;
                float hBack  = (0.006 + clamp(peak * 0.122, 0.0, 0.155)) * heightGain;

                float aboveBase = smoothstep(-0.002, 0.002, yFromBase);
                float backFill = smoothstep(hBack + pxY * 2.0, hBack - pxY * 2.0, yFromBase) * aboveBase;
                float frontFill = smoothstep(hFront + pxY * 1.5, hFront - pxY * 1.5, yFromBase) * aboveBase;
                float backLine = 1.0 - smoothstep(pxY * 1.0, pxY * 2.5, abs(yFromBase - hBack));
                float frontLine = 1.0 - smoothstep(pxY * 1.2, pxY * 3.0, abs(yFromBase - hFront));

                vec3 col1 = vizPaletteColor(samplePos, timeSec, false);
                vec3 col2 = vizPaletteColor(1.0 - samplePos, timeSec + 1.5, false);
                rgb = mix(rgb, col2 * 0.75, clamp(backFill * 0.28 + backLine * 0.65, 0.0, 1.0) * eqAlphaBase);
                rgb = mix(rgb, mix(col1, vec3(1.0), frontLine * 0.65),
                          clamp(frontFill * 0.62 + frontLine * 0.96, 0.0, 1.0) * eqAlphaBase);
            } else if (eqStyle < 8.5) {
                // STYLE 8: Cyber Synthwave Grid Horizon (horizontal perspective laser lines + glowing pillars)
                float samplePos = eqMirror ? abs(eqUvX * 2.0 - 1.0) : eqUvX;
                float band = sampleAudioBand(samplePos);
                float hGrid = (0.006 + clamp(band * 0.118, 0.0, 0.145)) * heightGain;

                float inZone = smoothstep(-0.001, 0.002, yFromBase)
                             * smoothstep(hGrid + 0.003, hGrid - 0.002, yFromBase);
                float hLine = 1.0 - smoothstep(0.08, 0.22, abs(fract(yFromBase * (95.0 / sqrt(eqScale))) - 0.5));
                float vLine = 1.0 - smoothstep(0.06, 0.16, abs(fract(eqUvX * 48.0) - 0.5));
                float gridNet = max(hLine * 0.85, vLine * 0.75) * inZone;
                float topLaser = 1.0 - smoothstep(pxY * 1.0, pxY * 2.8, abs(yFromBase - hGrid));

                vec3 baseCol = vizPaletteColor(samplePos, timeSec, false);
                vec3 hotCol = mix(baseCol, vec3(1.0), 0.7);
                float a = clamp(max(gridNet + inZone * 0.16, topLaser * 0.98), 0.0, 1.0) * eqAlphaBase;
                rgb = mix(rgb, mix(baseCol, hotCol, topLaser), a)
                    + hotCol * (exp(-abs(yFromBase - hGrid) * 65.0) * 0.30 * eqAlphaBase);
            } else if (eqStyle < 9.5) {
                // STYLE 9: Dual Neon Oscilloscope (two intertwined luminous waveform ribbons)
                float samplePos = eqMirror ? abs(eqUvX * 2.0 - 1.0) : eqUvX;
                float band = sampleAudioBand(samplePos);
                float midY = 0.055 * eqScale;
                float wAmp = (0.006 + band * 0.055) * heightGain;
                float yA = midY + sin(eqUvX * 38.0 + timeSec * 12.0) * wAmp
                         + cos(eqUvX * 19.0 - timeSec * 7.5) * wAmp * 0.45;
                float yB = midY + cos(eqUvX * 32.0 - timeSec * 10.5 + 1.4) * wAmp * 0.85
                         + sin(eqUvX * 15.0 + timeSec * 6.0) * wAmp * 0.40;

                float stroke = max(pxY * 2.2, 0.0020);
                float lineA = 1.0 - smoothstep(stroke * 0.4, stroke * 1.6, abs(yFromBase - yA));
                float lineB = 1.0 - smoothstep(stroke * 0.4, stroke * 1.6, abs(yFromBase - yB));
                float glowA = exp(-abs(yFromBase - yA) * (72.0 / sqrt(eqScale))) * (0.35 + 0.5 * band);
                float glowB = exp(-abs(yFromBase - yB) * (72.0 / sqrt(eqScale))) * (0.25 + 0.4 * band);

                vec3 colA = vizPaletteColor(samplePos, timeSec, false);
                vec3 colB = vizPaletteColor(1.0 - samplePos, timeSec + 1.0, false);
                rgb = mix(rgb, mix(colA, vec3(1.0), 0.55), clamp(lineA, 0.0, 1.0) * eqAlphaBase);
                rgb = mix(rgb, mix(colB, vec3(1.0), 0.45), clamp(lineB * 0.85, 0.0, 1.0) * eqAlphaBase);
                rgb += (colA * glowA + colB * glowB) * eqAlphaBase;
            } else {
                // STYLE 10: Plasma Fire / Energy Wisps (undulating living flame tongues along bottom)
                float samplePos = eqMirror ? abs(eqUvX * 2.0 - 1.0) : eqUvX;
                float band = sampleAudioBand(samplePos);
                float wisp1 = sin(eqUvX * 46.0 + timeSec * 6.5 - yFromBase * 24.0);
                float wisp2 = cos(eqUvX * 84.0 - timeSec * 9.0 - yFromBase * 38.0);
                float turb = 0.78 + 0.22 * (wisp1 * 0.65 + wisp2 * 0.35);
                float flameH = (0.005 + clamp(band * 0.130, 0.0, 0.165)) * turb * heightGain;

                float normY = clamp(yFromBase / max(flameH, 0.001), 0.0, 1.0);
                float inFlame = smoothstep(-0.001, 0.003, yFromBase)
                              * smoothstep(1.0, 0.15, normY);
                vec3 baseCol = vizPaletteColor(samplePos, timeSec, false);
                vec3 coreCol = mix(baseCol, vec3(1.0, 0.98, 0.92), pow(1.0 - normY, 2.2) * 0.85);
                float alpha = clamp(pow(inFlame, 1.35) * (0.65 + 0.45 * band), 0.0, 1.0) * eqAlphaBase;
                rgb = mix(rgb, coreCol, alpha) + baseCol * (inFlame * 0.28 * band * eqAlphaBase);
            }
        }
    }

    // 360-degree Beat-Deformed Audio Circle (12 selectable styles + fine-tuning!)
    if (fxCircle && circleOpacity > 0.002) {
        vec2 cPos = clamp(ubuf.pal3.xy, vec2(0.05), vec2(0.95));
        float cScale = clamp(ubuf.pal1.w, 0.35, 2.2);
        float cStyle = ubuf.pal3.z;
        float shockPhase = clamp(ubuf.pal3.w, 0.0, 1.0);

        float cAmp      = clamp(ubuf.vizTune0.x > 0.05 ? ubuf.vizTune0.x : 1.0, 0.2, 2.5);
        float cRotSpeed = clamp(ubuf.vizTune0.y, -2.5, 2.5);
        float cThick    = clamp(ubuf.vizTune0.z > 0.05 ? ubuf.vizTune0.z : 1.0, 0.4, 2.2);
        float cGlow     = clamp(ubuf.vizTune0.w, 0.0, 2.5);

        vec2 p = (vizUv - cPos) * vec2(aspect, 1.0);
        // Real-time parametric Circle Shape Constructor (triangle, square, hex, star, oval — ALL 12 styles!)
        float cAngOff = ubuf.circleShape.w;
        if (abs(cAngOff) > 0.001) {
            float csA = cos(-cAngOff);
            float snA = sin(-cAngOff);
            p = vec2(p.x * csA - p.y * snA, p.x * snA + p.y * csA);
        }
        float cAsp = clamp(ubuf.circleShape.z > 0.05 ? ubuf.circleShape.z : 1.0, 0.4, 2.2);
        p.x /= cAsp;
        float rRaw = length(p);
        float cMorph = clamp(ubuf.circleShape.y, -1.0, 1.0);
        float cSides = clamp(ubuf.circleShape.x > 1.5 ? floor(ubuf.circleShape.x + 0.5) : 6.0, 3.0, 12.0);
        float ang = atan(p.y, p.x) - timeSec * cRotSpeed;
        float r = rRaw;
        if (abs(cMorph) > 0.002) {
            float sector = 6.2831853 / cSides;
            // Top vertex points straight up (-PI/2) by default
            float localA = mod(ang + 1.5707963, sector) - sector * 0.5;
            if (cMorph > 0.0) {
                float cosHalf = cos(sector * 0.5);
                // Exact regular N-gon radial field normalized to preserve comfortable visual area
                float polyFactor = (cos(localA) / max(cosHalf, 0.15)) * mix(1.0, cosHalf, 0.40);
                r = rRaw * mix(1.0, polyFactor, cMorph);
            } else {
                float t = abs(localA) / (sector * 0.5);
                float starR = mix(0.50, 1.32, pow(t, 1.65));
                r = rRaw * mix(1.0, 1.0 / starR, -cMorph);
            }
        }
        float amp = (0.45 + 0.80 * intensity) * cAmp * audioPresence;
        float kickPump = audioBass * 0.036 * amp * cScale;
        float baseR = 0.160 * cScale + kickPump;

        // Spatial annulus early-out: skips ~75-85% of screen pixels BEFORE sampleAudioBand(), sin/exp/pow!
        float maxOuter = ((cStyle > 5.5 && cStyle < 6.5) || (cStyle > 9.5 && cStyle < 10.5))
            ? (0.055 + 0.34 * max(amp, 0.5)) * cScale
            : ((cStyle > 1.5 && cStyle < 2.5 && shockPhase > 0.001)
                ? (0.24 + 0.12 * amp) * cScale
                : (0.105 + 0.16 * max(amp, 0.5)) * cScale);
        float maxInner = (cStyle > 2.5 && cStyle < 3.5)
            ? (0.065 + 0.06 * amp) * cScale
            : 0.085 * cScale;

        if (r <= baseR + maxOuter && r >= max(0.0, baseR - maxInner)) {
        float pxSize = (1.0 / dstSize.y) * cThick;
        float mirrorPos = abs(fract((ang + 1.5707963) / 6.2831853) * 2.0 - 1.0);
        float circleAlphaBase = audioPresence * circleOpacity;

        if ((cStyle > 0.5 && cStyle < 1.5) || (cStyle > 2.5 && cStyle < 4.5) || cStyle > 10.5) {
            // STYLE 1: 64 Radial Bars | STYLE 3: Dual In&Out Bars | STYLE 4: LED Ring | STYLE 11: 128 Laser Needles + Peak Dots
            bool isDual    = (cStyle > 2.5 && cStyle < 3.5);
            bool isLedRing = (cStyle > 3.5 && cStyle < 4.5);
            bool isNeedles = (cStyle > 10.5);

            float barCount = isNeedles ? 128.0 : (isLedRing ? 48.0 : 64.0);
            float normAng = fract(ang / 6.2831853 + 0.25);
            float barF = normAng * barCount;
            float barIdx = floor(barF);
            float barLocal = fract(barF);
            float barMirror = abs(mod((barIdx + 0.5) / barCount * 2.0, 2.0) - 1.0);

            float spec = sampleAudioBand(barMirror);
            float peak = max(spec, sampleAudioPeak(barMirror));
            float barLen = (0.005 + clamp(spec * 0.095, 0.0, 0.125)) * amp * cScale;
            float peakLen = (0.005 + clamp(peak * 0.095, 0.0, 0.125)) * amp * cScale;

            float ringW = pxSize * 1.6 * max(0.8, sqrt(cScale));
            float baseRing = 1.0 - smoothstep(ringW * 0.4, ringW * 1.4, abs(r - baseR));

            float halfW = clamp((isNeedles ? 0.18 : (isLedRing ? 0.34 : 0.29)) * cThick, 0.08, 0.46);
            float inAng = 1.0 - smoothstep(halfW - 0.06, halfW + 0.04, abs(barLocal - 0.5));
            float outDist = r - baseR;

            float inRad;
            if (isDual) {
                float inLen = barLen * 0.38;
                inRad = smoothstep(-inLen - 0.002, -inLen + 0.002, outDist)
                      * smoothstep(barLen + 0.003, barLen - 0.002, outDist);
            } else {
                inRad = smoothstep(-0.002, 0.002, outDist)
                      * smoothstep(barLen + 0.003, barLen - 0.002, outDist);
            }

            float barMask = inAng * inRad;
            if (isLedRing) {
                float segStep = 0.011 * cScale;
                float segLoc = fract(max(0.0, outDist) / segStep);
                barMask *= smoothstep(0.10, 0.22, segLoc) * smoothstep(0.90, 0.78, segLoc);
            }

            float peakDot = 0.0;
            if (isNeedles || isLedRing) {
                float capW = pxSize * 2.4 * max(0.8, sqrt(cScale));
                peakDot = inAng * smoothstep(capW, capW * 0.35, abs(outDist - (peakLen + capW * 1.4)))
                        * smoothstep(0.008, 0.018, peakLen);
            }

            float glow = exp(-abs(outDist - barLen) * (54.0 / cScale)) * inAng * spec * 0.30 * cGlow;
            float totalAlpha = clamp(max(max(baseRing * 0.88, barMask * 0.96), peakDot * 0.95) + glow, 0.0, 1.0)
                               * circleAlphaBase;
            vec3 barCol = vizPaletteColor(barMirror, timeSec, true);
            vec3 tipCol = mix(barCol, vec3(1.0), clamp(max(0.0, outDist) / max(barLen, 0.001), 0.0, 1.0) * 0.50);
            rgb = mix(rgb, tipCol, totalAlpha);
        } else if (cStyle > 4.5 && cStyle < 5.5) {
            // STYLE 5: Orbiting Particle Dots (48 glowing light beads shooting radially outward)
            float dotCount = 48.0;
            float rotAng = fract((ang + timeSec * 0.28) / 6.2831853);
            float idx = floor(rotAng * dotCount);
            float localAng = (fract(rotAng * dotCount) - 0.5) * (6.2831853 / dotCount);
            float dotMirror = abs(mod((idx + 0.5) / dotCount * 2.0, 2.0) - 1.0);

            float spec = sampleAudioBand(dotMirror);
            float peak = max(spec, sampleAudioPeak(dotMirror));
            float dotR = baseR + (0.010 + spec * 0.088) * amp * cScale;
            float peakR = baseR + (0.014 + peak * 0.095) * amp * cScale;

            vec2 dMain = vec2(localAng * dotR, r - dotR);
            vec2 dPeak = vec2(localAng * peakR, r - peakR);
            float rad = 0.0046 * cScale * (0.85 + 0.5 * spec);
            float dotMask = 1.0 - smoothstep(rad * 0.45, rad * 1.2, length(dMain));
            float pkMask  = 1.0 - smoothstep(rad * 0.25, rad * 0.75, length(dPeak));
            float halo = exp(-length(dMain) * (120.0 / cScale)) * (0.45 + 0.65 * spec);
            float baseRing = (1.0 - smoothstep(pxSize * 0.6, pxSize * 2.0, abs(r - baseR))) * 0.45;

            vec3 col = vizPaletteColor(dotMirror, timeSec, true);
            float a = clamp(max(max(dotMask, pkMask * 0.7), baseRing), 0.0, 1.0) * circleAlphaBase;
            rgb = mix(rgb, mix(col, vec3(1.0), dotMask * 0.65), a) + col * (halo * 0.45 * circleAlphaBase);
        } else if (cStyle > 5.5 && cStyle < 6.5) {
            // STYLE 6: Sunburst / Glowing Neon Corona (dreamy continuous 360-degree halo rays)
            float spec = sampleAudioBand(mirrorPos);
            float rays = 0.72 + 0.28 * sin(ang * 18.0 + timeSec * 1.4) * cos(ang * 11.0 - timeSec * 1.1);
            float coronaLen = (0.025 + spec * 0.125) * rays * amp * cScale;
            float outDist = r - baseR;
            float aura = smoothstep(-0.008, 0.004, outDist)
                       * exp(-max(0.0, outDist) / max(coronaLen * 0.55, 0.008));
            float coreRim = 1.0 - smoothstep(pxSize * 0.8, pxSize * 3.0, abs(outDist));
            vec3 col = vizPaletteColor(mirrorPos, timeSec, true);
            rgb = mix(rgb, mix(col, vec3(1.0), coreRim * 0.7), clamp(coreRim * 0.92, 0.0, 1.0) * circleAlphaBase);
            rgb += col * (aura * (0.35 + 0.85 * spec) * circleAlphaBase);
        } else if (cStyle > 6.5 && cStyle < 7.5) {
            // STYLE 7: Cyber Polygon (rotating audio-reactive neon hexagon + inner echo hexagon)
            float sides = 6.0;
            float rot = ang + timeSec * 0.35;
            float sector = 6.2831853 / sides;
            float polyFactor = cos(sector * 0.5) / max(cos(mod(rot + sector * 0.5, sector) - sector * 0.5), 0.25);
            float spec = sampleAudioBand(mirrorPos);
            float polyR1 = (baseR + spec * 0.055 * amp * cScale) * polyFactor;
            float polyR2 = (baseR * 1.12 + spec * 0.075 * amp * cScale) * polyFactor;

            float strokeW = pxSize * (1.8 + audioBass * 1.1) * max(0.8, sqrt(cScale));
            float l1 = 1.0 - smoothstep(strokeW * 0.4, strokeW * 1.5, abs(r - polyR1));
            float l2 = (1.0 - smoothstep(strokeW * 0.35, strokeW * 1.35, abs(r - polyR2))) * 0.55;
            float glow = exp(-abs(r - polyR1) * (52.0 / cScale)) * (0.35 + 0.65 * audioBass);
            vec3 col = vizPaletteColor(mirrorPos, timeSec, true);
            rgb = mix(rgb, mix(col, vec3(1.0), l1 * 0.55), clamp(max(l1, l2), 0.0, 1.0) * circleAlphaBase)
                + col * (glow * circleAlphaBase);
        } else if (cStyle > 7.5 && cStyle < 8.5) {
            // STYLE 8: Double Helix (counter-rotating braided DNA ribbons + glowing nodes)
            float spec = sampleAudioBand(mirrorPos);
            float braidAmp = (0.010 + spec * 0.048 + audioMid * 0.015) * amp * cScale;
            float phase = ang * 8.0 + timeSec * 3.2;
            float rA = baseR + 0.022 * cScale + sin(phase) * braidAmp;
            float rB = baseR + 0.022 * cScale - sin(phase) * braidAmp;

            float strokeW = pxSize * (1.7 + audioBass * 0.8) * max(0.8, sqrt(cScale));
            float lA = 1.0 - smoothstep(strokeW * 0.4, strokeW * 1.5, abs(r - rA));
            float lB = 1.0 - smoothstep(strokeW * 0.4, strokeW * 1.5, abs(r - rB));
            // Rungs connecting the two helix strands at wave peaks
            float rungAng = abs(cos(phase));
            float minR = min(rA, rB);
            float maxR = max(rA, rB);
            float rung = smoothstep(0.92, 0.99, rungAng)
                       * smoothstep(minR, minR + 0.002, r)
                       * smoothstep(maxR, maxR - 0.002, r) * 0.55;

            vec3 colA = vizPaletteColor(mirrorPos, timeSec, true);
            vec3 colB = vizPaletteColor(1.0 - mirrorPos, timeSec + 0.8, true);
            rgb = mix(rgb, mix(colA, vec3(1.0), 0.4), clamp(lA * 0.95 + rung, 0.0, 1.0) * circleAlphaBase);
            rgb = mix(rgb, mix(colB, vec3(1.0), 0.35), clamp(lB * 0.85, 0.0, 1.0) * circleAlphaBase);
            rgb += colA * (exp(-abs(r - rA) * 58.0 / cScale) * 0.25 * circleAlphaBase);
        } else if (cStyle > 8.5 && cStyle < 9.5) {
            // STYLE 9: Radar / Sonar Scanner (rotating sweep beam + audio-reactive concentric rings)
            float sweepAng = fract(timeSec * 0.45) * 6.2831853 - 3.14159265;
            float dAng = mod(sweepAng - ang + 6.2831853, 6.2831853);
            float spec = sampleAudioBand(mirrorPos);
            float maxSonar = baseR + (0.095 + audioBass * 0.045) * cScale;

            float inZone = smoothstep(baseR - 0.002, baseR + 0.002, r)
                         * smoothstep(maxSonar + 0.003, maxSonar - 0.003, r);
            float sweepTrail = exp(-dAng * 2.8) * inZone * 0.48;
            float beamLine = (1.0 - smoothstep(0.0, 0.045, dAng)) * inZone * 0.90;

            float r1 = baseR;
            float r2 = baseR + 0.045 * cScale + audioMid * 0.012 * cScale;
            float r3 = maxSonar;
            float sw = pxSize * 1.6 * max(0.8, sqrt(cScale));
            float rings = max(
                1.0 - smoothstep(sw * 0.4, sw * 1.4, abs(r - r1)),
                max((1.0 - smoothstep(sw * 0.4, sw * 1.4, abs(r - r2))) * 0.55,
                    (1.0 - smoothstep(sw * 0.4, sw * 1.4, abs(r - r3))) * 0.38)
            );
            // Frequency blip dot illuminated as radar beam sweeps past
            float blipR = baseR + (0.015 + spec * 0.075) * amp * cScale;
            float blip = (1.0 - smoothstep(0.002, 0.007 * cScale, abs(r - blipR))) * exp(-dAng * 1.6) * spec;

            vec3 col = vizPaletteColor(mirrorPos, timeSec, true);
            float a = clamp(max(max(rings, beamLine), max(sweepTrail, blip)), 0.0, 1.0) * circleAlphaBase;
            rgb = mix(rgb, mix(col, vec3(1.0), max(beamLine, blip) * 0.65), a);
        } else if (cStyle > 9.5 && cStyle < 10.5) {
            // STYLE 10: Solar Eclipse Plasma Rim (blazing turbulent corona flares around dark core)
            float spec = sampleAudioBand(mirrorPos);
            float turb = 0.75 + 0.25 * sin(ang * 9.0 + timeSec * 2.8 + sin(ang * 5.0 - timeSec * 1.9));
            float flareLen = (0.018 + (spec * 0.095 + audioBass * 0.045) * turb) * amp * cScale;
            float outDist = r - baseR;
            float rimHot = 1.0 - smoothstep(pxSize * 0.8, pxSize * 3.5, abs(outDist));
            float plasma = smoothstep(-0.003, 0.003, outDist)
                         * exp(-max(0.0, outDist) / max(flareLen * 0.45, 0.006));
            vec3 col = vizPaletteColor(mirrorPos, timeSec, true);
            vec3 hotWhite = mix(col, vec3(1.0, 0.97, 0.90), 0.78);
            rgb = mix(rgb, hotWhite, clamp(rimHot * 0.96, 0.0, 1.0) * circleAlphaBase);
            rgb += mix(col, hotWhite, pow(plasma, 2.2)) * (plasma * (0.45 + 0.95 * spec) * circleAlphaBase);
        } else {
            // STYLE 0 (Enhanced Organic 3-Ring Wave) & STYLE 2 (+ Beat Shockwave Ring)
            float specA = sampleAudioBand(clamp(mirrorPos, 0.0, 1.0));
            float specB = sampleAudioBand(clamp(1.0 - mirrorPos, 0.0, 1.0));
            float specMid = sampleAudioBand(clamp(abs(mirrorPos * 2.0 - 1.0), 0.0, 1.0));

            float beatStretch = cos(ang * 2.0 + timeSec * 1.8) * (audioBass * 0.011 * amp * cScale);
            float rBase = baseR + beatStretch;

            float wA = (
                specA * 0.068 +
                specMid * 0.018 * cos(ang * 4.0 + timeSec * 2.4) +
                sin(ang * 7.0  + timeSec * 3.1) * (0.0025 + 0.011 * audioMid) +
                cos(ang * 11.0 - timeSec * 4.0) * (0.0018 + 0.009 * audioHigh)
            ) * amp * cScale;

            float wB = (
                specB * 0.056 +
                specA * 0.016 * sin(ang * 3.0 - timeSec * 2.0) +
                sin(ang * 5.0  - timeSec * 2.6 + 1.4) * (0.0025 + 0.010 * audioMid) +
                cos(ang * 9.0  + timeSec * 3.5 + 0.8) * (0.0018 + 0.008 * audioHigh)
            ) * amp * cScale;

            float wC = (wA * 0.65 + wB * 0.50 + 0.012 * cScale * (0.3 + audioBass));

            float strokeW = pxSize * (1.55 + audioBass * 0.85 * amp) * max(0.8, sqrt(cScale));
            float distA = abs(r - (rBase + wA));
            float distB = abs(r - (rBase + wB));
            float distC = abs(r - (rBase + wC));

            float lineA = 1.0 - smoothstep(strokeW * 0.45, strokeW * 1.55, distA);
            float lineB = 1.0 - smoothstep(strokeW * 0.45, strokeW * 1.55, distB);
            float lineC = (1.0 - smoothstep(strokeW * 0.35, strokeW * 1.35, distC)) * (0.28 + 0.25 * audioBass);
            float halo = (exp(-distA * 60.0 / cScale) * 0.24 + exp(-distB * 60.0 / cScale) * 0.16)
                         * (0.45 + 0.95 * audioBass) * cGlow;

            float shockLine = 0.0;
            if (cStyle > 1.5 && shockPhase > 0.001) {
                float easeOut = 1.0 - (1.0 - shockPhase) * (1.0 - shockPhase);
                float shockR = baseR + easeOut * (0.165 * cScale);
                float shockW = pxSize * mix(2.6, 0.9, shockPhase) * max(0.8, sqrt(cScale));
                float shockFade = (1.0 - shockPhase) * (1.0 - shockPhase);
                float distS = abs(r - shockR);
                shockLine = ((1.0 - smoothstep(shockW * 0.4, shockW * 1.8, distS))
                            + exp(-distS * 55.0 / cScale) * 0.35) * shockFade * 0.85;
            }

            float ringAlpha = clamp(max(max(lineA * 0.95, lineB * 0.65), max(lineC, shockLine)) + halo, 0.0, 1.0)
                              * circleAlphaBase;
            vec3 ringCol = vizPaletteColor(mirrorPos, timeSec, true);
            rgb = mix(rgb, ringCol, ringAlpha);
        }
        }
    }

    return rgb;
}

vec4 sampleMediaScene(vec2 uv) {
    float progress = clamp(ubuf.params0.y, 0.0, 1.0);
    float transitionType = ubuf.params0.z;
    float angle = ubuf.params0.w;

    vec2 dstSize = ubuf.sizes0.xy;
    vec2 currSize = ubuf.sizes0.zw;
    vec2 prevSize = ubuf.sizes1.xy;
    float currFit = ubuf.sizes1.z;
    float prevFit = ubuf.sizes1.w;

    float hasPrev = ubuf.flags.x;
    float currFmt = ubuf.flags.y;
    float prevFmt = ubuf.flags.z;
    float packedColor = ubuf.flags.w;
    float currColorFlags = mod(packedColor, 16.0);
    float prevColorFlags = mod(floor(packedColor / 16.0), 16.0);
    float transformFlags = floor(packedColor / 256.0);

    vec4 currColor = sampleMedia(
        texCurr0, texCurrU, texCurrV, uv, dstSize, currSize, currFit, currFmt, currColorFlags, transformFlags
    );

    vec4 result;
    if (hasPrev < 0.5 || progress >= 0.9999 || transitionType < 0.5) {
        result = currColor;
    } else {
        vec4 prevColor = sampleMedia(
            texPrev0, texPrevU, texPrevV, uv, dstSize, prevSize, prevFit, prevFmt, prevColorFlags, transformFlags
        );
        float t = easeInOutCubic(progress);
        float mask = t;

        if (transitionType < 1.5) {
            mask = t;
        } else if (transitionType < 2.5) {
            vec2 dir = vec2(cos(angle), sin(angle));
            float proj = dot(uv - 0.5, dir) + 0.5;
            float span = abs(dir.x) + abs(dir.y);
            float normProj = (proj - 0.5) / max(span, 0.001) + 0.5;
            float edge = mix(-0.08, 1.08, t);
            mask = 1.0 - smoothstep(edge - 0.06, edge + 0.06, normProj);
        } else if (transitionType < 3.5) {
            float aspect = max(dstSize.x, 1.0) / max(dstSize.y, 1.0);
            vec2 centered = (uv - 0.5) * vec2(aspect, 1.0);
            float maxRadius = length(vec2(0.5 * aspect, 0.5)) + 0.08;
            float dist = length(centered);
            float radius = mix(-0.06, maxRadius, t);
            mask = 1.0 - smoothstep(radius - 0.05, radius + 0.05, dist);
        } else if (transitionType < 4.5) {
            vec2 dir = vec2(cos(angle), sin(angle));
            vec2 perp = vec2(-dir.y, dir.x);
            float along = dot(uv - 0.5, dir);
            float across = dot(uv - 0.5, perp);
            float span = abs(dir.x) + abs(dir.y);
            float normAlong = along / max(span, 0.001) + 0.5;
            float wave = sin(across * 18.0 + progress * 10.0) * 0.045;
            float edge = mix(-0.12, 1.12, t);
            mask = 1.0 - smoothstep(edge - 0.05, edge + 0.05, normAlong + wave);
        } else {
            float intensity = sin(progress * 3.14159265);
            float cells = mix(420.0, 28.0, intensity);
            vec2 grid = vec2(cells * (max(dstSize.x, 1.0) / max(dstSize.y, 1.0)), cells);
            vec2 pixUv = (floor(uv * grid) + 0.5) / grid;
            currColor = sampleMedia(
                texCurr0, texCurrU, texCurrV, pixUv, dstSize, currSize, currFit, currFmt, currColorFlags, transformFlags
            );
            prevColor = sampleMedia(
                texPrev0, texPrevU, texPrevV, pixUv, dstSize, prevSize, prevFit, prevFmt, prevColorFlags, transformFlags
            );
            mask = t;
        }
        result = mix(prevColor, currColor, clamp(mask, 0.0, 1.0));
    }

    return result;
}

vec4 sampleScene(vec2 uv) {
    vec4 result = sampleMediaScene(uv);
    // If user enabled "apply GPU effects to equalizer & circle", composite them right into the scene
    // so glitch, 3D stereo, bloom, neon, CRT, pixelate, ripple, film, etc. all transform them too!
    if (ubuf.viz.z > 0.5) {
        result.rgb = composeAudioViz(result.rgb, uv);
    }
    return result;
}

float toLuma(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 acesFilm(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

vec3 sampleMediaAA(vec2 uv, vec2 dstSize, float aaMode) {
    if (aaMode < 0.5) {
        return sampleMediaScene(uv).rgb;
    }
    vec2 px = 1.0 / max(dstSize, vec2(1.0));
    if (aaMode > 1.5) {
        // Mode 2: 4-tap Rotated Grid Super-Sampling (RGSS 2x) — silky smooth downscaling & zero moire
        vec3 s0 = sampleMediaScene(clamp(uv + vec2( 0.375,  0.125) * px, vec2(0.0), vec2(1.0))).rgb;
        vec3 s1 = sampleMediaScene(clamp(uv + vec2(-0.375, -0.125) * px, vec2(0.0), vec2(1.0))).rgb;
        vec3 s2 = sampleMediaScene(clamp(uv + vec2(-0.125,  0.375) * px, vec2(0.0), vec2(1.0))).rgb;
        vec3 s3 = sampleMediaScene(clamp(uv + vec2( 0.125, -0.375) * px, vec2(0.0), vec2(1.0))).rgb;
        return (s0 + s1 + s2 + s3) * 0.25;
    }
    // Mode 1: Fast edge-aware FXAA smoothing
    vec3 cM  = sampleMediaScene(uv).rgb;
    vec3 cNW = sampleMediaScene(clamp(uv + vec2(-0.5, -0.5) * px, vec2(0.0), vec2(1.0))).rgb;
    vec3 cNE = sampleMediaScene(clamp(uv + vec2( 0.5, -0.5) * px, vec2(0.0), vec2(1.0))).rgb;
    vec3 cSW = sampleMediaScene(clamp(uv + vec2(-0.5,  0.5) * px, vec2(0.0), vec2(1.0))).rgb;
    vec3 cSE = sampleMediaScene(clamp(uv + vec2( 0.5,  0.5) * px, vec2(0.0), vec2(1.0))).rgb;

    float lM  = toLuma(cM);
    float lNW = toLuma(cNW);
    float lNE = toLuma(cNE);
    float lSW = toLuma(cSW);
    float lSE = toLuma(cSE);
    float lMin = min(lM, min(min(lNW, lNE), min(lSW, lSE)));
    float lMax = max(lM, max(max(lNW, lNE), max(lSW, lSE)));
    float lRange = lMax - lMin;
    if (lRange < max(0.045, lMax * 0.125)) {
        return cM;
    }
    vec2 dir = vec2(-((lNW + lNE) - (lSW + lSE)), (lNW + lSW) - (lNE + lSE));
    float dirReduce = max((lNW + lNE + lSW + lSE) * 0.03125, 0.0078125);
    float rcpDirMin = 1.0 / (min(abs(dir.x), abs(dir.y)) + dirReduce);
    dir = clamp(dir * rcpDirMin, vec2(-2.0), vec2(2.0)) * px;
    vec3 tapA = sampleMediaScene(clamp(uv + dir * 0.35, vec2(0.0), vec2(1.0))).rgb;
    vec3 tapB = sampleMediaScene(clamp(uv - dir * 0.35, vec2(0.0), vec2(1.0))).rgb;
    vec3 avgEdge = 0.5 * (tapA + tapB);
    float lAvg = toLuma(avgEdge);
    if (lAvg < lMin || lAvg > lMax) {
        return mix(cM, 0.25 * (cNW + cNE + cSW + cSE), 0.35);
    }
    return mix(cM, avgEdge, 0.65);
}

vec3 sampleBlurredBackground(vec2 uv, vec2 dstSize, float aaMode, float blurMode, float blurStr, float blurRad) {
    vec3 baseCol = sampleMediaAA(uv, dstSize, aaMode);
    if (blurMode < 0.5 || blurStr <= 0.005) {
        return baseCol;
    }
    vec2 px = 1.0 / max(dstSize, vec2(1.0));
    float spread = (1.5 + 9.5 * clamp(blurStr, 0.0, 1.0)) * clamp(blurRad, 0.4, 3.0);

    if (blurMode < 1.5) {
        // Mode 1: General Uniform Background Blur (9-tap balanced disc/box kernel)
        vec2 o1 = px * spread;
        vec2 o2 = px * (spread * 1.45);
        vec3 acc = baseCol
            + sampleMediaScene(clamp(uv + vec2( o1.x,  0.0),  vec2(0.0), vec2(1.0))).rgb
            + sampleMediaScene(clamp(uv + vec2(-o1.x,  0.0),  vec2(0.0), vec2(1.0))).rgb
            + sampleMediaScene(clamp(uv + vec2( 0.0,   o1.y), vec2(0.0), vec2(1.0))).rgb
            + sampleMediaScene(clamp(uv + vec2( 0.0,  -o1.y), vec2(0.0), vec2(1.0))).rgb
            + sampleMediaScene(clamp(uv + vec2( o2.x,  o2.y), vec2(0.0), vec2(1.0))).rgb
            + sampleMediaScene(clamp(uv + vec2(-o2.x,  o2.y), vec2(0.0), vec2(1.0))).rgb
            + sampleMediaScene(clamp(uv + vec2( o2.x, -o2.y), vec2(0.0), vec2(1.0))).rgb
            + sampleMediaScene(clamp(uv + vec2(-o2.x, -o2.y), vec2(0.0), vec2(1.0))).rgb;
        return mix(baseCol, acc * (1.0 / 9.0), clamp(blurStr * 1.15, 0.0, 1.0));
    }

    // Mode 2: True 13-tap 2D Weighted Gaussian Blur (creamy photographic falloff, zero ringing)
    if (blurMode < 2.5) {
        vec2 r1 = px * (spread * 0.85);
        vec2 r2 = px * (spread * 1.35);
        vec2 r3 = px * (spread * 2.15);
        vec3 gAcc = baseCol * 0.16;
        gAcc += (
            sampleMediaScene(clamp(uv + vec2( r1.x,  0.0),  vec2(0.0), vec2(1.0))).rgb +
            sampleMediaScene(clamp(uv + vec2(-r1.x,  0.0),  vec2(0.0), vec2(1.0))).rgb +
            sampleMediaScene(clamp(uv + vec2( 0.0,   r1.y), vec2(0.0), vec2(1.0))).rgb +
            sampleMediaScene(clamp(uv + vec2( 0.0,  -r1.y), vec2(0.0), vec2(1.0))).rgb
        ) * 0.115;
        gAcc += (
            sampleMediaScene(clamp(uv + vec2( r2.x,  r2.y), vec2(0.0), vec2(1.0))).rgb +
            sampleMediaScene(clamp(uv + vec2(-r2.x,  r2.y), vec2(0.0), vec2(1.0))).rgb +
            sampleMediaScene(clamp(uv + vec2( r2.x, -r2.y), vec2(0.0), vec2(1.0))).rgb +
            sampleMediaScene(clamp(uv + vec2(-r2.x, -r2.y), vec2(0.0), vec2(1.0))).rgb
        ) * 0.065;
        gAcc += (
            sampleMediaScene(clamp(uv + vec2( r3.x,  0.0),  vec2(0.0), vec2(1.0))).rgb +
            sampleMediaScene(clamp(uv + vec2(-r3.x,  0.0),  vec2(0.0), vec2(1.0))).rgb +
            sampleMediaScene(clamp(uv + vec2( 0.0,   r3.y), vec2(0.0), vec2(1.0))).rgb +
            sampleMediaScene(clamp(uv + vec2( 0.0,  -r3.y), vec2(0.0), vec2(1.0))).rgb
        ) * 0.030;
        return mix(baseCol, gAcc, clamp(blurStr * 1.15, 0.0, 1.0));
    }

    // Modes 3, 4, 5: Directional Striped / Fluted-Glass Blur (Horizontal stripes, Vertical stripes, or Cross X+Y stripes)
    float aspect = dstSize.x / max(dstSize.y, 1.0);
    float bandCountY = max(6.0, 26.0 / sqrt(clamp(blurRad, 0.4, 3.0)));
    float bandCountX = max(8.0, bandCountY * aspect);

    if (blurMode < 3.5) {
        // Mode 3: Horizontal Stripes Blur (fluted horizontal bands + 11-tap directional X streak blur)
        float bandF = fract(uv.y * bandCountY);
        float ribWave = (bandF - 0.5) * 2.0; // -1..+1 inside each horizontal stripe
        float lensShiftY = sin(ribWave * 1.5707963) * (0.35 / bandCountY) * clamp(blurStr, 0.0, 1.0);
        vec2 suv = vec2(uv.x, clamp(uv.y + lensShiftY, 0.0, 1.0));

        float sx = px.x * spread * 1.65;
        vec3 acc = sampleMediaScene(suv).rgb * 0.18;
        acc += (sampleMediaScene(clamp(suv + vec2( sx * 0.65, 0.0), vec2(0.0), vec2(1.0))).rgb
              + sampleMediaScene(clamp(suv - vec2( sx * 0.65, 0.0), vec2(0.0), vec2(1.0))).rgb) * 0.15;
        acc += (sampleMediaScene(clamp(suv + vec2( sx * 1.40, 0.0), vec2(0.0), vec2(1.0))).rgb
              + sampleMediaScene(clamp(suv - vec2( sx * 1.40, 0.0), vec2(0.0), vec2(1.0))).rgb) * 0.12;
        acc += (sampleMediaScene(clamp(suv + vec2( sx * 2.25, 0.0), vec2(0.0), vec2(1.0))).rgb
              + sampleMediaScene(clamp(suv - vec2( sx * 2.25, 0.0), vec2(0.0), vec2(1.0))).rgb) * 0.08;
        acc += (sampleMediaScene(clamp(suv + vec2( sx * 3.20, 0.0), vec2(0.0), vec2(1.0))).rgb
              + sampleMediaScene(clamp(suv - vec2( sx * 3.20, 0.0), vec2(0.0), vec2(1.0))).rgb) * 0.04;
        acc += (sampleMediaScene(clamp(suv + vec2( sx * 4.20, 0.0), vec2(0.0), vec2(1.0))).rgb
              + sampleMediaScene(clamp(suv - vec2( sx * 4.20, 0.0), vec2(0.0), vec2(1.0))).rgb) * 0.02;

        // Subtle frosted glass rib specular highlight at stripe edge
        float ribEdge = smoothstep(0.78, 0.98, abs(ribWave)) * 0.055 * blurStr;
        float ribShade = 1.0 - smoothstep(0.84, 1.0, abs(ribWave)) * 0.07 * blurStr;
        vec3 res = acc * ribShade + vec3(ribEdge);
        return mix(baseCol, res, clamp(blurStr * 1.15, 0.0, 1.0));
    }

    if (blurMode < 4.5) {
        // Mode 4: Vertical Stripes Blur (fluted vertical glass reeds + 11-tap directional Y streak blur)
        float bandF = fract(uv.x * bandCountX);
        float ribWave = (bandF - 0.5) * 2.0; // -1..+1 inside each vertical reed
        float lensShiftX = sin(ribWave * 1.5707963) * (0.35 / bandCountX) * clamp(blurStr, 0.0, 1.0);
        vec2 suv = vec2(clamp(uv.x + lensShiftX, 0.0, 1.0), uv.y);

        float sy = px.y * spread * 1.65;
        vec3 acc = sampleMediaScene(suv).rgb * 0.18;
        acc += (sampleMediaScene(clamp(suv + vec2(0.0,  sy * 0.65), vec2(0.0), vec2(1.0))).rgb
              + sampleMediaScene(clamp(suv - vec2(0.0,  sy * 0.65), vec2(0.0), vec2(1.0))).rgb) * 0.15;
        acc += (sampleMediaScene(clamp(suv + vec2(0.0,  sy * 1.40), vec2(0.0), vec2(1.0))).rgb
              + sampleMediaScene(clamp(suv - vec2(0.0,  sy * 1.40), vec2(0.0), vec2(1.0))).rgb) * 0.12;
        acc += (sampleMediaScene(clamp(suv + vec2(0.0,  sy * 2.25), vec2(0.0), vec2(1.0))).rgb
              + sampleMediaScene(clamp(suv - vec2(0.0,  sy * 2.25), vec2(0.0), vec2(1.0))).rgb) * 0.08;
        acc += (sampleMediaScene(clamp(suv + vec2(0.0,  sy * 3.20), vec2(0.0), vec2(1.0))).rgb
              + sampleMediaScene(clamp(suv - vec2(0.0,  sy * 3.20), vec2(0.0), vec2(1.0))).rgb) * 0.04;
        acc += (sampleMediaScene(clamp(suv + vec2(0.0,  sy * 4.20), vec2(0.0), vec2(1.0))).rgb
              + sampleMediaScene(clamp(suv - vec2(0.0,  sy * 4.20), vec2(0.0), vec2(1.0))).rgb) * 0.02;

        float ribEdge = smoothstep(0.78, 0.98, abs(ribWave)) * 0.055 * blurStr;
        float ribShade = 1.0 - smoothstep(0.84, 1.0, abs(ribWave)) * 0.07 * blurStr;
        vec3 res = acc * ribShade + vec3(ribEdge);
        return mix(baseCol, res, clamp(blurStr * 1.15, 0.0, 1.0));
    }

    // Mode 5: Cross Striped Glass Blur (Horizontal + Vertical frosted glass tiles & cross streaks)
    float ribX = (fract(uv.x * bandCountX) - 0.5) * 2.0;
    float ribY = (fract(uv.y * bandCountY) - 0.5) * 2.0;
    vec2 suv = clamp(uv + vec2(
        sin(ribX * 1.5707963) * (0.28 / bandCountX),
        sin(ribY * 1.5707963) * (0.28 / bandCountY)
    ) * clamp(blurStr, 0.0, 1.0), vec2(0.0), vec2(1.0));

    vec2 stepXY = px * spread * 1.55;
    vec3 acc = sampleMediaScene(suv).rgb * 0.20;
    acc += (sampleMediaScene(clamp(suv + vec2( stepXY.x * 0.85, 0.0), vec2(0.0), vec2(1.0))).rgb
          + sampleMediaScene(clamp(suv - vec2( stepXY.x * 0.85, 0.0), vec2(0.0), vec2(1.0))).rgb
          + sampleMediaScene(clamp(suv + vec2(0.0,  stepXY.y * 0.85), vec2(0.0), vec2(1.0))).rgb
          + sampleMediaScene(clamp(suv - vec2(0.0,  stepXY.y * 0.85), vec2(0.0), vec2(1.0))).rgb) * 0.11;
    acc += (sampleMediaScene(clamp(suv + vec2( stepXY.x * 1.95, 0.0), vec2(0.0), vec2(1.0))).rgb
          + sampleMediaScene(clamp(suv - vec2( stepXY.x * 1.95, 0.0), vec2(0.0), vec2(1.0))).rgb
          + sampleMediaScene(clamp(suv + vec2(0.0,  stepXY.y * 1.95), vec2(0.0), vec2(1.0))).rgb
          + sampleMediaScene(clamp(suv - vec2(0.0,  stepXY.y * 1.95), vec2(0.0), vec2(1.0))).rgb) * 0.065;
    acc += (sampleMediaScene(clamp(suv + vec2( stepXY.x * 3.15, 0.0), vec2(0.0), vec2(1.0))).rgb
          + sampleMediaScene(clamp(suv - vec2( stepXY.x * 3.15, 0.0), vec2(0.0), vec2(1.0))).rgb
          + sampleMediaScene(clamp(suv + vec2(0.0,  stepXY.y * 3.15), vec2(0.0), vec2(1.0))).rgb
          + sampleMediaScene(clamp(suv - vec2(0.0,  stepXY.y * 3.15), vec2(0.0), vec2(1.0))).rgb) * 0.025;

    float gridEdge = max(smoothstep(0.80, 0.98, abs(ribX)), smoothstep(0.80, 0.98, abs(ribY)));
    vec3 res = acc * (1.0 - gridEdge * 0.07 * blurStr) + vec3(gridEdge * 0.045 * blurStr);
    return mix(baseCol, res, clamp(blurStr * 1.15, 0.0, 1.0));
}

vec2 rainLayer(vec2 uv, float aspect, float t, float scale) {
    vec2 st = vec2(uv.x * aspect, uv.y) * scale;
    st.y -= t * 0.55;
    vec2 cellId = floor(st);
    vec2 gv = fract(st) - 0.5;

    float n = hash12(cellId * 13.7 + vec2(scale * 3.1, 7.3));
    if (n < 0.35) {
        return vec2(0.0);
    }

    float phase = t * (1.2 + n * 1.4) + n * 6.2831;
    float dropX = sin(phase * 0.7 + st.y * 1.5) * 0.28 * (0.4 + 0.6 * n);
    float dropY = -sin(phase + sin(phase) * 0.5) * 0.32;
    vec2 dropPos = gv - vec2(dropX, dropY);
    dropPos.y *= 0.72;

    float mainDrop = smoothstep(0.18, 0.03, length(dropPos));

    vec2 trailPos = gv - vec2(dropX, 0.0);
    trailPos.y = (fract(trailPos.y * 5.0) - 0.5) / 5.0;
    float trail = smoothstep(0.055, 0.01, length(trailPos))
                  * smoothstep(dropY, dropY - 0.45, gv.y)
                  * smoothstep(-0.48, -0.35, gv.y);

    return dropPos * mainDrop * 2.2 + trailPos * trail * 0.9;
}

vec3 thermalPalette(float x) {
    x = clamp(x, 0.0, 1.0);
    vec3 c0 = vec3(0.04, 0.02, 0.22);
    vec3 c1 = vec3(0.38, 0.04, 0.58);
    vec3 c2 = vec3(0.86, 0.12, 0.22);
    vec3 c3 = vec3(0.98, 0.54, 0.06);
    vec3 c4 = vec3(1.00, 0.95, 0.35);
    vec3 c5 = vec3(1.00, 1.00, 1.00);

    if (x < 0.20) return mix(c0, c1, x / 0.20);
    if (x < 0.45) return mix(c1, c2, (x - 0.20) / 0.25);
    if (x < 0.70) return mix(c2, c3, (x - 0.45) / 0.25);
    if (x < 0.90) return mix(c3, c4, (x - 0.70) / 0.20);
    return mix(c4, c5, (x - 0.90) / 0.10);
}

vec3 blendOverlayColor(vec3 base, vec4 ov, float blendMode, float ovOpacity) {
    float a = clamp(ovOpacity * ov.a, 0.0, 1.0);
    if (a <= 0.001) {
        return base;
    }
    vec3 res;
    if (blendMode < 0.5) {
        // 0: Screen (ideal for snow/sparks/rain/glitch videos on black background)
        res = 1.0 - (1.0 - base) * (1.0 - ov.rgb);
    } else if (blendMode < 1.5) {
        // 1: Add (Linear Dodge — glowing embers, light leaks, lightning)
        res = clamp(base + ov.rgb, 0.0, 1.0);
    } else if (blendMode < 2.5) {
        // 2: Alpha (standard transparency for GIF/WebP/APNG/PNG overlays)
        res = ov.rgb;
    } else if (blendMode < 3.5) {
        // 3: Multiply (dark scratches, paper/film dirt, vignette textures)
        res = base * ov.rgb;
    } else {
        // 4: Overlay (high-contrast film burn / color leak)
        vec3 lo = 2.0 * base * ov.rgb;
        vec3 hi = 1.0 - 2.0 * (1.0 - base) * (1.0 - ov.rgb);
        res = mix(lo, hi, step(vec3(0.5), base));
    }
    return mix(base, res, a);
}

void main() {
    float opacity = ubuf.params0.x;
    float effectMask = ubuf.fx.x;
    float intensity = clamp(ubuf.fx.y, 0.0, 1.0);
    float timeSec = ubuf.fx.z;
    float audioPresence = clamp(ubuf.fx.w, 0.0, 1.0);

    float audioBass = (ubuf.audio0.x * 0.30 + ubuf.audio0.y * 0.35 + ubuf.audio0.z * 0.25 + ubuf.audio0.w * 0.10) * audioPresence;
    float audioMid  = (ubuf.audio1.x + ubuf.audio1.y + ubuf.audio1.z + ubuf.audio1.w + ubuf.audio2.x + ubuf.audio2.y) * 0.1667 * audioPresence;
    float audioHigh = (ubuf.audio2.z + ubuf.audio2.w + ubuf.audio3.x + ubuf.audio3.y + ubuf.audio3.z + ubuf.audio3.w) * 0.1667 * audioPresence;
    float fxAudioMask = ubuf.fxAudio.x;
    float fxAudioStr  = clamp(ubuf.fxAudio.y, 0.0, 2.0) * audioPresence;
    float kickPulse   = clamp(ubuf.fxAudio.z, 0.0, 1.5);
    float highPulse   = clamp(ubuf.fxAudio.w, 0.0, 1.5);

    // Per-effect audio reaction multiplier (0.0 when effect's audio-react toggle is off or in silence)
    float rBw        = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 1.0))    ? fxAudioStr : 0.0;
    float rGlitch    = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 2.0))    ? fxAudioStr : 0.0;
    float rFilm      = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 4.0))    ? fxAudioStr : 0.0;
    float rStereo    = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 8.0))    ? fxAudioStr : 0.0;
    float rCrt       = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 16.0))   ? fxAudioStr : 0.0;
    float rBloom     = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 32.0))   ? fxAudioStr : 0.0;
    float rPixel     = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 64.0))   ? fxAudioStr : 0.0;
    float rSepia     = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 128.0))  ? fxAudioStr : 0.0;
    float rNeon      = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 256.0))  ? fxAudioStr : 0.0;
    float rVapor     = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 512.0))  ? fxAudioStr : 0.0;
    float rRain      = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 1024.0)) ? fxAudioStr : 0.0;
    float rMatrix    = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 2048.0)) ? fxAudioStr : 0.0;
    float rThermal   = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 4096.0)) ? fxAudioStr : 0.0;
    float rRipple    = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 8192.0)) ? fxAudioStr : 0.0;
    float rGlints    = (fxAudioStr > 0.001 && hasEffectBit(fxAudioMask, 65536.0)) ? fxAudioStr : 0.0;

    vec2 mousePos = ubuf.mouse.xy;
    float mouseVel = ubuf.mouse.z;
    float parallax = clamp(ubuf.mouse.w, 0.0, 1.0);

    bool hasOverlay = (ubuf.ovParams.x > 0.5 && ubuf.ovParams.w > 0.001);

    vec2 dstSize = max(ubuf.sizes0.xy, vec2(1.0));
    float aspect = dstSize.x / dstSize.y;

    bool hasAnyFx = (effectMask > 0.5 && intensity > 0.001);
    bool hasLiveWeather = (ubuf.weather.x > 0.5 && ubuf.weather.y > 0.005 && ubuf.eqParams.w > 0.005);
    bool hasNightDim = (ubuf.eqParams.z > 0.001);
    float gfxAA   = ubuf.gfx0.x;
    float gfxPost = ubuf.gfx0.y;
    float gfxLit  = ubuf.gfx0.z;
    float gfxRefl = ubuf.gfx0.w;
    float gfxStr  = clamp(ubuf.gfx1.x > 0.05 ? ubuf.gfx1.x : 0.75, 0.1, 1.5);
    float blurMode = ubuf.blurCfg.x;
    float blurStr  = clamp(ubuf.blurCfg.y, 0.0, 1.0);
    float blurRad  = clamp(ubuf.blurCfg.z > 0.1 ? ubuf.blurCfg.z : 1.0, 0.4, 3.0);
    bool hasBlur   = (blurMode > 0.5 && blurStr > 0.005);
    bool hasVig    = (ubuf.vigCfg.x > 0.5 && ubuf.vigCfg.y > 0.005);
    bool hasGfx    = (gfxAA > 0.5 || gfxPost > 0.5 || gfxLit > 0.5 || gfxRefl > 0.5 || hasBlur || hasVig);
    if (!hasAnyFx && !hasOverlay && !hasLiveWeather && !hasNightDim && !hasGfx && parallax <= 0.001 && audioPresence <= 0.002) {
        vec4 base = sampleScene(vTexCoord);
        fragColor = vec4(base.rgb * opacity, base.a * opacity);
        return;
    }

    bool fxBw         = hasAnyFx && hasEffectBit(effectMask, 1.0);
    bool fxGlitch     = hasAnyFx && hasEffectBit(effectMask, 2.0);
    bool fxFilm       = hasAnyFx && hasEffectBit(effectMask, 4.0);
    bool fxStereo     = hasAnyFx && hasEffectBit(effectMask, 8.0);
    bool fxCrt        = hasAnyFx && hasEffectBit(effectMask, 16.0);
    bool fxBloom      = hasAnyFx && hasEffectBit(effectMask, 32.0);
    bool fxPixel      = hasAnyFx && hasEffectBit(effectMask, 64.0);
    bool fxSepia      = hasAnyFx && hasEffectBit(effectMask, 128.0);
    bool fxNeon       = hasAnyFx && hasEffectBit(effectMask, 256.0);
    bool fxVaporwave  = hasAnyFx && hasEffectBit(effectMask, 512.0);
    bool fxRain       = hasAnyFx && hasEffectBit(effectMask, 1024.0);
    bool fxMatrix     = hasAnyFx && hasEffectBit(effectMask, 2048.0);
    bool fxThermal    = hasAnyFx && hasEffectBit(effectMask, 4096.0);
    bool fxRipple     = hasAnyFx && hasEffectBit(effectMask, 8192.0);
    bool fxVisualizer = hasAnyFx && hasEffectBit(effectMask, 16384.0);
    bool fxCircle     = hasAnyFx && hasEffectBit(effectMask, 32768.0);
    bool fxGlints     = hasAnyFx && hasEffectBit(effectMask, 65536.0);

    // Per-effect intensities (global master intensity * per-effect strength)
    float iBw        = clamp(intensity * ubuf.fxP[0].x,  0.0, 1.0);
    float iGlitch    = clamp(intensity * ubuf.fxP[1].x,  0.0, 1.0);
    float iFilm      = clamp(intensity * ubuf.fxP[2].x,  0.0, 1.0);
    float iStereo    = clamp(intensity * ubuf.fxP[3].x,  0.0, 1.0);
    float iCrt       = clamp(intensity * ubuf.fxP[4].x,  0.0, 1.0);
    float iBloom     = clamp(intensity * ubuf.fxP[5].x,  0.0, 1.0);
    float iPixel     = clamp(intensity * ubuf.fxP[6].x,  0.0, 1.0);
    float iSepia     = clamp(intensity * ubuf.fxP[7].x,  0.0, 1.0);
    float iNeon      = clamp(intensity * ubuf.fxP[8].x,  0.0, 1.0);
    float iVaporwave = clamp(intensity * ubuf.fxP[9].x,  0.0, 1.0);
    float iRain      = clamp(intensity * ubuf.fxP[10].x, 0.0, 1.0);
    float iMatrix    = clamp(intensity * ubuf.fxP[11].x, 0.0, 1.0);
    float iThermal   = clamp(intensity * ubuf.fxP[12].x, 0.0, 1.0);
    float iRipple    = clamp(intensity * ubuf.fxP[13].x, 0.0, 1.0);
    float iGlints    = clamp(intensity * ubuf.fxP[14].x, 0.0, 1.0);

    vec2 uv = vTexCoord;

    // 0a. Interactive Mouse Parallax + expressive Audio Bass/Kick Zoom Pulse
    float bassZoomScale = (fxAudioStr > 0.001) ? clamp(fxAudioStr, 0.25, 1.6) : 0.65;
    float zoomPad = 1.0 + parallax * 0.055 + (audioBass * 0.040 + kickPulse * 0.022) * bassZoomScale;
    if (zoomPad > 1.0005) {
        uv = (uv - 0.5) / zoomPad + 0.5;
        uv += (0.5 - mousePos) * (0.042 * parallax);
    }

    // 0b. CRT convex bulbous glass curvature (100% edge-to-edge, zero black bars!)
    vec2 crtUv = vTexCoord;
    vec2 crtNorm = vec2(0.0);
    if (fxCrt) {
        vec2 c = vTexCoord * 2.0 - 1.0;
        crtNorm = c;
        float crtCurve = clamp(ubuf.fxP[4].y, 0.0, 2.0) * (1.0 + kickPulse * 0.28 * rCrt);
        float bulge = 0.18 * iCrt * crtCurve;
        float dome = (1.0 - c.x * c.x) * (1.0 - c.y * c.y);
        vec2 warped = c * (1.0 - bulge * dome);
        crtUv = warped * 0.5 + 0.5;
        uv = (crtUv - 0.5) / zoomPad + 0.5;
        if (zoomPad > 1.0005) {
            uv += (0.5 - mousePos) * (0.042 * parallax);
        }
    }

    // 1. Water ripple distortion + Interactive Cursor Ripple + Kick Shockwave Ripple
    float rippleCaustic = 0.0;
    if (fxRipple) {
        float ripSpeed = clamp(ubuf.fxP[13].y, 0.2, 2.5);
        float ripFreq  = clamp(ubuf.fxP[13].z, 0.4, 2.5);
        float ripCaus  = clamp(ubuf.fxP[13].w, 0.0, 2.0);
        float rt = timeSec * ripSpeed;
        float w1 = sin(uv.x * (16.0 * ripFreq) + rt * 2.3 + cos(uv.y * (12.0 * ripFreq) - rt * 1.7));
        float w2 = cos(uv.y * (19.0 * ripFreq) - rt * 2.1 + sin(uv.x * (14.0 * ripFreq) + rt * 1.4));
        float ripBoost = 1.0 + (kickPulse * 0.95 + audioBass * 0.45) * rRipple;
        uv += vec2(w1, w2) * (0.0085 * iRipple * ripBoost);
        rippleCaustic = pow(max(0.0, (w1 * w2) * 0.5 + 0.5), 4.0) * ripCaus * ripBoost;

        // Concentric shockwave ring expanding from center on kick beats
        if (rRipple > 0.001 && ubuf.pal3.w > 0.001) {
            float sp = ubuf.pal3.w;
            vec2 cDelta = (vTexCoord - vec2(0.5)) * vec2(aspect, 1.0);
            float cDist = length(cDelta);
            float waveR = sp * 0.85 * max(aspect, 1.0);
            float band = exp(-abs(cDist - waveR) * 18.0) * sin((cDist - waveR) * 42.0) * (1.0 - sp);
            vec2 cDir = cDist > 0.0001 ? (cDelta / cDist) : vec2(0.0);
            uv += cDir * band * (0.022 * iRipple * rRipple);
            rippleCaustic += abs(band) * 1.15 * ripCaus * rRipple;
        }

        // Concentric wave ring following cursor movement
        if (mouseVel > 0.005) {
            vec2 delta = (vTexCoord - mousePos) * vec2(aspect, 1.0);
            float dist = length(delta);
            float ring = sin(dist * (44.0 * ripFreq) - rt * 11.0) * exp(-dist * 5.8) * min(mouseVel, 1.5);
            vec2 dir = dist > 0.0001 ? (delta / dist) : vec2(0.0);
            uv += dir * ring * (0.018 * iRipple * ripCaus);
            rippleCaustic += abs(ring) * 0.6 * ripCaus;
        }
    }

    // 2. Rain droplets on glass refraction (pulses on bass/hi-hats when audio-reactive)
    float rainHighlight = 0.0;
    if (fxRain) {
        float rainSpeed   = clamp(ubuf.fxP[10].y, 0.2, 2.5);
        float rainDensity = clamp(ubuf.fxP[10].z, 0.4, 2.2);
        float rainRefract = clamp(ubuf.fxP[10].w, 0.2, 2.5) * (1.0 + (kickPulse * 0.75 + highPulse * 0.35) * rRain);
        vec2 dropOff = rainLayer(uv, aspect, timeSec * 0.85 * rainSpeed, 9.0 * rainDensity) * 0.08
                     + rainLayer(uv + vec2(0.37, 0.19), aspect, timeSec * 1.15 * rainSpeed, 16.0 * rainDensity) * 0.05;
        uv -= dropOff * iRain * rainRefract;
        rainHighlight = clamp(length(dropOff) * 5.0 * rainRefract + highPulse * 0.22 * rRain * step(0.002, length(dropOff)), 0.0, 0.65);
    }

    // 3. Film gate-weave & VHS tracking warp (kick triggers projector shake!)
    float filmTick = floor(timeSec * 24.0);
    if (fxFilm) {
        float filmVig = clamp(ubuf.fxP[2].w, 0.0, 2.0);
        float filmKickBoost = 1.0 + kickPulse * 2.4 * rFilm;
        float weaveX = (hash11(filmTick * 1.37) - 0.5) * 0.0022 * iFilm * filmVig * filmKickBoost;
        float weaveY = (hash11(filmTick * 2.91 + 17.0) - 0.5) * 0.0028 * iFilm * filmVig * filmKickBoost;
        uv += vec2(weaveX, weaveY);

        float trackTrigger = max(
            step(0.84, hash11(floor(timeSec * 2.2) * 19.3)),
            step(0.55, kickPulse * rFilm)
        );
        float bandY = fract(timeSec * 0.42 + hash11(floor(timeSec * 2.2)) * 0.7);
        float distBand = abs(uv.y - bandY);
        if (trackTrigger > 0.5 && distBand < 0.045) {
            float bandMask = 1.0 - distBand / 0.045;
            float jitter = (hash11(floor(uv.y * 160.0) + filmTick) - 0.5) * 0.025 * iFilm * filmVig * (1.0 + kickPulse * 0.9 * rFilm);
            uv.x += jitter * bandMask;
        }
    }

    // 4. Digital glitch slice tears (kick/bass beats trigger punchy glitch bursts!)
    float glitchBurst = 0.0;
    float glitchBlock = 0.0;
    float glitchRgbMul = clamp(ubuf.fxP[1].z, 0.0, 2.5);
    if (fxGlitch) {
        float gFreq  = clamp(ubuf.fxP[1].y, 0.2, 3.0);
        float gSlice = clamp(ubuf.fxP[1].w, 0.4, 2.5);
        float stepT = floor(timeSec * (14.0 * gFreq));
        float burstRand = hash11(stepT * 7.13);
        float audioGlitch = clamp((kickPulse * 1.15 + audioBass * 0.55 + highPulse * 0.35) * rGlitch, 0.0, 1.8);
        // When audio-react is active and music plays, let beats dominate while keeping subtle ambient jitter
        float ambientBurst = smoothstep(0.62, 0.92, burstRand) * (rGlitch > 0.001 ? 0.35 : 1.0);
        glitchBurst = clamp(max(ambientBurst, audioGlitch), 0.0, 1.8) * iGlitch;

        float sliceId = floor(uv.y * mix(16.0, 42.0, hash11(stepT * 3.1)) / gSlice);
        float sliceRand = hash11(sliceId * 13.7 + stepT * 5.9);
        if (sliceRand > (0.86 - 0.30 * min(glitchBurst, 1.4))) {
            float shift = (hash11(sliceId * 29.3 + stepT) - 0.5) * (0.018 + 0.080 * glitchBurst) * iGlitch;
            uv.x += shift;
            glitchBlock = 1.0;
        }
    }

    // 5. Pixel art grid snap (kick triggers dynamic bitcrush jump!)
    vec2 pixelFrac = vec2(0.5);
    if (fxPixel) {
        float pixSizeMul = clamp(ubuf.fxP[6].y, 0.25, 2.5) * (1.0 + kickPulse * 0.95 * rPixel);
        float cellsY = max(14.0, mix(220.0, 56.0, iPixel) / pixSizeMul);
        vec2 pGrid = vec2(cellsY * aspect, cellsY);
        pixelFrac = fract(uv * pGrid);
        uv = (floor(uv * pGrid) + 0.5) / pGrid;
    }

    uv = clamp(uv, vec2(0.0), vec2(1.0));

    // 6. Sampling + 3D Stereoscopy + Glitch RGB Split (with optional FXAA/RGSS AA & Background/Gaussian Blur)
    vec3 rgb;
    vec3 centerMedia = sampleBlurredBackground(uv, dstSize, gfxAA, blurMode, blurStr, blurRad);
    if (fxStereo) {
        float stDepth = clamp(ubuf.fxP[3].y, 0.2, 2.5);
        float stMouse = clamp(ubuf.fxP[3].z, 0.0, 2.0);
        float stSat   = clamp(ubuf.fxP[3].w, 0.0, 1.5);
        float stereoMix = clamp(iStereo * 1.15, 0.0, 1.0);
        vec3 centerCol = (stereoMix < 0.999 && ubuf.viz.z > 0.5)
            ? composeAudioViz(centerMedia, uv)
            : centerMedia;
        float depth = mix(0.35, 1.0, toLuma(centerCol));
        float mouseShift = (mousePos.x - 0.5) * 0.008 * stMouse;
        float sep = ((0.0035 + 0.0115 * iStereo) * stDepth + (kickPulse * 0.014 + audioBass * 0.007) * rStereo) * depth + mouseShift;
        if (fxGlitch) {
            sep += (0.004 + 0.014 * glitchBurst) * iGlitch * glitchRgbMul * (0.5 + glitchBlock);
        }

        vec3 leftEye = sampleScene(clamp(uv - vec2(sep, 0.0), vec2(0.0), vec2(1.0))).rgb;
        vec3 rightEye = sampleScene(clamp(uv + vec2(sep, 0.0), vec2(0.0), vec2(1.0))).rgb;

        vec3 stereoRgb;
        if (fxBw) {
            float lL = toLuma(leftEye);
            float lR = toLuma(rightEye);
            stereoRgb = vec3(lL, lR, lR);
        } else {
            float rChan = dot(leftEye, vec3(0.75, 0.20, 0.05));
            float gChan = dot(rightEye, vec3(0.05, 0.85, 0.10));
            float bChan = dot(rightEye, vec3(0.02, 0.13, 0.85));
            stereoRgb = vec3(rChan, gChan, bChan);
        }
        float sLuma = toLuma(stereoRgb);
        stereoRgb = mix(vec3(sLuma), stereoRgb, stSat);
        rgb = mix(centerCol, stereoRgb, stereoMix);
    } else if (fxGlitch) {
        float rgbShift = (0.002 + 0.012 * glitchBurst + 0.006 * glitchBlock) * iGlitch * glitchRgbMul;
        vec2 totalShift = vec2(rgbShift, 0.0);
        if (fxCrt) {
            totalShift += crtNorm * (0.0022 * iCrt * clamp(ubuf.fxP[4].w, 0.0, 2.0) * length(crtNorm));
        }
        float r = sampleScene(clamp(uv + totalShift, vec2(0.0), vec2(1.0))).r;
        float g = (ubuf.viz.z > 0.5 ? composeAudioViz(centerMedia, uv) : centerMedia).g;
        float b = sampleScene(clamp(uv - totalShift, vec2(0.0), vec2(1.0))).b;
        rgb = vec3(r, g, b);
    } else if (fxCrt) {
        float crtChroma = clamp(ubuf.fxP[4].w, 0.0, 2.0) * (1.0 + kickPulse * 0.85 * rCrt);
        float edgeDist = length(crtNorm);
        vec2 convOff = crtNorm * (0.0024 * iCrt * crtChroma * edgeDist) + vec2(0.0007 * iCrt * crtChroma, 0.0);
        float r = sampleScene(clamp(uv + convOff, vec2(0.0), vec2(1.0))).r;
        vec3 centerViz = (ubuf.viz.z > 0.5) ? composeAudioViz(centerMedia, uv) : centerMedia;
        float g = centerViz.g;
        float b = sampleScene(clamp(uv - convOff, vec2(0.0), vec2(1.0))).b;
        rgb = vec3(r, g, b);

        // Warm horizontal electron-beam phosphor halation on bright areas (flares on kick!)
        // Reuse centerViz delta instead of re-evaluating composeAudioViz() 2 extra times!
        vec2 hOff = vec2(2.2 / dstSize.x, 0.0) * (1.0 + iCrt + kickPulse * 0.75 * rCrt);
        vec3 hL = sampleMediaScene(clamp(uv - hOff, vec2(0.0), vec2(1.0))).rgb;
        vec3 hR = sampleMediaScene(clamp(uv + hOff, vec2(0.0), vec2(1.0))).rgb;
        vec3 vizBoost = max(rgb - centerMedia, vec3(0.0)) * 0.65;
        vec3 phosphorGlow = max((hL + hR) * 0.5 + vizBoost - vec3(0.32), vec3(0.0)) * (0.55 + kickPulse * 0.85 * rCrt);
        rgb += phosphorGlow * iCrt;
    } else {
        rgb = (ubuf.viz.z > 0.5) ? composeAudioViz(centerMedia, uv) : centerMedia;
    }

    // 6b. Media Overlay Layer (GIF / animated WebP / MP4 / WebM / transparent PNG)
    if (hasOverlay) {
        vec4 ovSample = sampleMedia(
            texOv0,
            texOvU,
            texOvV,
            uv,
            dstSize,
            ubuf.ovSizes.xy,
            ubuf.ovSizes.z,
            ubuf.ovParams.y,
            ubuf.ovSizes.w,
            0.0
        );
        vec2 ovFuv = computeFitUv(uv, dstSize, ubuf.ovSizes.xy, ubuf.ovSizes.z);
        if (ovFuv.x >= 0.0 && ovFuv.x <= 1.0 && ovFuv.y >= 0.0 && ovFuv.y <= 1.0) {
            rgb = blendOverlayColor(rgb, ovSample, ubuf.ovParams.z, ubuf.ovParams.w);
        }
    }

    // 7. Bloom glow (flares dynamically with kick/bass — awesome for Ambilight/LED strips!)
    // Sample media neighbors without 4x redundant composeAudioViz() calls, and fold in the
    // already-rendered visualizer/overlay bright delta so both wallpaper & equalizer glow!
    if (fxBloom) {
        float blAudio  = (kickPulse * 1.15 + audioBass * 0.65) * rBloom;
        float blThresh = clamp(ubuf.fxP[5].y - blAudio * 0.22, 0.04, 0.95);
        float blRadius = clamp(ubuf.fxP[5].z, 0.3, 2.5);
        float blSat    = clamp(ubuf.fxP[5].w, 0.5, 2.0);
        vec2 off = vec2(3.5 / dstSize.x, 3.5 / dstSize.y) * blRadius * (1.0 + iBloom * 1.5 + blAudio * 1.35);
        vec3 b0 = sampleMediaScene(clamp(uv + vec2( off.x,  off.y), vec2(0.0), vec2(1.0))).rgb;
        vec3 b1 = sampleMediaScene(clamp(uv + vec2(-off.x,  off.y), vec2(0.0), vec2(1.0))).rgb;
        vec3 b2 = sampleMediaScene(clamp(uv + vec2( off.x, -off.y), vec2(0.0), vec2(1.0))).rgb;
        vec3 b3 = sampleMediaScene(clamp(uv + vec2(-off.x, -off.y), vec2(0.0), vec2(1.0))).rgb;
        vec3 vizDelta = max(rgb - centerMedia, vec3(0.0)) * 0.85;
        vec3 avg = (b0 + b1 + b2 + b3) * 0.25 + vizDelta;
        vec3 bright = max(avg - vec3(blThresh), vec3(0.0)) * 2.1;
        float bLuma = toLuma(bright);
        bright = mix(vec3(bLuma), bright, blSat);
        rgb += bright * (0.9 * iBloom + blAudio * 0.95);
    }

    // 8. Neon edge-detection outlines + kick-reactive perimeter ambient glow (for LED/Ambilight!)
    if (fxNeon) {
        float neKick  = (kickPulse * 1.35 + audioBass * 0.60) * rNeon;
        float neHigh  = highPulse * 0.55 * rNeon;
        float neSens  = clamp(ubuf.fxP[8].y, 0.3, 2.5) * (1.0 + neKick * 0.45);
        float neHue   = fract(ubuf.fxP[8].z);
        float neBgDim = clamp(ubuf.fxP[8].w, 0.0, 1.0);
        vec2 px = vec2(1.5 / dstSize.x, 1.5 / dstSize.y) * (1.0 + neKick * 0.55);
        float lL = toLuma(sampleScene(clamp(uv - vec2(px.x, 0.0), vec2(0.0), vec2(1.0))).rgb);
        float lR = toLuma(sampleScene(clamp(uv + vec2(px.x, 0.0), vec2(0.0), vec2(1.0))).rgb);
        float lU = toLuma(sampleScene(clamp(uv - vec2(0.0, px.y), vec2(0.0), vec2(1.0))).rgb);
        float lD = toLuma(sampleScene(clamp(uv + vec2(0.0, px.y), vec2(0.0), vec2(1.0))).rgb);
        float edge = clamp(length(vec2(lR - lL, lD - lU)) * (3.6 * neSens), 0.0, 1.0);
        vec3 colA = hueToRgb(fract(0.51 + neHue));
        vec3 colB = hueToRgb(fract(0.88 + neHue));
        vec3 neonCol = mix(colA, colB, clamp(uv.x * 0.7 + uv.y * 0.3, 0.0, 1.0));
        vec3 darkBg = rgb * mix(1.0, 1.0 - neBgDim * 0.85, iNeon);
        rgb = darkBg + neonCol * edge * (1.25 * iNeon + (neKick * 1.15 + neHigh) * max(0.35, iNeon));

        // Subtle perimeter neon aura on kick beats (amplifies screen-edge LED strips beautifully!)
        if (neKick > 0.02) {
            vec2 edgeDist = min(vTexCoord, 1.0 - vTexCoord);
            float borderProx = 1.0 - smoothstep(0.0, 0.14, min(edgeDist.x, edgeDist.y));
            rgb += neonCol * (borderProx * neKick * 0.28 * max(0.35, iNeon));
        }
    }

    // 9. Retro color quantization & optional pixel grid
    if (fxPixel) {
        float levels = clamp(ubuf.fxP[6].z, 3.0, 32.0);
        float gridStr = clamp(ubuf.fxP[6].w, 0.0, 1.0);
        vec3 quant = floor(rgb * levels + 0.5) / levels;
        rgb = mix(rgb, quant, 0.72 * iPixel);
        if (gridStr > 0.01) {
            float gEdge = step(0.90, pixelFrac.x) + step(0.90, pixelFrac.y);
            rgb *= 1.0 - clamp(gEdge, 0.0, 1.0) * 0.35 * gridStr * iPixel;
        }
    }

    // 10. Color grading (B&W, Sepia, Vaporwave, Thermal) with per-effect audio reactivity
    if (fxBw && !fxStereo) {
        float bwContrast = clamp(ubuf.fxP[0].y, 0.5, 2.0) + kickPulse * 0.35 * rBw;
        float bwBright   = clamp(ubuf.fxP[0].z, 0.5, 1.5) * (1.0 + kickPulse * 0.14 * rBw);
        float bwTint     = clamp(ubuf.fxP[0].w, -1.0, 1.0);
        float luma = toLuma(rgb);
        luma = clamp((luma - 0.5) * bwContrast + 0.5, 0.0, 1.0) * bwBright;
        vec3 mono = vec3(luma);
        vec3 tintVec = bwTint >= 0.0
            ? mix(vec3(1.0), vec3(1.08, 1.01, 0.90), bwTint)
            : mix(vec3(1.0), vec3(0.88, 0.96, 1.10), -bwTint);
        // Kick momentarily bleeds a flash of color back through the monochrome grade
        float bwMix = clamp(iBw * (1.0 - kickPulse * 0.42 * rBw), 0.0, 1.0);
        rgb = mix(rgb, clamp(mono * tintVec, 0.0, 1.0), bwMix);
    }

    if (fxSepia) {
        float sepWarmth = clamp(ubuf.fxP[7].y, 0.5, 1.6) + (kickPulse * 0.25 + audioMid * 0.15) * rSepia;
        float sepContr  = clamp(ubuf.fxP[7].z, 0.6, 1.6);
        float sepVig    = clamp(ubuf.fxP[7].w, 0.0, 1.5) * (1.0 - clamp(kickPulse * 0.28 * rSepia, 0.0, 0.45));
        vec3 sep = vec3(
            dot(rgb, vec3(0.393, 0.769, 0.189)) * (0.85 + 0.15 * sepWarmth),
            dot(rgb, vec3(0.349, 0.686, 0.168)),
            dot(rgb, vec3(0.272, 0.534, 0.131)) / (0.75 + 0.25 * sepWarmth)
        );
        sep = clamp((sep - 0.5) * sepContr + 0.5, 0.0, 1.0);
        sep = mix(vec3(0.06, 0.04, 0.02), sep, 0.94);
        sep *= 1.0 + (kickPulse * 0.20 + audioMid * 0.12) * rSepia;
        vec2 sUv = (vTexCoord - 0.5) * 2.0;
        sep *= clamp(1.0 - dot(sUv, sUv) * (0.24 * sepVig), 0.35, 1.0);
        rgb = mix(rgb, clamp(sep, 0.0, 1.0), iSepia);
    }

    if (fxVaporwave) {
        float vBeat = (kickPulse * 0.75 + audioMid * 0.40) * rVapor;
        float vPink = clamp(ubuf.fxP[9].y, 0.2, 2.0) * (1.0 + vBeat * 0.55);
        float vCyan = clamp(ubuf.fxP[9].z, 0.2, 2.0) * (1.0 + (audioBass * 0.50 + highPulse * 0.35) * rVapor);
        float vHue  = fract(ubuf.fxP[9].w + kickPulse * 0.06 * rVapor);
        float luma = toLuma(rgb);
        vec3 shadowCol = mix(vec3(0.14, 0.06, 0.42), hueToRgb(fract(0.72 + vHue)) * 0.45, vHue > 0.01 ? 0.8 : 0.0);
        vec3 midCol    = mix(vec3(0.06, 0.72, 0.90), hueToRgb(fract(0.52 + vHue)), vHue > 0.01 ? 0.8 : 0.0) * vCyan;
        vec3 highCol   = mix(vec3(1.00, 0.28, 0.72), hueToRgb(fract(0.90 + vHue)), vHue > 0.01 ? 0.8 : 0.0) * vPink;
        vec3 synth = luma < 0.5
            ? mix(shadowCol, midCol, luma * 2.0)
            : mix(midCol, highCol, (luma - 0.5) * 2.0);
        vec3 boosted = mix(rgb * vec3(1.0 + 0.12 * vPink, 0.88, 1.0 + 0.18 * vCyan), clamp(synth, 0.0, 1.0), clamp(0.55 + vBeat * 0.22, 0.0, 0.88));
        rgb = mix(rgb, boosted * (1.0 + kickPulse * 0.18 * rVapor), iVaporwave);
    }

    if (fxThermal) {
        float thContr  = clamp(ubuf.fxP[12].y, 0.5, 2.0) + kickPulse * 0.30 * rThermal;
        float thBias   = clamp(ubuf.fxP[12].z, -0.4, 0.4) + (kickPulse * 0.22 + audioBass * 0.12) * rThermal;
        float thInvert = clamp(ubuf.fxP[12].w, 0.0, 1.0);
        float heat = clamp((toLuma(rgb) * 1.08 - 0.5) * thContr + 0.5 + thBias, 0.0, 1.0);
        heat = mix(heat, 1.0 - heat, thInvert);
        rgb = mix(rgb, thermalPalette(heat), iThermal);
    }

    // 11. Raindrop specular & underwater caustics
    if (fxRain) {
        rgb += vec3(rainHighlight * 0.35 * iRain);
    }
    if (fxRipple) {
        rgb += vec3(0.06, 0.14, 0.18) * rippleCaustic * iRipple;
    }

    // 12. Matrix digital rain
    if (fxMatrix) {
        float mxSpeed   = clamp(ubuf.fxP[11].y, 0.2, 2.5);
        float mxDensity = clamp(ubuf.fxP[11].z, 0.4, 2.0);
        float mxHue     = fract(ubuf.fxP[11].w);
        float cols = max(24.0, floor(64.0 * mxDensity));
        float rows = max(12.0, floor(cols / aspect));
        vec2 mCoord = vec2(vTexCoord.x * cols, vTexCoord.y * rows);
        vec2 cell = floor(mCoord);
        vec2 local = fract(mCoord);

        float colSeed = hash11(cell.x * 19.17 + 3.1);
        float speed = (4.0 + colSeed * 9.0) * mxSpeed;
        float headY = fract(colSeed * 7.3 + timeSec * speed / max(rows, 1.0));
        float distBehind = fract(headY - vTexCoord.y);
        float trailLen = 0.22 + 0.38 * hash11(cell.x * 7.7);
        float trail = pow(clamp(1.0 - distBehind / trailLen, 0.0, 1.0), 2.2);

        float glyphStep = floor(timeSec * (5.0 + colSeed * 6.0) * mxSpeed);
        vec2 sub = floor(local * vec2(4.0, 5.0));
        float glyphBit = step(0.45, hash12(cell * 3.1 + sub * 11.7 + glyphStep * 0.13));
        float margin = step(0.15, local.x) * step(local.x, 0.85) * step(0.12, local.y) * step(local.y, 0.88);
        float glyph = glyphBit * margin;

        float isHead = smoothstep(0.025, 0.0, distBehind);
        vec3 baseMatrixCol = mix(vec3(0.02, 0.85, 0.28), hueToRgb(mxHue), abs(mxHue - 0.33) < 0.02 ? 0.0 : 0.92);
        vec3 rainCol = mix(baseMatrixCol, mix(baseMatrixCol, vec3(1.0), 0.75), isHead);
        vec3 matrixTinted = mix(rgb, rgb * mix(vec3(0.45), baseMatrixCol * 0.95, 0.65), 0.45 * iMatrix);
        float mxBeat = 1.0 + (kickPulse * 1.25 + highPulse * 0.75) * rMatrix;
        rgb = matrixTinted + rainCol * glyph * (trail * 0.95 + isHead * 0.7) * iMatrix * mxBeat;
    }

    // 13. Digital glitch scanlines & burst sparks
    if (fxGlitch) {
        float scan = sin(vTexCoord.y * dstSize.y * 1.5707963);
        rgb *= 1.0 - (0.06 + 0.07 * glitchBurst) * iGlitch * (0.5 - 0.5 * scan);

        if (glitchBlock > 0.5 && glitchBurst > 0.15) {
            float spark = (hash12(floor(vTexCoord * vec2(220.0, 140.0)) + floor(timeSec * 24.0)) - 0.5);
            rgb += vec3(spark * 0.18 * iGlitch);
        }
    }

    // 14. Authentic CRT beam-modulated scanlines, RGB phosphor mask & convex glass sheen
    if (fxCrt) {
        float crtScan   = clamp(ubuf.fxP[4].z, 0.0, 2.0);
        float crtChroma = clamp(ubuf.fxP[4].w, 0.0, 2.0);
        float luma = toLuma(rgb);

        float tvLines = min(dstSize.y * 0.36, 360.0);
        float scanWave = 0.5 + 0.5 * sin(crtUv.y * tvLines * 6.2831853);
        float scanDepth = mix(0.34, 0.11, smoothstep(0.10, 0.90, luma)) * iCrt * crtScan;
        rgb *= 1.0 - clamp(scanDepth, 0.0, 0.72) * (1.0 - scanWave);

        float pxX = floor(vTexCoord.x * dstSize.x);
        float pxY = floor(vTexCoord.y * dstSize.y);
        float subpx = mod(pxX, 3.0);
        vec3 grille = subpx < 0.5
            ? vec3(1.14, 0.93, 0.93)
            : (subpx < 1.5 ? vec3(0.93, 1.14, 0.93) : vec3(0.93, 0.93, 1.14));
        float slotBreak = 1.0 - 0.08 * step(3.5, mod(pxY + floor(pxX / 3.0) * 2.0, 4.0));
        rgb *= mix(vec3(1.0), grille * slotBreak, clamp(0.52 * iCrt * crtScan, 0.0, 0.85));

        rgb *= 1.0 + 0.12 * iCrt * min(crtScan, 1.3) + kickPulse * 0.14 * iCrt * rCrt;

        vec2 c = crtNorm;
        float r2 = dot(c, c);
        vec2 glintPos = c - vec2(-0.32, -0.38);
        float glassGlint = exp(-dot(glintPos * vec2(1.15, 1.65), glintPos * vec2(1.15, 1.65)) * 3.8);
        rgb += vec3(0.055, 0.062, 0.072) * glassGlint * iCrt * crtChroma;

        float edgeShade = 1.0 - (0.09 * r2 + 0.04 * r2 * r2) * iCrt * clamp(ubuf.fxP[4].y, 0.2, 2.0);
        rgb *= clamp(edgeShade, 0.58, 1.0);
    }

    // 15. Film grain, flicker, scratches, dust & vignette
    if (fxFilm) {
        float flGrain   = clamp(ubuf.fxP[2].y, 0.0, 2.0) * (1.0 + highPulse * 0.75 * rFilm);
        float flScratch = clamp(ubuf.fxP[2].z, 0.0, 2.0) * (1.0 + highPulse * 0.90 * rFilm);
        float flVig     = clamp(ubuf.fxP[2].w, 0.0, 2.0);

        float flicker = (hash11(filmTick * 4.73) - 0.5) * 0.08 * iFilm * flVig + kickPulse * 0.16 * iFilm * rFilm;
        rgb *= (1.0 + flicker);

        if (!fxBw && !fxSepia && !fxThermal) {
            vec3 warmTint = vec3(1.04, 1.00, 0.93);
            rgb = mix(rgb, rgb * warmTint, 0.45 * iFilm);
        }

        vec2 grainCoord = floor(vTexCoord * dstSize * 0.65);
        float grain = hash12(grainCoord + vec2(filmTick * 11.7, filmTick * 3.1)) - 0.5;
        rgb += vec3(grain * 0.16 * iFilm * flGrain);

        float scratchX1 = hash11(floor(filmTick * 0.5) * 17.3);
        float scratchX2 = hash11(floor(filmTick * 0.33) * 41.9 + 9.0);
        float d1 = abs(vTexCoord.x - scratchX1);
        float d2 = abs(vTexCoord.x - scratchX2);
        float s1 = step(0.68, hash11(filmTick * 2.1)) * (1.0 - smoothstep(0.0, 0.0014, d1));
        float s2 = step(0.78, hash11(filmTick * 3.7)) * (1.0 - smoothstep(0.0, 0.0010, d2));
        rgb += vec3((s1 * 0.28 - s2 * 0.22) * iFilm * flScratch);

        vec2 dustCell = floor(vTexCoord * vec2(48.0, 28.0));
        float dustRand = hash12(dustCell + filmTick * 0.71);
        if (dustRand > (0.9965 - 0.002 * max(0.0, flScratch - 1.0))) {
            vec2 local = fract(vTexCoord * vec2(48.0, 28.0)) - 0.5;
            float speck = 1.0 - smoothstep(0.05, 0.22, length(local));
            rgb = mix(rgb, vec3(0.08), speck * 0.65 * iFilm * min(flScratch, 1.4));
        }

        vec2 vigUv = (vTexCoord - 0.5) * 2.0;
        float vig = 1.0 - dot(vigUv, vigUv) * (0.28 * iFilm * flVig);
        rgb *= clamp(vig, 0.25, 1.0);
    }

    // 15b. Optical Glints, 4-Point Diamond Starbursts & Cinematic Anamorphic Lens Flares (audio-reactive!)
    if (fxGlints && iGlints > 0.001) {
        float glDens  = clamp(ubuf.fxP[14].y, 0.3, 2.5);
        float glSize  = clamp(ubuf.fxP[14].z, 0.4, 2.2);
        float glColor = clamp(ubuf.fxP[14].w, 0.0, 1.0);
        float glBeat  = (kickPulse * 0.85 + audioBass * 0.45) * rGlints;
        float glSpark = (highPulse * 1.15 + audioHigh * 0.55) * rGlints;

        vec3 glintAcc = vec3(0.0);
        float sceneLuma = toLuma(rgb);
        // Glints catch extra brightness over luminous areas of the wallpaper while still twinkling in dark sky
        float lumaCatch = mix(0.55, 1.45, smoothstep(0.18, 0.85, sceneLuma));

        // Layer A & B: Parallax floating 4-point diamond starburst glints + soft bokeh orbs
        for (int l = 0; l < 2; ++l) {
            float fl = float(l);
            float gridScale = mix(11.0, 19.0, fl) * sqrt(glDens);
            vec2 drift = vec2(timeSec * mix(0.018, -0.026, fl), -timeSec * mix(0.014, 0.022, fl));
            vec2 parallaxOff = (mousePos - 0.5) * mix(0.035, 0.075, fl);
            vec2 p = vec2((vTexCoord.x + drift.x + parallaxOff.x) * aspect, vTexCoord.y + drift.y + parallaxOff.y) * gridScale;
            vec2 cell = floor(p);
            vec2 gv = fract(p) - 0.5;

            float r1 = hash12(cell * 1.37 + fl * 41.7 + 3.1);
            float thresh = clamp(0.86 - 0.14 * glDens, 0.45, 0.94);
            if (r1 > thresh) {
                float r2 = hash12(cell * 2.91 + fl * 17.3 + 9.4);
                float r3 = hash12(cell * 4.13 + fl * 29.1 + 1.7);
                vec2 center = (vec2(r2, r3) - 0.5) * 0.56;
                vec2 d = (gv - center) / (glSize * (0.65 + 0.55 * r2));
                float dist = length(d);

                float twinkle = pow(0.5 + 0.5 * sin(timeSec * (1.8 + r2 * 3.4) + r3 * 6.28318), 2.2);
                float flash = twinkle * (0.65 + glSpark * 1.15);

                // Crisp diamond core + 4-point diffraction cross rays + soft bokeh halo
                float core = exp(-dist * 11.5);
                float rayH = exp(-abs(d.y) * 32.0) * exp(-abs(d.x) * 4.2);
                float rayV = exp(-abs(d.x) * 32.0) * exp(-abs(d.y) * 4.2);
                float bokeh = smoothstep(0.42, 0.14, dist) * 0.18;
                float shape = (core * 0.85 + (rayH + rayV) * 0.62 + bokeh) * flash * mix(0.85, 0.55, fl);

                vec3 warmWhite = mix(vec3(1.0, 0.97, 0.90), vec3(0.82, 0.94, 1.0), r2);
                vec3 prismCol  = mix(ubuf.pal0.rgb, hueToRgb(fract(r3 + timeSec * 0.04)), 0.55);
                vec3 gCol = mix(warmWhite, prismCol, glColor * 0.72);
                glintAcc += gCol * shape * lumaCatch;
            }
        }

        // Layer C: Cinematic optical lens flare & opposing prismatic ghost discs along optical axis
        vec2 flareSrc = vec2(
            0.22 + 0.12 * sin(timeSec * 0.24) + (mousePos.x - 0.5) * 0.36,
            0.24 + 0.08 * cos(timeSec * 0.19) + (mousePos.y - 0.5) * 0.28
        );
        vec2 dSrc = (vTexCoord - flareSrc) * vec2(aspect, 1.0);
        float rSrc = length(dSrc);
        float flareScale = glSize * (1.0 + glBeat * 0.45);

        // Horizontal anamorphic cinema streak + soft sun/light halo
        float anamStreak = exp(-abs(dSrc.y) * (58.0 / flareScale)) * exp(-abs(dSrc.x) * (2.6 / flareScale));
        float srcHalo = exp(-rSrc * (6.5 / flareScale)) * 0.42;
        vec3 anamCol = mix(vec3(0.96, 0.98, 1.0), mix(vec3(0.28, 0.84, 1.0), ubuf.pal0.rgb, 0.45), glColor);
        glintAcc += anamCol * (anamStreak * 0.48 + srcHalo) * (0.55 + glBeat * 0.85);

        // 3 opposing lens-element ghost discs projected across screen center
        vec2 axis = vec2(0.5) - flareSrc;
        for (int g = 0; g < 3; ++g) {
            float fg = float(g);
            float t = mix(0.65, 1.75, fg * 0.5);
            vec2 gPos = flareSrc + axis * t;
            vec2 gd = (vTexCoord - gPos) * vec2(aspect, 1.0);
            float gDist = length(gd);
            float gRad = mix(0.032, 0.072, fg * 0.5) * flareScale;
            float disc = smoothstep(gRad, gRad * 0.55, gDist) * (0.28 + 0.72 * smoothstep(gRad * 0.35, gRad * 0.92, gDist));
            vec3 ghostCol = mix(
                vec3(0.95, 0.92, 0.88),
                hueToRgb(fract(0.52 + fg * 0.16 + glColor * 0.2)),
                0.25 + 0.65 * glColor
            );
            glintAcc += ghostCol * disc * (0.14 + glBeat * 0.16);
        }

        rgb += glintAcc * (0.78 * iGlints);
    }

    // 16 & 17. Default clean overlay path (when vizApplyFx is disabled)
    if (ubuf.viz.z <= 0.5) {
        rgb = composeAudioViz(rgb, vTexCoord);
    }

    // Gentle global bass luminance punch when audio reactivity is active
    if (audioBass > 0.05 && !fxVisualizer && !fxCircle && !hasAnyFx) {
        rgb *= 1.0 + audioBass * 0.12;
    }

    // Live Weather night-time gentle dimming & twilight shift
    float nightDim = clamp(ubuf.eqParams.z, 0.0, 0.5);
    if (nightDim > 0.001) {
        rgb *= mix(vec3(1.0), vec3(0.74, 0.79, 0.90), nightDim * 2.0);
    }

    // Live Procedural GPU Weather Layer (Snow, Fog, Rain, Thunderstorm, Sunbeams/Stars)
    float wMode = ubuf.weather.x;
    float wInt  = clamp(ubuf.weather.y, 0.0, 1.0);
    float wOp   = clamp(ubuf.eqParams.w, 0.0, 1.0);
    if (wMode > 0.5 && wInt > 0.005 && wOp > 0.005) {
        float wWind = clamp(ubuf.weather.z, 0.0, 1.4);
        bool wDay = ubuf.weather.w > 0.5;
        vec2 wUv = vTexCoord;

        if (wMode < 1.5) {
            // WEATHER 1: Multi-layer parallax Snow — crisp delicate flakes with natural size & brightness variance
            float snowAcc = 0.0;
            for (int l = 0; l < 3; ++l) {
                float fl = float(l);
                float cols = mix(52.0, 22.0, fl * 0.5);
                float fallSpeed = mix(0.075, 0.19, fl * 0.5);
                float windDrift = (0.035 + 0.15 * wWind) * mix(0.6, 1.4, fl * 0.5);

                vec2 p = vec2(wUv.x * aspect, wUv.y) * cols;
                p.y -= timeSec * fallSpeed * cols;
                p.x -= timeSec * windDrift * cols;

                vec2 cell = floor(p);
                vec2 f = fract(p) - 0.5;

                float r1 = hash12(cell + fl * 37.1);
                float r2 = hash12(cell * 1.7 + fl * 91.3 + 5.2);
                float r3 = hash12(cell * 2.3 + fl * 13.7 + 1.9);

                // Smoothly scale density from sparse gentle flurries (10%) to rich snowfall (100%)
                float densThresh = mix(mix(0.93, 0.96, fl * 0.5), mix(0.40, 0.64, fl * 0.5), wInt);
                if (r1 > densThresh) {
                    float flutter = sin(timeSec * (1.4 + r2 * 2.2) + r3 * 6.28318) * 0.16;
                    vec2 center = vec2((r2 - 0.5) * 0.56 + flutter, (r3 - 0.5) * 0.56);
                    float d = length(f - center);
                    float sizeVar = 0.55 + 0.65 * fract(r1 * 17.0);
                    float rad = mix(0.055, 0.125, fl * 0.5) * sizeVar;
                    float flake = smoothstep(rad, rad * mix(0.22, 0.08, fl * 0.5), d);
                    float brightVar = 0.52 + 0.48 * fract(r2 * 13.7);
                    float alpha = mix(0.38, 0.80, fl * 0.5) * brightVar;
                    snowAcc += flake * alpha;
                }
            }
            vec3 snowCol = wDay ? vec3(0.95, 0.98, 1.0) : vec3(0.76, 0.84, 0.96);
            float snowAlpha = clamp(snowAcc * (0.28 + 0.82 * wInt) * wOp, 0.0, 0.90 * wOp);
            rgb = mix(rgb, snowCol, snowAlpha);
        } else if (wMode < 2.5) {
            // WEATHER 2: Layered drifting atmospheric Fog / Mist
            float fogDrift = timeSec * (0.025 + 0.055 * wWind);
            vec2 q1 = vec2(wUv.x * 2.6 - fogDrift, wUv.y * 1.9);
            vec2 q2 = vec2(wUv.x * 5.1 - fogDrift * 1.65 + 3.7, wUv.y * 3.4 + 1.4);

            vec2 i1 = floor(q1); vec2 f1 = fract(q1); f1 = f1 * f1 * (3.0 - 2.0 * f1);
            float n1 = mix(
                mix(hash12(i1), hash12(i1 + vec2(1.0, 0.0)), f1.x),
                mix(hash12(i1 + vec2(0.0, 1.0)), hash12(i1 + vec2(1.0, 1.0)), f1.x),
                f1.y
            );
            vec2 i2 = floor(q2); vec2 f2 = fract(q2); f2 = f2 * f2 * (3.0 - 2.0 * f2);
            float n2 = mix(
                mix(hash12(i2), hash12(i2 + vec2(1.0, 0.0)), f2.x),
                mix(hash12(i2 + vec2(0.0, 1.0)), hash12(i2 + vec2(1.0, 1.0)), f2.x),
                f2.y
            );
            float mist = n1 * 0.65 + n2 * 0.35;
            float heightGrad = smoothstep(0.08, 0.98, wUv.y);
            float upperHaze = 0.16 * (0.5 + 0.5 * mist);
            float fogAlpha = clamp((heightGrad * (0.35 + 0.65 * mist) + upperHaze) * 0.72 * wInt * wOp, 0.0, 0.80 * wOp);
            vec3 fogCol = wDay ? vec3(0.84, 0.87, 0.90) : vec3(0.28, 0.34, 0.44);
            rgb = mix(rgb, fogCol, fogAlpha);
        } else if (wMode < 4.5) {
            // WEATHER 3: Atmospheric Rain | WEATHER 4: Thunderstorm (heavy rain + sheet lightning)
            bool isStorm = (wMode > 3.5);
            float rainAcc = 0.0;
            float slant = 0.07 + 0.24 * wWind + (isStorm ? 0.08 : 0.0);

            for (int l = 0; l < 3; ++l) {
                float fl = float(l);
                float cols = mix(78.0, 34.0, fl * 0.5);
                float rows = mix(10.0, 4.5, fl * 0.5);
                float speed = mix(1.45, 2.55, fl * 0.5) * (isStorm ? 1.25 : 1.0);

                vec2 p = vec2((wUv.x - wUv.y * slant) * aspect * cols, wUv.y * rows - timeSec * speed * rows);
                vec2 cell = floor(p);
                vec2 f = fract(p);

                float r1 = hash12(cell + fl * 53.7);
                float r2 = hash12(cell * 1.9 + fl * 19.3);
                float sparseT = mix(0.92, 0.96, fl * 0.5);
                float denseT  = isStorm ? mix(0.28, 0.46, fl * 0.5) : mix(0.42, 0.62, fl * 0.5);
                float densityThresh = mix(sparseT, denseT, wInt);
                if (r1 > densityThresh) {
                    float xOff = 0.2 + 0.6 * r2;
                    float dx = abs(f.x - xOff);
                    float width = mix(0.055, 0.042, fl * 0.5);
                    float tail = smoothstep(0.05, 0.78, f.y) * smoothstep(0.98, 0.78, f.y);
                    float streak = smoothstep(width, 0.0, dx) * tail;
                    rainAcc += streak * mix(0.30, 0.62, fl * 0.5);
                }
            }

            float bottomMist = smoothstep(0.76, 1.0, wUv.y) * (isStorm ? 0.22 : 0.12) * wInt;
            vec3 rainCol = wDay ? vec3(0.84, 0.90, 0.97) : vec3(0.64, 0.75, 0.90);
            if (isStorm) {
                rgb *= mix(1.0, 0.84, wInt * wOp * 0.8);
            }
            float rainAlpha = clamp((rainAcc * (0.25 + 0.85 * wInt) + bottomMist) * wOp, 0.0, 0.85 * wOp);
            rgb = mix(rgb, rainCol, rainAlpha);

            if (isStorm) {
                float cycle = 6.2;
                float slot = floor(timeSec / cycle);
                float localT = fract(timeSec / cycle) * cycle;
                float triggerChance = hash11(slot * 17.3 + 4.1);
                if (triggerChance > 0.32) {
                    float flashStart = 0.6 + hash11(slot * 9.1) * 2.8;
                    float dt = localT - flashStart;
                    if (dt >= 0.0 && dt < 0.75) {
                        float pulse1 = exp(-dt * 14.0);
                        float pulse2 = dt > 0.13 ? exp(-(dt - 0.13) * 16.0) * 0.72 : 0.0;
                        float flash = (pulse1 + pulse2) * wInt * wOp;
                        float skyX = 0.15 + hash11(slot * 31.7) * 0.70;
                        float skyGlow = exp(-length((wUv - vec2(skyX, 0.06)) * vec2(1.4, 2.2)) * 2.1);
                        vec3 boltCol = vec3(0.78, 0.88, 1.0);
                        rgb += boltCol * flash * (0.16 + 0.55 * skyGlow);
                    }
                }
            }
        } else {
            // WEATHER 5: Clear Sky — Warm volumetric Sunbeams (day) / Delicate twinkling Stars (night)
            if (wDay) {
                vec2 sunOrigin = vec2(0.88, -0.10);
                vec2 toSun = wUv - sunOrigin;
                float dist = length(vec2(toSun.x * aspect, toSun.y));
                float ang = atan(toSun.y, toSun.x * aspect);

                float rays = 0.5 + 0.5 * sin(ang * 11.0 + timeSec * 0.22);
                rays *= 0.5 + 0.5 * sin(ang * 19.0 - timeSec * 0.14 + 1.7);
                rays = pow(clamp(rays, 0.0, 1.0), 1.45);
                float falloff = exp(-dist * 1.25);
                float solarHalo = exp(-dist * 2.8) * 0.38;

                vec3 sunCol = vec3(1.0, 0.92, 0.74);
                rgb += sunCol * (rays * falloff * 0.32 + solarHalo) * wInt * wOp;
            } else {
                float skyMask = smoothstep(0.66, 0.08, wUv.y);
                if (skyMask > 0.01) {
                    vec2 sGrid = vec2(wUv.x * aspect, wUv.y) * 52.0;
                    vec2 cell = floor(sGrid);
                    vec2 f = fract(sGrid) - 0.5;
                    float r1 = hash12(cell * 1.37 + 11.3);
                    float starThresh = mix(0.985, 0.920, wInt);
                    if (r1 > starThresh) {
                        float r2 = hash12(cell * 2.71 + 3.9);
                        float r3 = hash12(cell * 3.13 + 7.1);
                        vec2 center = (vec2(r2, r3) - 0.5) * 0.65;
                        float d = length(f - center);
                        float twinkle = 0.55 + 0.45 * sin(timeSec * (1.8 + r2 * 3.0) + r3 * 6.28318);
                        float star = smoothstep(0.11, 0.01, d) * twinkle * skyMask;
                        vec3 starCol = mix(vec3(0.84, 0.91, 1.0), vec3(1.0, 0.95, 0.84), r2);
                        rgb += starCol * star * (0.85 * wOp);
                    }
                }
            }
        }
    }

    // 14. Graphics Quality Passes: Reflections, 2.5D Lighting & Post-Processing
    if (gfxRefl > 0.5) {
        // Reflections Mode 1: Glossy/Wet Floor Mirror along bottom 26% | Mode 2: + Parallax Screen Glass Sheen
        float horizonY = 0.74;
        if (vTexCoord.y > horizonY) {
            float floorT = clamp((vTexCoord.y - horizonY) / (1.0 - horizonY), 0.0, 1.0);
            float rippleX = sin(vTexCoord.y * 110.0 - timeSec * 2.8 + vTexCoord.x * 16.0) * (0.0022 * floorT);
            float rippleY = cos(vTexCoord.x * 48.0 + timeSec * 2.1) * (0.0018 * floorT);
            vec2 reflUv = vec2(
                clamp(uv.x + rippleX, 0.0, 1.0),
                clamp(horizonY - (vTexCoord.y - horizonY) * 1.15 + rippleY, 0.0, 1.0)
            );
            vec3 reflCol = sampleMediaScene(reflUv).rgb;
            if (ubuf.viz.z > 0.5 || hasAnyFx) {
                // Gently pick up bright reflections from equalizer/circle above the floor
                reflCol = mix(reflCol, composeAudioViz(reflCol, reflUv), 0.65);
            }
            // Fresnel reflectance grows smoothly toward the bottom edge with a soft horizon feather
            float horizonFeather = smoothstep(0.0, 0.18, floorT);
            float fresnel = horizonFeather * mix(0.10, 0.44, pow(floorT, 1.35)) * clamp(gfxStr, 0.1, 1.4);
            float reflLuma = toLuma(reflCol);
            vec3 tintRefl = mix(reflCol, reflCol * (0.85 + 0.35 * reflLuma), 0.5);
            rgb = mix(rgb, tintRefl, clamp(fresnel, 0.0, 0.58));
            // Subtle wet-horizon specular shimmer line
            float horizonLine = exp(-abs(vTexCoord.y - horizonY) * 160.0) * 0.10 * gfxStr;
            rgb += mix(vec3(0.85, 0.92, 1.0), ubuf.pal0.rgb, 0.35) * horizonLine;
        }
        if (gfxRefl > 1.5) {
            // Mode 2: Subtle diagonal anti-reflective glass sheen shifting with cursor parallax
            vec2 glassShift = (mousePos - 0.5) * 0.22;
            vec2 gPos = vTexCoord - 0.5 - glassShift;
            float diag = dot(gPos, vec2(0.72, 0.69));
            float sheen1 = exp(-pow((diag + 0.16) * 5.2, 2.0)) * 0.11;
            float sheen2 = exp(-pow((diag - 0.28) * 11.0, 2.0)) * 0.055;
            vec2 edgeDist = min(vTexCoord, 1.0 - vTexCoord);
            float rimFresnel = pow(1.0 - smoothstep(0.0, 0.22, min(edgeDist.x, edgeDist.y)), 2.2) * 0.10;
            vec3 glassTint = mix(vec3(0.92, 0.96, 1.0), ubuf.pal0.rgb, 0.25);
            rgb += glassTint * (sheen1 + sheen2 + rimFresnel) * gfxStr;
        }
    }

    if (gfxLit > 0.5) {
        // 2.5D normal-mapped lighting reconstructed cheaply from local media luminance gradient (2 extra taps)
        vec2 lPx = vec2(1.75 / dstSize.x, 1.75 / dstSize.y);
        float lC = toLuma(centerMedia);
        float lR = toLuma(sampleMediaScene(clamp(uv + vec2(lPx.x, 0.0), vec2(0.0), vec2(1.0))).rgb);
        float lD = toLuma(sampleMediaScene(clamp(uv + vec2(0.0, lPx.y), vec2(0.0), vec2(1.0))).rgb);
        vec3 N = normalize(vec3((lC - lR) * 5.5, (lC - lD) * 5.5, 1.0));
        vec3 V = vec3(0.0, 0.0, 1.0);

        if (gfxLit < 1.5) {
            // Mode 1: Studio Volumetric Lighting (key light + cool rim + micro-relief specular)
            vec3 Lkey = normalize(vec3(-0.36, -0.54, 0.76));
            vec3 Hkey = normalize(Lkey + V);
            float diff = clamp(dot(N, Lkey), 0.0, 1.0);
            float spec = pow(clamp(dot(N, Hkey), 0.0, 1.0), 22.0);
            float topKey = smoothstep(1.15, -0.10, vTexCoord.y);
            float ambientMod = mix(0.86, 1.12, topKey * 0.65 + diff * 0.35);
            rgb = mix(rgb, rgb * ambientMod, clamp(0.65 * gfxStr, 0.0, 1.0));
            vec3 specCol = mix(vec3(1.0, 0.97, 0.92), ubuf.pal0.rgb, 0.25);
            rgb += specCol * spec * (0.18 + 0.22 * lC) * gfxStr;
        } else {
            // Mode 2: Dynamic Cursor Spotlight + Audio-Reactive Accent Rim Lighting
            vec3 fragP = vec3(vTexCoord.x * aspect, vTexCoord.y, 0.0);
            vec3 lightP = vec3(mousePos.x * aspect, mousePos.y, 0.42);
            vec3 toL = lightP - fragP;
            float distL = length(toL);
            vec3 L = toL / max(distL, 0.001);
            vec3 H = normalize(L + V);

            float atten = 1.0 / (1.0 + distL * distL * 2.1);
            float diff = clamp(dot(N, L), 0.0, 1.0);
            float spec = pow(clamp(dot(N, H), 0.0, 1.0), 26.0);

            float beatGlow = (audioBass * 0.55 + kickPulse * 0.75) * audioPresence;
            vec3 spotCol = mix(vec3(1.0, 0.96, 0.90), ubuf.pal0.rgb, 0.38);
            vec3 rimCol  = mix(ubuf.pal0.rgb, ubuf.pal1.rgb, clamp(vTexCoord.x, 0.0, 1.0));

            float dimOutside = mix(0.84, 1.16, clamp(atten * (0.75 + 0.55 * diff), 0.0, 1.0));
            rgb = mix(rgb, rgb * dimOutside, clamp(0.75 * gfxStr, 0.0, 1.0));
            rgb += spotCol * (atten * (0.14 * diff + 0.34 * spec * (0.35 + 0.65 * lC))) * gfxStr;

            // Perimeter audio-reactive ambient light (glows around edges on bass/kick!)
            vec2 edgeD = min(vTexCoord, 1.0 - vTexCoord);
            float rimMask = pow(1.0 - smoothstep(0.0, 0.28, min(edgeD.x, edgeD.y)), 1.8);
            rgb += rimCol * rimMask * (0.08 + beatGlow * 0.28) * gfxStr;
        }
    }

    if (gfxPost > 0.5) {
        // Post-Processing Mode 1: Standard (ACES Filmic Tone Mapping + Vibrance + Subtle Vignette)
        // Post-Processing Mode 2: Ultra (+ Contrast-Adaptive Sharpening + HDR Highlight Bloom)
        float ppStr = clamp(gfxStr, 0.1, 1.5);
        if (gfxPost > 1.5) {
            // Lightweight Contrast-Adaptive Sharpening (CAS) bounded by local min/max (zero haloing)
            vec2 cPx = 1.0 / dstSize;
            vec3 nN = sampleMediaScene(clamp(uv + vec2(0.0, -cPx.y), vec2(0.0), vec2(1.0))).rgb;
            vec3 nS = sampleMediaScene(clamp(uv + vec2(0.0,  cPx.y), vec2(0.0), vec2(1.0))).rgb;
            vec3 nW = sampleMediaScene(clamp(uv + vec2(-cPx.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
            vec3 nE = sampleMediaScene(clamp(uv + vec2( cPx.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
            vec3 localMin = min(centerMedia, min(min(nN, nS), min(nW, nE)));
            vec3 localMax = max(centerMedia, max(max(nN, nS), max(nW, nE)));
            vec3 blur4 = (nN + nS + nW + nE) * 0.25;
            vec3 detail = centerMedia - blur4;
            float contrastWeight = clamp(1.0 - toLuma(localMax - localMin) * 1.1, 0.15, 1.0);
            rgb = clamp(rgb + detail * (0.55 * contrastWeight * ppStr), vec3(0.0), vec3(1.5));

            // Soft HDR highlight bloom lift before ACES compression
            vec3 hdrHi = max(rgb - vec3(0.70), vec3(0.0));
            rgb += hdrHi * (0.28 * ppStr);
        }

        // ACES Filmic Tone Mapping blended by graphicsStrength
        vec3 mapped = acesFilm(rgb * mix(1.0, 1.16, clamp(ppStr * 0.75, 0.0, 1.0)));
        rgb = mix(rgb, mapped, clamp(0.68 * ppStr, 0.0, 0.92));

        // Gentle cinematic vibrance (boosts muted colors more than already-saturated colors)
        float maxC = max(rgb.r, max(rgb.g, rgb.b));
        float minC = min(rgb.r, min(rgb.g, rgb.b));
        float sat = maxC - minC;
        float vibAmt = (gfxPost > 1.5 ? 0.22 : 0.14) * ppStr * (1.0 - sat);
        float pLuma = toLuma(rgb);
        rgb = mix(vec3(pLuma), rgb, 1.0 + vibAmt);

        // Soft filmic vignette
        vec2 vigUv = (vTexCoord - 0.5) * 2.0;
        float vigStr = (gfxPost > 1.5 ? 0.22 : 0.14) * ppStr;
        rgb *= clamp(1.0 - dot(vigUv, vigUv) * vigStr, 0.55, 1.0);
    }

    // 15. Dedicated Customizable Vignette (shape mode 0..5, strength, radius, softness & custom color)
    if (hasVig) {
        float vStr  = clamp(ubuf.vigCfg.y, 0.0, 1.0);
        float vRad  = clamp(ubuf.vigCfg.z, 0.10, 1.20);
        float vSoft = max(0.03, clamp(ubuf.vigCfg.w, 0.03, 1.0));
        float vMode = ubuf.vigColor.w;
        vec2 vCoord = (vTexCoord - 0.5) * 2.0;

        float vMask = 0.0;
        if (vMode < 0.5) {
            // Mode 0: Classic elliptical / radial vignette
            float vDist = length(vCoord);
            vMask = smoothstep(vRad, vRad + vSoft, vDist);
        } else if (vMode < 1.5) {
            // Mode 1: Horizontal bands (top & bottom cinema letterbox fade)
            float vDist = abs(vCoord.y);
            vMask = smoothstep(vRad * 0.85, vRad * 0.85 + vSoft * 0.85, vDist);
        } else if (vMode < 2.5) {
            // Mode 2: Vertical bands (left & right curtain fade)
            float vDist = abs(vCoord.x);
            vMask = smoothstep(vRad * 0.85, vRad * 0.85 + vSoft * 0.85, vDist);
        } else if (vMode < 3.5) {
            // Mode 3: Rectangular 4-side frame bands
            float vDist = max(abs(vCoord.x), abs(vCoord.y));
            vMask = smoothstep(vRad * 0.85, vRad * 0.85 + vSoft * 0.85, vDist);
        } else if (vMode < 4.5) {
            // Mode 4: Horizontal striped / Venetian-blind vignette (top/bottom + edges)
            float baseDist = mix(abs(vCoord.y), length(vCoord) * 0.82, 0.35);
            float baseFade = smoothstep(vRad * 0.78, vRad * 0.78 + vSoft * 0.90, baseDist);
            float stripes = smoothstep(0.15, 0.85, 0.5 + 0.5 * sin(vTexCoord.y * 44.0 * 6.2831853));
            vMask = baseFade * mix(0.42, 1.0, stripes);
        } else {
            // Mode 5: Vertical striped / fluted-curtain vignette (left/right + edges)
            float baseDist = mix(abs(vCoord.x), length(vCoord) * 0.82, 0.35);
            float baseFade = smoothstep(vRad * 0.78, vRad * 0.78 + vSoft * 0.90, baseDist);
            float stripes = smoothstep(0.15, 0.85, 0.5 + 0.5 * sin(vTexCoord.x * (44.0 * aspect) * 6.2831853));
            vMask = baseFade * mix(0.42, 1.0, stripes);
        }

        rgb = mix(rgb, ubuf.vigColor.rgb, clamp(vMask * vStr, 0.0, 1.0));
    }

    rgb = clamp(rgb, 0.0, 1.0);
    fragColor = vec4(rgb * opacity, opacity);
}
