#include <metal_stdlib>
using namespace metal;

// --- Uniforms ---

struct MembraneUniforms {
    float time;
    float dustLevel;
    float2 resolution;
    float dampingFactor;
    float waveSpeed;
    int lensType;
    int touchCount;
    float2 touchPoints[5];
    float touchEnergies[5];
    int colorMode;  // 0 = monochrome, 1 = color spectrum
};

// --- Vertex shader: full-screen triangle ---

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex VertexOut membrane_vertex(uint vid [[vertex_id]]) {
    // Full-screen triangle: 3 vertices that cover the screen
    float2 positions[3] = {
        float2(-1, -3),
        float2(-1,  1),
        float2( 3,  1)
    };
    float2 uvs[3] = {
        float2(0,  2),
        float2(0,  0),
        float2(2,  0)
    };

    VertexOut out;
    out.position = float4(positions[vid], 0, 1);
    out.uv = uvs[vid];
    return out;
}

// --- Wave equation compute shader ---

kernel void wave_update(
    texture2d<float, access::read> current [[texture(0)]],
    texture2d<float, access::read> previous [[texture(1)]],
    texture2d<float, access::write> next [[texture(2)]],
    constant MembraneUniforms &uniforms [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    int w = current.get_width();
    int h = current.get_height();

    if (gid.x == 0 || gid.y == 0 || int(gid.x) >= w - 1 || int(gid.y) >= h - 1) {
        next.write(float4(0), gid);
        return;
    }

    float c = current.read(gid).r;
    float p = previous.read(gid).r;

    // Aspect-corrected Laplacian so waves are circular on a portrait screen
    // Screen is taller than wide, so grid-y maps to more screen pixels.
    // Scale x-contribution up so waves travel proportionally on screen.
    float aspect = uniforms.resolution.y / uniforms.resolution.x;  // >1 for portrait
    float ax = aspect * aspect;  // x needs to propagate faster
    float ay = 1.0;

    float l = current.read(uint2(gid.x - 1, gid.y)).r;
    float r = current.read(uint2(gid.x + 1, gid.y)).r;
    float u = current.read(uint2(gid.x, gid.y - 1)).r;
    float d = current.read(uint2(gid.x, gid.y + 1)).r;
    float laplacian = ax * (l + r - 2.0 * c) + ay * (u + d - 2.0 * c);

    float speed = uniforms.waveSpeed;
    float n = 2.0 * c - p + speed * speed * laplacian;
    n *= uniforms.dampingFactor;

    // Inject touch energy as smooth Gaussian — produces clean circular ripples
    float2 pos = float2(gid) / float2(w, h);
    // Reuse aspect from Laplacian correction
    for (int i = 0; i < uniforms.touchCount && i < 5; i++) {
        float2 diff = pos - uniforms.touchPoints[i];
        diff.y *= aspect;  // stretch y so distance is screen-proportional
        float dist = length(diff);
        float sigma = 0.030;
        float gaussian = exp(-(dist * dist) / (2.0 * sigma * sigma));
        n += uniforms.touchEnergies[i] * gaussian * 0.08;
    }

    // Clamp to prevent blowup
    n = clamp(n, -2.0f, 2.0f);

    next.write(float4(n, n, n, 1.0), gid);
}

// --- Simplex noise helpers ---

float3 mod289(float3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
float2 mod289(float2 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
float3 permute(float3 x) { return mod289(((x * 34.0) + 1.0) * x); }

float snoise(float2 v) {
    const float4 C = float4(0.211324865405187, 0.366025403784439,
                            -0.577350269189626, 0.024390243902439);
    float2 i = floor(v + dot(v, C.yy));
    float2 x0 = v - i + dot(i, C.xx);
    float2 i1 = (x0.x > x0.y) ? float2(1.0, 0.0) : float2(0.0, 1.0);
    float4 x12 = x0.xyxy + C.xxzz;
    x12.xy -= i1;

    i = mod289(i);
    float3 p = permute(permute(i.y + float3(0.0, i1.y, 1.0)) + i.x + float3(0.0, i1.x, 1.0));

    float3 m = max(0.5 - float3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)), 0.0);
    m = m * m;
    m = m * m;

    float3 x = 2.0 * fract(p * C.www) - 1.0;
    float3 h = abs(x) - 0.5;
    float3 ox = floor(x + 0.5);
    float3 a0 = x - ox;
    m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);

    float3 g;
    g.x = a0.x * x0.x + h.x * x0.y;
    g.yz = a0.yz * x12.xz + h.yz * x12.yw;

    return 130.0 * dot(m, g);
}

// --- Fragment shader: Wave lens ---

fragment float4 membrane_fragment_wave(
    VertexOut in [[stage_in]],
    texture2d<float, access::sample> waveTexture [[texture(0)]],
    constant MembraneUniforms &uniforms [[buffer(0)]]
) {
    float2 uv = in.uv;
    if (uv.x > 1.0 || uv.y > 1.0) return float4(0, 0, 0, 1);

    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float wave = waveTexture.sample(s, uv).r;

    // Base membrane color — deep dark with subtle organic texture
    float noise1 = snoise(uv * 8.0 + float2(uniforms.time * 0.02, 0)) * 0.02;
    float noise2 = snoise(uv * 16.0 + float2(0, uniforms.time * 0.015)) * 0.01;
    float baseNoise = noise1 + noise2;

    // Membrane breathing — subtle slow undulation
    float breath = sin(uniforms.time * 0.3) * 0.005 + sin(uniforms.time * 0.17) * 0.003;

    // Wave visualization
    float h = wave + baseNoise + breath;

    float3 darkBase = float3(0.02, 0.02, 0.03);
    float3 color;

    if (uniforms.colorMode == 0) {
        // --- Monochrome: cool blue-grey ---
        float3 waveColor = float3(0.25, 0.30, 0.40);
        float3 rippleHighlight = float3(0.5, 0.55, 0.65);

        float intensity = abs(h);
        color = darkBase;
        color = mix(color, waveColor, smoothstep(0.0, 0.02, intensity));
        color = mix(color, rippleHighlight, smoothstep(0.02, 0.15, intensity));

        if (h > 0.01) {
            color += float3(0.08, 0.04, 0.0) * smoothstep(0.01, 0.12, h);
        } else if (h < -0.01) {
            color += float3(0.0, 0.03, 0.08) * smoothstep(0.01, 0.12, -h);
        }
    } else {
        // --- Color spectrum: violet/blue ← zero → amber/gold ---
        darkBase = float3(0.01, 0.01, 0.02);

        float3 deepNeg   = float3(0.08, 0.02, 0.20);  // violet
        float3 midNeg    = float3(0.05, 0.10, 0.35);  // deep blue
        float3 neutral   = float3(0.02, 0.05, 0.08);  // near-black teal
        float3 midPos    = float3(0.20, 0.12, 0.04);  // warm amber
        float3 highPos   = float3(0.45, 0.25, 0.05);  // gold
        float3 peakPos   = float3(0.60, 0.40, 0.15);  // bright gold

        if (h < -0.05) {
            color = mix(midNeg, deepNeg, smoothstep(0.05, 0.2, -h));
        } else if (h < 0.0) {
            color = mix(neutral, midNeg, smoothstep(0.0, 0.05, -h));
        } else if (h < 0.03) {
            color = mix(neutral, midPos, smoothstep(0.0, 0.03, h));
        } else if (h < 0.10) {
            color = mix(midPos, highPos, smoothstep(0.03, 0.10, h));
        } else {
            color = mix(highPos, peakPos, smoothstep(0.10, 0.3, h));
        }

        // Subtle iridescence
        float hueShift = snoise(uv * 3.0 + float2(uniforms.time * 0.01)) * 0.03;
        color += float3(hueShift, -hueShift * 0.5, hueShift * 0.8) * abs(h) * 2.0;
    }

    // Dust overlay — noise-based opacity that dampens the membrane
    float dustNoise = snoise(uv * 4.0 + float2(3.7, 1.2)) * 0.5 + 0.5;
    float dustMask = smoothstep(0.3, 0.8, dustNoise) * uniforms.dustLevel;
    color = mix(color, darkBase * 0.5, dustMask * 0.6);

    return float4(color, 1.0);
}

// --- Fragment shader: Landscape lens ---

fragment float4 membrane_fragment_landscape(
    VertexOut in [[stage_in]],
    texture2d<float, access::sample> waveTexture [[texture(0)]],
    constant MembraneUniforms &uniforms [[buffer(0)]]
) {
    float2 uv = in.uv;
    if (uv.x > 1.0 || uv.y > 1.0) return float4(0, 0, 0, 1);

    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float wave = waveTexture.sample(s, uv).r;

    // Sample gradient for flow direction
    float dx = waveTexture.sample(s, uv + float2(1.0/512.0, 0)).r -
               waveTexture.sample(s, uv - float2(1.0/512.0, 0)).r;
    float dy = waveTexture.sample(s, uv + float2(0, 1.0/512.0)).r -
               waveTexture.sample(s, uv - float2(0, 1.0/512.0)).r;

    float slope = length(float2(dx, dy));
    float h = wave;

    // Landscape colors — deep terrain
    float3 deepColor = float3(0.02, 0.04, 0.08);    // deep water/valleys
    float3 midColor = float3(0.06, 0.10, 0.12);     // mid terrain
    float3 highColor = float3(0.15, 0.18, 0.20);    // ridges
    float3 flowColor = float3(0.08, 0.15, 0.25);    // flowing water

    // Height-based coloring
    float hNorm = h * 0.5 + 0.5; // normalize to 0..1 range roughly
    float3 color = mix(deepColor, midColor, smoothstep(0.3, 0.5, hNorm));
    color = mix(color, highColor, smoothstep(0.5, 0.7, hNorm));

    // Flow lines — stronger slope = visible flow
    float flowIntensity = smoothstep(0.001, 0.02, slope);
    color = mix(color, flowColor, flowIntensity * 0.6);

    // Subtle stream pattern using noise aligned with gradient
    float2 flowDir = normalize(float2(dx, dy) + 0.001);
    float streamNoise = snoise(uv * 30.0 + flowDir * uniforms.time * 0.3);
    float streams = smoothstep(0.3, 0.7, streamNoise) * flowIntensity;
    color += float3(0.03, 0.06, 0.10) * streams;

    // Dust — dry patches
    float dustNoise = snoise(uv * 4.0 + float2(3.7, 1.2)) * 0.5 + 0.5;
    float dustMask = smoothstep(0.3, 0.8, dustNoise) * uniforms.dustLevel;
    float3 dryColor = float3(0.06, 0.05, 0.04);
    color = mix(color, dryColor, dustMask * 0.5);

    return float4(color, 1.0);
}
