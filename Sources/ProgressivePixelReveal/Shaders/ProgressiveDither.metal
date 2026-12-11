#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>

using namespace metal;

namespace {

/// Standard 8x8 Bayer ordered dithering threshold in (0, 1).
inline float bayer8x8(int2 coord) {
    int x = coord.x & 7;
    int y = coord.y & 7;
    int v = 0;
    for (int bit = 0; bit < 3; bit++) {
        int mask = 1 << bit;
        int bx = (x & mask) ? 1 : 0;
        int by = (y & mask) ? 1 : 0;
        int q = ((bx ^ by) << 1) | by;
        v = (v << 2) | q;
    }
    return (float(v) + 0.5) / 64.0;
}

/// Deterministic fast hash in [0, 1) for breaking 8x8 tile repetition.
inline float hash21(int2 p) {
    float2 fp = float2(p);
    float h = dot(fp, float2(127.1, 311.7));
    return fract(sin(h) * 43758.5453123);
}

/// Uniform blue-noise-like cell fill order in [0, 1).
inline float organicCellOrder(int2 cell, int seed) {
    float b = bayer8x8(cell);
    int2 tile = int2(floor(float2(cell) / 8.0));
    float tileJitter = hash21(tile + int2(seed * 17, seed * 31));
    return fract(b + tileJitter);
}

/// 2x2 sub-cell box average for anti-aliased block downsampling.
inline float4 sampleBlockAverage(
    SwiftUI::Layer layer,
    float2 cellOrigin,
    float blockSize,
    float2 size
) {
    float2 minCoord = float2(0.5);
    float2 maxCoord = max(size - 0.5, minCoord);

    float2 p0 = clamp(cellOrigin + float2(0.25, 0.25) * blockSize, minCoord, maxCoord);
    float2 p1 = clamp(cellOrigin + float2(0.75, 0.25) * blockSize, minCoord, maxCoord);
    float2 p2 = clamp(cellOrigin + float2(0.25, 0.75) * blockSize, minCoord, maxCoord);
    float2 p3 = clamp(cellOrigin + float2(0.75, 0.75) * blockSize, minCoord, maxCoord);

    float4 s0 = float4(layer.sample(p0));
    float4 s1 = float4(layer.sample(p1));
    float4 s2 = float4(layer.sample(p2));
    float4 s3 = float4(layer.sample(p3));
    return (s0 + s1 + s2 + s3) * 0.25;
}

/// Unpremultiplies a SwiftUI half4 color into straight RGBA float4.
inline float4 unpremultiplyColor(half4 c) {
    float a = clamp(float(c.a), 0.0, 1.0);
    if (a <= 0.001) {
        return float4(0.0);
    }
    return float4(clamp(float3(c.rgb) / a, 0.0, 1.0), a);
}

/// Power-of-2 aligned horizontal cell count so every stage subdivides cleanly 2x2.
inline float colsForFullStage(int stage, float densityScale) {
    float base = max(8.0, round(32.0 * max(densityScale, 0.25)));
    switch (stage) {
        case 0: return base;        // 32 cols: coarse 1-bit monochrome
        case 1: return base * 2.0;  // 64 cols: 2x2 subdivided 1-bit monochrome
        case 2: return base * 2.0;  // 64 cols: 4-level grayscale
        case 3: return base * 4.0;  // 128 cols: 2x2 subdivided limited color
        default: return base * 4.0; // 128 cols: fine RGB / original reveal
    }
}

inline float colsForColorOnlyStage(int stage, float densityScale) {
    float base = max(8.0, round(32.0 * max(densityScale, 0.25)));
    switch (stage) {
        case 0: return base;        // 32 cols: coarse true-color pixels
        case 1: return base * 2.0;  // 64 cols: medium true-color pixels
        default: return base * 4.0; // 128 cols: fine true-color pixels / original reveal
    }
}

/// Returns the empty backdrop pixel (supports opaque light/dark paper OR transparent backdrop).
inline half4 renderEmptyBackdrop(
    float2 position,
    float4 backdropRGBA,
    SwiftUI::Layer layer
) {
    half4 orig = layer.sample(position);
    float outA = float(orig.a) * backdropRGBA.a;
    return half4(half3(backdropRGBA.rgb * outA), half(outA));
}

/// Full-spectrum stage renderer:
/// -1 = backdrop, 0 = coarse 1-bit, 1 = medium 1-bit, 2 = 4-level grayscale,
///  3 = harmonious limited color, 4 = fine RGB Bayer, 5 = original.
inline half4 renderFullStage(
    int stage,
    float2 position,
    float2 size,
    float densityScale,
    float4 inkRGBA,
    float4 backdropRGBA,
    SwiftUI::Layer layer
) {
    if (stage >= 5) {
        return layer.sample(position);
    }
    if (stage < 0) {
        return renderEmptyBackdrop(position, backdropRGBA, layer);
    }

    float cols = colsForFullStage(stage, densityScale);
    float blockSize = max(1.0, size.x / cols);
    int2 cell = int2(floor(position / blockSize));
    float2 cellOrigin = float2(cell) * blockSize;

    float4 premul = sampleBlockAverage(layer, cellOrigin, blockSize, size);
    float alpha = premul.a;
    if (alpha <= 0.001) {
        return half4(0.0h);
    }

    float3 rgb = clamp(premul.rgb / alpha, 0.0, 1.0);
    float luma = dot(rgb, float3(0.299, 0.587, 0.114));
    float lumaToned = clamp((luma - 0.04) / 0.86, 0.0, 1.0);
    float lumaLifted = pow(lumaToned, 0.85);

    // Preserve natural photo polarity in both Light Mode (dark ink on light paper)
    // and Dark Mode (light dots on dark studio backdrop) so dark images never invert!
    float inkLuma = dot(inkRGBA.rgb, float3(0.299, 0.587, 0.114));
    float bgLuma = dot(backdropRGBA.rgb, float3(0.299, 0.587, 0.114));
    bool isDarkBackdrop = (backdropRGBA.a > 0.05) && (inkLuma > bgLuma);

    float4 lowTone  = isDarkBackdrop ? backdropRGBA : inkRGBA;
    float4 highTone = isDarkBackdrop ? inkRGBA : backdropRGBA;

    float t = bayer8x8(cell);

    if (stage == 0 || stage == 1) {
        float bit = step(t, lumaLifted);
        float4 chosen = mix(lowTone, highTone, bit);
        float outA = alpha * chosen.a;
        return half4(half3(chosen.rgb * outA), half(outA));
    }

    if (stage == 2) {
        const float levels = 3.0;
        float q = clamp(floor(lumaLifted * levels + t) / levels, 0.0, 1.0);
        float4 chosen = mix(lowTone, highTone, q);
        float outA = alpha * chosen.a;
        return half4(half3(chosen.rgb * outA), half(outA));
    }

    float3 outRGB;
    if (stage == 3) {
        const float yLevels = 3.0;
        float qLuma = clamp(floor(luma * yLevels + t) / yLevels, 0.0, 1.0);
        float3 chromaOffset = rgb - float3(luma);
        float satScale = mix(0.65, 1.05, smoothstep(0.08, 0.35, length(chromaOffset)));
        float3 tinted = clamp(float3(qLuma) + chromaOffset * satScale, 0.0, 1.0);
        // Gently harmonize extremes with active palette's light/dark tones (when opaque)
        float bgBlend = backdropRGBA.a * 0.38;
        outRGB = mix(tinted, highTone.rgb, smoothstep(0.92, 1.0, qLuma) * bgBlend);
        outRGB = mix(outRGB, lowTone.rgb, (1.0 - smoothstep(0.0, 0.08, qLuma)) * 0.38);
    } else {
        const float levels = 4.0;
        float tR = bayer8x8(cell);
        float tG = bayer8x8(cell + int2(2, 0));
        float tB = bayer8x8(cell + int2(0, 2));
        float r = clamp(floor(rgb.r * levels + tR) / levels, 0.0, 1.0);
        float g = clamp(floor(rgb.g * levels + tG) / levels, 0.0, 1.0);
        float b = clamp(floor(rgb.b * levels + tB) / levels, 0.0, 1.0);
        outRGB = mix(float3(r, g, b), rgb, 0.25);
    }

    return half4(half3(outRGB * alpha), half(alpha));
}

/// Fast color-only stage renderer (for quick 0.4s-1.2s image-loading transitions):
/// -1 = backdrop, 0 = coarse color (32 cols), 1 = medium color (64 cols),
///  2 = fine color (128 cols), 3 = original full-resolution image.
inline half4 renderColorOnlyStage(
    int stage,
    float2 position,
    float2 size,
    float densityScale,
    float4 backdropRGBA,
    SwiftUI::Layer layer
) {
    if (stage >= 3) {
        return layer.sample(position);
    }
    if (stage < 0) {
        return renderEmptyBackdrop(position, backdropRGBA, layer);
    }

    float cols = colsForColorOnlyStage(stage, densityScale);
    float blockSize = max(1.0, size.x / cols);
    int2 cell = int2(floor(position / blockSize));
    float2 cellOrigin = float2(cell) * blockSize;

    float4 premul = sampleBlockAverage(layer, cellOrigin, blockSize, size);
    float alpha = premul.a;
    if (alpha <= 0.001) {
        return half4(0.0h);
    }

    float3 rgb = clamp(premul.rgb / alpha, 0.0, 1.0);

    // Subtle Bayer quantization on coarser blocks for tactile pixel texture,
    // staying faithful to the photo's real colors with zero monochrome flash.
    float t = bayer8x8(cell);
    float levels = (stage == 0) ? 5.0 : ((stage == 1) ? 7.0 : 10.0);
    float3 quantized = clamp(floor(rgb * levels + t) / levels, 0.0, 1.0);
    float blendToTrue = (stage == 0) ? 0.45 : ((stage == 1) ? 0.65 : 0.80);
    float3 outRGB = mix(quantized, rgb, blendToTrue);

    return half4(half3(outRGB * alpha), half(alpha));
}

inline half4 renderStageUnified(
    int stage,
    bool isColorOnly,
    float2 position,
    float2 size,
    float densityScale,
    float4 inkRGBA,
    float4 backdropRGBA,
    SwiftUI::Layer layer
) {
    if (isColorOnly) {
        return renderColorOnlyStage(stage, position, size, densityScale, backdropRGBA, layer);
    }
    return renderFullStage(stage, position, size, densityScale, inkRGBA, backdropRGBA, layer);
}

inline float colsForUnifiedGrid(int stage, bool isColorOnly, float densityScale) {
    if (isColorOnly) {
        return colsForColorOnlyStage(min(stage, 2), densityScale);
    }
    return colsForFullStage(min(stage, 4), densityScale);
}

/// Mode 0: Scattered Pixel Fill (有机散点填充)
inline half4 evaluateDissolveFill(
    float2 position,
    float2 size,
    float progress,
    float densityScale,
    bool isColorOnly,
    float4 inkRGBA,
    float4 backdropRGBA,
    SwiftUI::Layer layer
) {
    float phaseCount = isColorOnly ? 4.0 : 6.0;
    float scaled = progress * phaseCount;
    int phase = int(floor(scaled));
    float localT = fract(scaled);

    int prevStage = phase - 1;
    int nextStage = phase;

    float gridCols = colsForUnifiedGrid(nextStage, isColorOnly, densityScale);
    float blockSize = max(1.0, size.x / gridCols);
    int2 cell = int2(floor(position / blockSize));

    float order = organicCellOrder(cell, phase + 1);
    int chosenStage = (order < localT) ? nextStage : prevStage;
    return renderStageUnified(
        chosenStage, isColorOnly, position, size, densityScale, inkRGBA, backdropRGBA, layer
    );
}

/// Mode 1: Radial Pixel Fill (中心扩散像素填充)
inline half4 evaluateRadialFill(
    float2 position,
    float2 size,
    float progress,
    float densityScale,
    bool isColorOnly,
    float4 inkRGBA,
    float4 backdropRGBA,
    SwiftUI::Layer layer
) {
    float phaseCount = isColorOnly ? 4.0 : 6.0;
    float scaled = progress * phaseCount;
    int phase = int(floor(scaled));
    float localT = fract(scaled);

    int prevStage = phase - 1;
    int nextStage = phase;

    float gridCols = colsForUnifiedGrid(nextStage, isColorOnly, densityScale);
    float blockSize = max(1.0, size.x / gridCols);
    int2 cell = int2(floor(position / blockSize));
    float2 cellCenter = (float2(cell) + 0.5) * blockSize;

    float2 safeSize = max(size, float2(1.0));
    float2 delta = (cellCenter - safeSize * 0.5) / (safeSize.y * 0.5);
    float maxDist = length(float2(safeSize.x / safeSize.y, 1.0));
    float normDist = clamp(length(delta) / max(maxDist, 0.001), 0.0, 1.0);

    const float band = 0.28;
    float waveFront = localT * (1.0 + band);
    float fillDensity = clamp((waveFront - normDist) / band, 0.0, 1.0);
    float threshold = organicCellOrder(cell, phase + 7);

    int chosenStage = (fillDensity > threshold) ? nextStage : prevStage;
    return renderStageUnified(
        chosenStage, isColorOnly, position, size, densityScale, inkRGBA, backdropRGBA, layer
    );
}

/// Mode 2: Pixel Bloom / Dot-to-Tile Fill (点阵生长填充)
inline half4 evaluatePixelBloomFill(
    float2 position,
    float2 size,
    float progress,
    float densityScale,
    bool isColorOnly,
    float4 inkRGBA,
    float4 backdropRGBA,
    SwiftUI::Layer layer
) {
    float eased = smoothstep(0.0, 1.0, progress);
    float cols = mix(32.0, 156.0, pow(eased, 1.25)) * max(densityScale, 0.25);
    float blockSize = max(1.0, size.x / max(cols, 8.0));

    int2 cell = int2(floor(position / blockSize));
    float2 cellOrigin = float2(cell) * blockSize;
    float2 localUV = (position - cellOrigin) / blockSize;
    float2 centered = abs(localUV - 0.5) * 2.0;

    float4 premul = sampleBlockAverage(layer, cellOrigin, blockSize, size);
    float alpha = premul.a;
    if (alpha <= 0.001) {
        return half4(0.0h);
    }
    float3 rgb = clamp(premul.rgb / alpha, 0.0, 1.0);
    float luma = dot(rgb, float3(0.299, 0.587, 0.114));

    float order = organicCellOrder(cell, 3);
    float cellGrowth = smoothstep(order * 0.42, order * 0.42 + 0.34, progress);

    float halftoneHalfSize = isColorOnly
        ? mix(0.68, 1.02, smoothstep(0.18, 0.65, progress))
        : mix(clamp((1.0 - luma) * 1.05 + 0.12, 0.15, 0.95), 1.02, smoothstep(0.28, 0.72, progress));
    float halfExtent = cellGrowth * halftoneHalfSize;

    float squareDist = max(centered.x, centered.y);
    float circleDist = length(centered);
    float shapeDist = mix(circleDist, squareDist, smoothstep(0.15, 0.65, progress));
    float inDot = 1.0 - smoothstep(halfExtent - 0.08, halfExtent + 0.02, shapeDist);

    float t = bayer8x8(cell);
    float3 tileColor;
    if (isColorOnly) {
        float3 qColor = clamp(floor(rgb * 6.0 + t) / 6.0, 0.0, 1.0);
        tileColor = mix(qColor, rgb, smoothstep(0.15, 0.78, progress));
    } else {
        float inkLuma = dot(inkRGBA.rgb, float3(0.299, 0.587, 0.114));
        float bgLuma = dot(backdropRGBA.rgb, float3(0.299, 0.587, 0.114));
        bool isDarkBackdrop = (backdropRGBA.a > 0.05) && (inkLuma > bgLuma);
        float3 lowRGB = isDarkBackdrop ? backdropRGBA.rgb : inkRGBA.rgb;
        float3 highRGB = isDarkBackdrop ? inkRGBA.rgb : backdropRGBA.rgb;

        float3 monoColor = mix(lowRGB, highRGB, step(t, pow(clamp((luma - 0.04) / 0.86, 0.0, 1.0), 0.85)));
        float3 grayColor = mix(lowRGB, highRGB, clamp(floor(luma * 4.0 + t) / 4.0, 0.0, 1.0));
        float3 qColor = clamp(floor(rgb * 4.0 + t) / 4.0, 0.0, 1.0);

        tileColor = monoColor;
        tileColor = mix(tileColor, grayColor, smoothstep(0.18, 0.40, progress));
        tileColor = mix(tileColor, qColor, smoothstep(0.38, 0.65, progress));
        tileColor = mix(tileColor, rgb, smoothstep(0.62, 0.90, progress));
    }

    float4 dotRGBA = float4(tileColor, 1.0);
    float4 pixelArt = mix(backdropRGBA, dotRGBA, inDot);

    float finalReveal = smoothstep(0.84, 1.0, progress);
    half4 orig = layer.sample(position);
    float3 origRGB = (orig.a > 0.001h) ? clamp(float3(orig.rgb / orig.a), 0.0, 1.0) : pixelArt.rgb;
    float4 finalRGBA = mix(pixelArt, float4(origRGB, 1.0), finalReveal);

    float outA = alpha * finalRGBA.a;
    return half4(half3(finalRGBA.rgb * outA), half(outA));
}

/// Mode 3: Multi-Pass Directional Scan Reveal (多阶段定向扫描还原)
inline half4 evaluateScanReveal(
    float2 position,
    float2 size,
    float progress,
    float densityScale,
    int scanDirection,
    float scanlineOpacity,
    bool isColorOnly,
    float4 inkRGBA,
    float4 backdropRGBA,
    SwiftUI::Layer layer
) {
    float passCount = isColorOnly ? 3.0 : 5.0;
    float scaled = progress * passCount;
    int passIndex = int(floor(scaled));
    float sweep = fract(scaled);

    float2 safeSize = max(size, float2(1.0));
    float2 uv = position / safeSize;

    float axisPos;
    float pixelCoord;
    float sweepCoord;

    switch (scanDirection) {
        case 1: // Bottom -> Top
            axisPos = 1.0 - uv.y;
            pixelCoord = position.y;
            sweepCoord = (1.0 - sweep) * safeSize.y;
            break;
        case 2: // Left -> Right
            axisPos = uv.x;
            pixelCoord = position.x;
            sweepCoord = sweep * safeSize.x;
            break;
        case 3: // Right -> Left
            axisPos = 1.0 - uv.x;
            pixelCoord = position.x;
            sweepCoord = (1.0 - sweep) * safeSize.x;
            break;
        default: // 0: Top -> Bottom
            axisPos = uv.y;
            pixelCoord = position.y;
            sweepCoord = sweep * safeSize.y;
            break;
    }

    int stage = (axisPos < sweep) ? (passIndex + 1) : passIndex;
    half4 color = renderStageUnified(
        stage, isColorOnly, position, size, densityScale, inkRGBA, backdropRGBA, layer
    );

    if (scanlineOpacity > 0.001 && progress > 0.0005 && sweep > 0.002 && sweep < 0.998) {
        float dist = abs(pixelCoord - sweepCoord);
        float line = smoothstep(1.75, 0.25, dist) * scanlineOpacity;
        float inkLuma = dot(inkRGBA.rgb, float3(0.299, 0.587, 0.114));
        float bgLuma = dot(backdropRGBA.rgb, float3(0.299, 0.587, 0.114));
        bool isDark = (backdropRGBA.a > 0.05) && (inkLuma > bgLuma);
        half3 highlightRGB = isDark ? half3(0.92h, 0.91h, 0.89h) : half3(1.0h, 0.99h, 0.97h);
        color.rgb = mix(color.rgb, highlightRGB * color.a, half(line));
    }

    return color;
}

} // namespace

/// Multi-stage progressive pixel-to-original reveal effect for SwiftUI `.layerEffect`.
[[ stitchable ]] half4 progressiveDitherReveal(
    float2 position,
    SwiftUI::Layer layer,
    float2 size,
    float progress,
    float densityScale,
    float fillMode,
    float scanDirection,
    float scanlineOpacity,
    float colorStyle,
    half4 inkColor,
    half4 backdropColor
) {
    float p = clamp(progress, 0.0, 1.0);
    if (p >= 0.9999) {
        return layer.sample(position);
    }

    bool isColorOnly = (colorStyle >= 0.5);
    float4 inkRGBA = unpremultiplyColor(inkColor);
    float4 backdropRGBA = unpremultiplyColor(backdropColor);

    int mode = int(round(fillMode));
    if (mode == 1) {
        return evaluateRadialFill(
            position, size, p, densityScale, isColorOnly, inkRGBA, backdropRGBA, layer
        );
    } else if (mode == 2) {
        return evaluatePixelBloomFill(
            position, size, p, densityScale, isColorOnly, inkRGBA, backdropRGBA, layer
        );
    } else if (mode == 3) {
        return evaluateScanReveal(
            position,
            size,
            p,
            densityScale,
            int(round(scanDirection)),
            scanlineOpacity,
            isColorOnly,
            inkRGBA,
            backdropRGBA,
            layer
        );
    } else {
        return evaluateDissolveFill(
            position, size, p, densityScale, isColorOnly, inkRGBA, backdropRGBA, layer
        );
    }
}
