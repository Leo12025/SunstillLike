#include <metal_stdlib>
using namespace metal;

struct LightParams {
    float4 resolution;      // xy = 尺寸, zw = 未用（保证 16 字节对齐）
    float4 spotCenter;      // xy = 中心, zw = 未用
    float4 spotSize;        // xy = 大小, zw = 未用
    float4 lightColor;      // rgb + alpha
    float4 extras;          // x=cloud, y=altitude, z=azimuth, w=time
    float4 modes;           // x=pattern, y=aperture, zw = 未用
};

// 伪随机
inline float hash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453123);
}

// 光斑形状遮罩（返回 0...1 的覆盖度）
inline float apertureMask(float2 uv, float2 center, float2 size, int aperture) {
    float2 p = (uv - center) / size;
    if (aperture == 2) { // circle
        float r = length(p);
        return smoothstep(1.0, 0.92, r);
    }
    if (aperture == 1) { // arch: 上方半圆
        float r = size.x * 0.5;
        float archY = center.y + size.y * 0.5 - r;
        if (uv.y > archY) {
            float2 ac = float2(uv.x - center.x, uv.y - archY);
            return smoothstep(r, r * 0.92, length(ac));
        }
    }
    if (aperture == 3) { // organic
        float angle = atan2(p.y, p.x);
        float wobble = 1.0 + 0.08 * sin(angle * 3.0) + 0.05 * cos(angle * 5.0);
        p /= wobble;
    }
    float2 edge = smoothstep(float2(1.0), float2(0.92), abs(p));
    return edge.x * edge.y;
}

// 内部图案阴影强度（0 = 无阴影，1 = 全阴影）
inline float patternShadow(float2 uv, float2 center, float2 size, int pattern, float time, float altitude) {
    float2 local = (uv - center) / size; // -0.5...0.5
    float2 p = local + 0.5;              // 0...1

    if (pattern == 1) { // blinds：水平百叶
        float freq = 15.0;
        float phase = fract(p.y * freq);
        return smoothstep(0.10, 0.16, phase) * (1.0 - smoothstep(0.52, 0.58, phase));
    }
    if (pattern == 2) { // leaves：叶隙噪点
        float2 cell = floor(p * 18.0);
        float h = hash(cell);
        float leaf = step(0.55, h);
        float2 f = fract(p * 18.0) - 0.5;
        float dots = 1.0 - smoothstep(0.2, 0.35, length(f));
        return leaf * dots;
    }
    if (pattern == 3) { // waves：水波
        float wave = sin(p.x * 22.0 + sin(p.y * 8.0 + time * 0.5) * 2.0 + p.y * 14.0);
        return smoothstep(0.6, 0.9, wave) * 0.5;
    }
    if (pattern == 4) { // grid：障子/玻璃砖网格
        float gx = fract(p.x * 6.0);
        float gy = fract(p.y * 4.0);
        float line = 1.0 - smoothstep(0.02, 0.05, min(gx, gy));
        return line * 0.8;
    }
    if (pattern == 5) { // prism：四色光带
        float band = floor(p.y * 4.0) / 4.0;
        return band * 0.1;
    }
    return 0.0;
}

kernel void renderLight(
    texture2d<float, access::write> output [[texture(0)]],
    constant LightParams& params [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= output.get_width() || gid.y >= output.get_height()) return;

    float2 uv = float2(float(gid.x) / params.resolution.x,
                       1.0 - float(gid.y) / params.resolution.y);
    float cloudCover = params.extras.x;
    float altitude = params.extras.y;
    float time = params.extras.w;
    int pattern = int(params.modes.x);
    int aperture = int(params.modes.y);

    // 墙面：暖灰渐变 + 低频色温变化 + 细颗粒 + 云量压暗
    float shade = 0.86 - 0.26 * uv.y - cloudCover * 0.16;
    float3 wall = float3(shade, shade * 0.982, shade * 0.95);
    wall += float3(0.012, 0.004, -0.008) * sin(uv.x * 3.0 + uv.y * 2.0);
    wall -= hash(float2(gid)) * 0.012;

    float2 center = params.spotCenter.xy;
    float2 size = params.spotSize.xy;
    float mask = apertureMask(uv, center, size, aperture);

    // 光晕：光斑外一圈柔和散射
    float2 haloDist = abs((uv - center) / (size * 1.35));
    float halo = smoothstep(1.3, 0.7, max(haloDist.x, haloDist.y));
    halo = halo * (1.0 - mask) * 0.18;
    wall = mix(wall, wall * 0.75 + params.lightColor.rgb, halo);

    if (mask > 0.0) {
        float shadow = patternShadow(uv, center, size, pattern, time, altitude);
        // 光斑内离中心越远越柔和
        float2 local = (uv - center) / size;
        float falloff = smoothstep(1.15, 0.25, length(local));
        float strength = mask * falloff * (1.0 - shadow * 0.60) * params.lightColor.a;
        float3 light = params.lightColor.rgb;
        // 光斑内暖色渐变：底部更暖，顶部偏白
        light = mix(light, float3(1.0, 0.96, 0.88), local.y * 0.25);
        wall = mix(wall, wall * 0.42 + light, strength);
    }

    output.write(float4(wall, 1.0), gid);
}
