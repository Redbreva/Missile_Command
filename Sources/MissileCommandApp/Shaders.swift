import Foundation
import simd

public struct SceneVertex {
    public var pos: SIMD2<Float>
    public var uv: SIMD2<Float>
    public var color: SIMD4<Float>

    public init(pos: SIMD2<Float>, uv: SIMD2<Float> = .zero, color: SIMD4<Float>) {
        self.pos = pos
        self.uv = uv
        self.color = color
    }
}

public struct ExplosionVertex {
    public var pos: SIMD2<Float>
    public var localUV: SIMD2<Float>
    public var colorCore: SIMD4<Float>
    public var colorMid: SIMD4<Float>
    public var colorEdge: SIMD4<Float>
    public var phase: Float
    public var life: Float
    public var pad0: Float
    public var pad1: Float

    public init(
        pos: SIMD2<Float>,
        localUV: SIMD2<Float>,
        colorCore: SIMD4<Float>,
        colorMid: SIMD4<Float>,
        colorEdge: SIMD4<Float>,
        phase: Float,
        life: Float
    ) {
        self.pos = pos
        self.localUV = localUV
        self.colorCore = colorCore
        self.colorMid = colorMid
        self.colorEdge = colorEdge
        self.phase = phase
        self.life = life
        self.pad0 = 0
        self.pad1 = 0
    }
}

public struct PostUniforms {
    public var destRect: SIMD4<Float> // normalized (minX, minY, width, height) in drawable
    public var displayMode: Int32
    public var time: Float
    public var hitFlash: Float
    public var pad0: Float

    public init(destRect: SIMD4<Float>, displayMode: Int32, time: Float, hitFlash: Float) {
        self.destRect = destRect
        self.displayMode = displayMode
        self.time = time
        self.hitFlash = hitFlash
        self.pad0 = 0
    }
}

public enum MetalShaderSource {
    public static let source = #"""
    #include <metal_stdlib>
    using namespace metal;

    struct SceneVertex {
        float2 pos;
        float2 uv;
        float4 color;
    };

    struct SceneOut {
        float4 position [[position]];
        float2 uv;
        float4 color;
    };

    vertex SceneOut sceneVertex(const device SceneVertex *vertices [[buffer(0)]],
                                uint vid [[vertex_id]]) {
        SceneOut out;
        float2 p = vertices[vid].pos;
        float ndcX = (p.x / 1024.0) * 2.0 - 1.0;
        float ndcY = 1.0 - (p.y / 768.0) * 2.0;
        out.position = float4(ndcX, ndcY, 0.0, 1.0);
        out.uv = vertices[vid].uv;
        out.color = vertices[vid].color;
        return out;
    }

    fragment float4 sceneFragment(SceneOut in [[stage_in]]) {
        return in.color;
    }

    struct ExplosionVertex {
        float2 pos;
        float2 localUV;
        float4 colorCore;
        float4 colorMid;
        float4 colorEdge;
        float phase;
        float life;
        float pad0;
        float pad1;
    };

    struct ExplosionOut {
        float4 position [[position]];
        float2 localUV;
        float4 colorCore;
        float4 colorMid;
        float4 colorEdge;
        float phase;
        float life;
    };

    vertex ExplosionOut explosionVertex(const device ExplosionVertex *vertices [[buffer(0)]],
                                        uint vid [[vertex_id]]) {
        ExplosionOut out;
        float2 p = vertices[vid].pos;
        float ndcX = (p.x / 1024.0) * 2.0 - 1.0;
        float ndcY = 1.0 - (p.y / 768.0) * 2.0;
        out.position = float4(ndcX, ndcY, 0.0, 1.0);
        out.localUV = vertices[vid].localUV;
        out.colorCore = vertices[vid].colorCore;
        out.colorMid = vertices[vid].colorMid;
        out.colorEdge = vertices[vid].colorEdge;
        out.phase = vertices[vid].phase;
        out.life = vertices[vid].life;
        return out;
    }

    fragment float4 explosionFragment(ExplosionOut in [[stage_in]]) {
        float r = length(in.localUV);
        if (r > 1.0) {
            discard_fragment();
        }

        float angle = atan2(in.localUV.y, in.localUV.x);
        // Crisp 1980 arcade plasma turbulence & shockwave rings
        float harmonic = sin(angle * 7.0 + in.phase * 9.0) * 0.045
                       + cos(angle * 13.0 - in.phase * 14.0) * 0.03;
        float radialWave = sin(r * 16.0 - in.phase * 18.0) * 0.5 + 0.5;

        float edgeMask = 1.0 - smoothstep(0.92, 1.0, r + harmonic * 0.4);
        float4 col;
        float radialMix = clamp(r + harmonic * 0.65, 0.0, 1.0);
        if (radialMix < 0.36) {
            col = mix(in.colorCore, in.colorMid, radialMix / 0.36);
        } else if (radialMix < 0.78) {
            col = mix(in.colorMid, in.colorEdge, (radialMix - 0.36) / 0.42);
        } else {
            col = in.colorEdge;
        }

        // Outer shockwave rim highlight
        float rim = smoothstep(0.82, 0.93, r) * (1.0 - smoothstep(0.93, 1.0, r));
        col.rgb = mix(col.rgb, in.colorCore.rgb * 1.15, rim * 0.45 + radialWave * 0.14);

        // HDR boost for phosphor bloom
        float fadeOut = 1.0 - smoothstep(0.80, 1.0, in.life);
        float alpha = edgeMask * fadeOut;
        return float4(col.rgb * 1.38, alpha);
    }

    struct PostUniforms {
        float4 destRect;
        int displayMode;
        float time;
        float hitFlash;
        float pad0;
    };

    struct PostOut {
        float4 position [[position]];
        float2 uv;
    };

    vertex PostOut postVertex(uint vid [[vertex_id]]) {
        // Fullscreen triangle strip: 0..3
        float2 positions[4] = {
            float2(-1.0,  1.0),
            float2(-1.0, -1.0),
            float2( 1.0,  1.0),
            float2( 1.0, -1.0)
        };
        float2 uvs[4] = {
            float2(0.0, 0.0),
            float2(0.0, 1.0),
            float2(1.0, 0.0),
            float2(1.0, 1.0)
        };
        PostOut out;
        out.position = float4(positions[vid], 0.0, 1.0);
        out.uv = uvs[vid];
        return out;
    }

    static float3 sampleBloom(texture2d<float> tex, sampler s, float2 uv, float radiusScale) {
        float2 texel = float2(1.0 / 1600.0, 1.0 / 1200.0) * radiusScale;
        float3 acc = float3(0.0);
        float2 offsets[8] = {
            float2( 1.0,  0.0), float2(-1.0,  0.0),
            float2( 0.0,  1.0), float2( 0.0, -1.0),
            float2( 0.707,  0.707), float2(-0.707,  0.707),
            float2( 0.707, -0.707), float2(-0.707, -0.707)
        };
        for (int i = 0; i < 8; i++) {
            float3 c = tex.sample(s, uv + offsets[i] * texel).rgb;
            float luma = max(c.r, max(c.g, c.b));
            acc += max(c - 0.52, float3(0.0)) * smoothstep(0.42, 1.0, luma);
        }
        return acc / 8.0;
    }

    fragment float4 postFragment(PostOut in [[stage_in]],
                               texture2d<float> sceneTex [[texture(0)]],
                               constant PostUniforms &u [[buffer(0)]]) {
        constexpr sampler s(address::clamp_to_edge, filter::linear);

        float2 local = (in.uv - u.destRect.xy) / u.destRect.zw;
        if (local.x < 0.0 || local.x > 1.0 || local.y < 0.0 || local.y > 1.0) {
            // Subtle dark cabinet bezel outside 4:3 playfield
            float edgeDist = max(max(-local.x, local.x - 1.0), max(-local.y, local.y - 1.0));
            float bezelLine = smoothstep(0.005, 0.0, abs(edgeDist - 0.004));
            return float4(float3(0.012, 0.016, 0.028) + float3(0.07, 0.11, 0.18) * bezelLine, 1.0);
        }

        float2 uv = local;

        // Arcade CRT barrel curvature
        if (u.displayMode == 1) {
            float2 centered = uv * 2.0 - 1.0;
            float r2 = dot(centered, centered);
            centered *= (1.0 + 0.052 * r2);
            uv = centered * 0.5 + 0.5;
            if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
                return float4(0.008, 0.010, 0.016, 1.0);
            }
        }

        float3 base = sceneTex.sample(s, uv).rgb;
        float3 bloom = float3(0.0);

        if (u.displayMode == 0) {
            // Phosphor HD: crisp vector + generous multi-ring phosphor bloom
            bloom = sampleBloom(sceneTex, s, uv, 3.2) * 0.70
                  + sampleBloom(sceneTex, s, uv, 7.5) * 0.42;
        } else if (u.displayMode == 1) {
            // Arcade CRT: richer bloom + scanlines + subtle aperture grille
            bloom = sampleBloom(sceneTex, s, uv, 4.0) * 0.85
                  + sampleBloom(sceneTex, s, uv, 9.0) * 0.48;
        } else {
            // Pure Crisp: minimal subtle glow
            bloom = sampleBloom(sceneTex, s, uv, 2.0) * 0.18;
        }

        float3 color = base + bloom;

        if (u.displayMode == 1) {
            // Crisp scanlines
            float scan = sin(uv.y * 1200.0 * 3.14159265) * 0.5 + 0.5;
            color *= mix(0.84, 1.04, scan);
            // Subtle RGB phosphor triad
            float triad = sin(uv.x * 1600.0 * 3.14159265) * 0.04;
            color *= float3(1.0 + triad, 1.0 - triad * 0.5, 1.0 + triad * 0.5);
        }

        // Subtle vignette on Phosphor HD & Arcade CRT
        if (u.displayMode != 2) {
            float2 v = (uv - 0.5) * 2.0;
            float vig = 1.0 - dot(v, v) * (u.displayMode == 1 ? 0.16 : 0.07);
            color *= clamp(vig, 0.72, 1.0);
        }

        // Red edge pulse when a city is lost
        if (u.hitFlash > 0.01) {
            float2 d = abs(uv - 0.5) * 2.0;
            float edge = smoothstep(0.55, 1.0, max(d.x, d.y));
            color += float3(0.85, 0.08, 0.08) * u.hitFlash * (0.22 + 0.55 * edge);
        }

        // Tone-map HDR highlights smoothly into sRGB display range
        color = color / (1.0 + color * 0.24);
        return float4(clamp(color, 0.0, 1.0), 1.0);
    }
    """#
}
