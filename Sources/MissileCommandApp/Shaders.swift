// Metal shader source, compiled at launch.
let shaderSource = #"""
#include <metal_stdlib>
using namespace metal;

struct FSOut {
    float4 position [[position]];
    float2 uv;
};

vertex FSOut fullscreenVertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    FSOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

// ---------------------------------------------------------------- noise

float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash21(i);
    float b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1));
    float d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * vnoise(p);
        p = p * 2.03 + float2(17.1, 9.7);
        a *= 0.5;
    }
    return v;
}

// ---------------------------------------------------------------- NORAD night-sky & defense ridge backdrop

struct TerrainU {
    float4 cam;        // xy centre, zw view size in world units
    float4 params;     // x time, y unused, z world units per pixel, w seed
    float4 level;      // xy arena size (1024, 768), z wave, w cityHitFlash (0..1)
    float4 rockA;      // ground primary tint
    float4 rockB;      // ground highlight / ridge rim tint
    float4 rockC;      // city / accent glow
    float4 edge;       // arena rail accent
    float4 skyTop;     // zenith sky
    float4 skyBottom;  // horizon twilight mist
    float4 cave;       // side panel colour
    float4 planet;     // cloud / aurora accent
    float4 lightPos[6];
    float4 lightCol[6];
};

float bunkerMound(float x, float centerX) {
    float dx = abs(x - centerX);
    return 24.0 * (1.0 - smoothstep(30.0, 68.0, dx));
}

float groundProfileY(float x) {
    float base = 104.0;
    float m = max(bunkerMound(x, 92.0), max(bunkerMound(x, 512.0), bunkerMound(x, 932.0)));
    return base + m;
}

fragment float4 terrainFragment(FSOut in [[stage_in]],
                                constant TerrainU& u [[buffer(0)]],
                                texture2d<float> sdfTex [[texture(0)]],
                                sampler s [[sampler(0)]]) {
    float2 w = float2(u.cam.x + (in.uv.x - 0.5) * u.cam.z, u.cam.y + (0.5 - in.uv.y) * u.cam.w);
    float t = u.params.x;
    bool retro = u.params.y > 0.5;
    float2 arena = u.level.xy;
    float2 normP = w / arena;

    if (retro) {
        // Authentic 1980 BBC Micro / Atari arcade mode: jet-black sky, stepped pixel ridge terrain, crisp border frame
        float outside = max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y));
        if (outside > 2.4) {
            return float4(0.0, 0.0, 0.0, 1.0);
        }
        if (outside >= 0.0 && outside <= 2.4) {
            return float4(u.edge.rgb, 1.0);
        }
        float qx = floor(w.x / 4.0) * 4.0 + 2.0;
        float qy = floor(w.y / 4.0) * 4.0 + 2.0;
        float gh = floor(groundProfileY(qx) / 4.0) * 4.0;
        float3 col = float3(0.0);
        if (qy < gh) {
            col = qy >= gh - 4.0 ? u.rockB.rgb : u.rockA.rgb;
        }
        col += float3(0.75, 0.12, 0.08) * u.level.w * 0.45;
        return float4(col, 1.0);
    }

    // 1. Realistic high-altitude nocturnal stratosphere sky gradient + faint cirrus haze
    float skyH = clamp(normP.y, 0.0, 1.0);
    float cloud = fbm(w * float2(0.0028, 0.007) + float2(t * 0.012, 0.0) + u.params.w);
    float3 zenith = u.skyTop.rgb * 0.55;
    float3 horizon = mix(float3(0.055, 0.070, 0.115), u.skyBottom.rgb * 0.45, 0.50);
    float3 col = mix(horizon, zenith, pow(skyH, 0.68));
    col += mix(float3(0.14, 0.18, 0.24), u.planet.rgb * 0.55, 0.35) * pow(cloud, 1.7) * 0.16 * smoothstep(0.14, 0.58, skyH);

    // 2. Pinpoint high-altitude starfield
    if (normP.y > 0.25) {
        float2 sc = floor(w / 18.0);
        float sh = hash21(sc + 19.4);
        if (sh < 0.020) {
            float2 so = float2(hash21(sc + 2.3), hash21(sc + 7.1)) * 0.7 + 0.15;
            float sd = length(fract(w / 18.0) - so);
            float tw = 0.60 + 0.40 * sin(t * (2.0 + sh * 22.0) + sh * 31.0);
            col += float3(0.88, 0.94, 1.0) * smoothstep(0.09, 0.0, sd) * tw * smoothstep(0.25, 0.55, normP.y) * 0.72;
        }
    }

    // 3. Distant layered atmospheric mountain silhouettes
    float mtnBack = 148.0 + 92.0 * pow(fbm(float2(w.x * 0.004 + 6.4, u.params.w)), 1.45);
    if (w.y < mtnBack) {
        col = mix(col, float3(0.032, 0.038, 0.056) + u.skyBottom.rgb * 0.12, 0.80);
    }
    float mtnH = 122.0 + 72.0 * pow(fbm(float2(w.x * 0.0055 + 2.1, u.params.w)), 1.35);
    if (w.y < mtnH) {
        col = mix(col, float3(0.018, 0.022, 0.034) + u.skyBottom.rgb * 0.08, 0.92);
    }

    // 4. Realistic grounded basalt/shale terrain & reinforced bunker embankments
    float gh = groundProfileY(w.x);
    if (w.y < gh) {
        float depth = clamp((gh - w.y) / 56.0, 0.0, 1.0);
        float strata = fbm(w * float2(0.04, 0.14));
        float fine = vnoise(w * 0.22);
        float3 baseRock = mix(float3(0.14, 0.125, 0.115), u.rockA.rgb * 0.34, 0.38);
        float3 deepRock = mix(float3(0.045, 0.045, 0.052), u.rockA.rgb * 0.12, 0.32);
        float3 gCol = mix(baseRock, deepRock, depth);
        gCol *= 0.80 + 0.34 * strata + 0.12 * (fine - 0.5);
        col = gCol;
    }
    float ridgeGlow = exp(-abs(w.y - gh) / 1.4) * 0.42 + exp(-abs(w.y - gh) / 6.0) * 0.08;
    col += mix(float3(0.45, 0.50, 0.58), u.rockB.rgb * 0.72, 0.55) * ridgeGlow * step(0.0, w.x) * step(w.x, arena.x);

    // 5. Dynamic atmospheric & terrain lighting from detonations & missile exhaust
    float3 lit = float3(0);
    for (int i = 0; i < 6; i++) {
        float4 lp = u.lightPos[i];
        if (lp.w <= 0.0) { continue; }
        float dist = length(lp.xy - w);
        if (dist > lp.z) { continue; }
        float att = 1.0 - dist / lp.z;
        lit += u.lightCol[i].rgb * lp.w * att * att;
    }
    col += col * lit * 1.85 + lit * 0.065;

    // Thermal horizon flash on city destruction
    col += float3(1.0, 0.20, 0.12) * u.level.w * 0.32 * smoothstep(260.0, 40.0, abs(w.y - 104.0));

    // 6. Dark brushed-graphite NORAD side console panels outside 1024x768 arena
    float outside = max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y));
    if (outside > 0.0) {
        float3 panel = float3(0.016, 0.020, 0.028) * (0.85 + 0.15 * fbm(w * 0.02));
        float2 g = fract(w / 40.0);
        panel += u.edge.rgb * 0.022 * (step(g.x, 0.025) + step(g.y, 0.025));
        col = mix(col * 0.18, panel, smoothstep(0.0, 5.0, outside));
    }
    float rail = exp(-abs(outside) / 1.1) * 0.55 + exp(-abs(outside) / 5.5) * 0.04;
    col += u.edge.rgb * rail;

    return float4(col, 1.0);
}

// ---------------------------------------------------------------- sprites

struct SpriteInst {
    float4 posSize;
    float4 uv;
    float4 color;
    float4 extra;
};

struct SpriteU {
    float4 xform;
};

struct SVOut {
    float4 position [[position]];
    float2 uv;
    float4 color;
};

vertex SVOut spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device SpriteInst* inst [[buffer(0)]],
                          constant SpriteU& u [[buffer(1)]]) {
    SpriteInst s = inst[iid];
    float2 corner = float2(vid & 1, vid >> 1);
    float2 local = (corner - 0.5) * s.posSize.zw;
    float c = cos(s.extra.x), sn = sin(s.extra.x);
    float2 p = float2(local.x * c - local.y * sn, local.x * sn + local.y * c) + s.posSize.xy;
    SVOut o;
    o.position = float4((p.x - u.xform.x) * u.xform.z, (p.y - u.xform.y) * u.xform.w, 0.0, 1.0);
    o.uv = float2(mix(s.uv.x, s.uv.z, corner.x), mix(s.uv.w, s.uv.y, corner.y));
    o.color = s.color;
    return o;
}

fragment float4 spriteFragment(SVOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler s [[sampler(0)]]) {
    return tex.sample(s, in.uv) * in.color;
}

// ---------------------------------------------------------------- bloom

fragment float4 bloomPrefilter(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                               sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 c = src.sample(s, in.uv + t * float2(-0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, -0.5)).rgb
             + src.sample(s, in.uv + t * float2(-0.5, 0.5)).rgb
             + src.sample(s, in.uv + t * float2(0.5, 0.5)).rgb;
    c *= 0.25;
    float br = max(c.r, max(c.g, c.b));
    float knee = p.y;
    float soft = clamp(br - p.x + knee, 0.0, 2.0 * knee);
    soft = soft * soft / (4.0 * knee + 1e-4);
    float contrib = max(soft, br - p.x) / max(br, 1e-4);
    return float4(min(c * contrib, float3(60.0)), 1.0);
}

fragment float4 bloomDown(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                          sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw;
    float3 a = src.sample(s, in.uv + t * float2(-1, -1)).rgb;
    float3 b = src.sample(s, in.uv + t * float2(1, -1)).rgb;
    float3 c = src.sample(s, in.uv + t * float2(-1, 1)).rgb;
    float3 d = src.sample(s, in.uv + t * float2(1, 1)).rgb;
    float3 e = src.sample(s, in.uv).rgb;
    return float4((a + b + c + d) * 0.125 + e * 0.5, 1.0);
}

fragment float4 bloomUp(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]],
                        sampler s [[sampler(0)]], constant float4& p [[buffer(0)]]) {
    float2 t = p.zw * p.x;
    float3 c = src.sample(s, in.uv).rgb * 4.0;
    c += (src.sample(s, in.uv + t * float2(-1, 0)).rgb + src.sample(s, in.uv + t * float2(1, 0)).rgb
        + src.sample(s, in.uv + t * float2(0, -1)).rgb + src.sample(s, in.uv + t * float2(0, 1)).rgb) * 2.0;
    c += src.sample(s, in.uv + t * float2(-1, -1)).rgb + src.sample(s, in.uv + t * float2(1, -1)).rgb
       + src.sample(s, in.uv + t * float2(-1, 1)).rgb + src.sample(s, in.uv + t * float2(1, 1)).rgb;
    return float4(c / 16.0 * p.y, 1.0);
}

// ---------------------------------------------------------------- composite

struct CompU {
    float4 a;
    float4 res;
    float4 flash;
    float4 shake;
};

float3 aces(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

fragment float4 compositeFragment(FSOut in [[stage_in]],
                                  texture2d<float> scene [[texture(0)]],
                                  texture2d<float> bloom [[texture(1)]],
                                  sampler s [[sampler(0)]],
                                  constant CompU& u [[buffer(0)]]) {
    int mode = int(u.a.x + 0.5);
    float2 uv = in.uv;
    float2 res = u.res.xy;
    float t = u.a.z;

    if (mode == 1) {
        float2 cc = uv * 2.0 - 1.0;
        cc *= 1.0 + dot(cc, cc) * float2(0.035, 0.05);
        uv = cc * 0.5 + 0.5;
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return float4(0, 0, 0, 1); }
    }

    if (mode == 2) {
        // Pure crisp 8-bit BBC Micro display: zero Bayer dither, zero noise, zero blur
        float3 col = clamp(scene.sample(s, uv).rgb + u.flash.rgb, 0.0, 1.0) * u.a.w;
        return float4(col, 1.0);
    }

    float3 col;
    if (mode == 0) {
        float2 dir = (uv - 0.5);
        float ca = 0.0004 * dot(dir, dir) * 4.0;
        col.r = scene.sample(s, uv - dir * ca).r;
        col.g = scene.sample(s, uv).g;
        col.b = scene.sample(s, uv + dir * ca).b;
    } else {
        col = scene.sample(s, uv).rgb;
    }
    float3 bl = bloom.sample(s, uv).rgb;
    col += bl * u.a.y;
    col += u.flash.rgb;

    col = aces(col * 1.05);
    float2 v = uv - 0.5;
    col *= 1.0 - dot(v, v) * (mode == 1 ? 0.72 : 0.45);

    if (mode == 1) {
        float line = sin(uv.y * res.y * 3.14159 / 2.5) * 0.5 + 0.5;
        col *= 0.74 + 0.26 * line;
        int m = int(floor(in.position.x)) % 3;
        float3 mask = m == 0 ? float3(1.0, 0.85, 0.85) : (m == 1 ? float3(0.85, 1.0, 0.85) : float3(0.85, 0.85, 1.0));
        col *= mask * 1.12;
    } else {
        float gr = hash21(in.position.xy + fract(t) * 91.0) - 0.5;
        col += gr * 0.012;
    }
    col *= u.a.w;
    return float4(col, 1.0);
}
"""#
