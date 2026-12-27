// What Missile Command looks like: its own Metal shaders (Shaders.swift), translated. BBCGameKit/Web/page/render.js has the rest.
export const bloom = { threshold: 1.18, knee: 0.35, gain: 0.68 };

export const backdrop = `
float mound(float x, float centre) { return 24.0 * (1.0 - smoothstep(30.0, 68.0, abs(x - centre))); }
// The ground, with an embankment under each battery.
float groundTop(float x) { return 104.0 + max(mound(x, 92.0), max(mound(x, 512.0), mound(x, 932.0))); }

void main() {
  vec2 w = vec2(cam.x + (uv.x - 0.5) * cam.z, cam.y + (0.5 - uv.y) * cam.w), arena = level.xy;
  float t = params.x, hit = level.w;
  colour = vec4(0.0, 0.0, 0.0, 1.0);
  if (max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y)) > 0.0) return;

  if (params.y > 0.5) {               // BBC Micro: black sky and stepped ground
    vec2 q = floor(w / 4.0) * 4.0 + 2.0;
    float top = floor(groundTop(q.x) / 4.0) * 4.0;
    vec3 col = q.y >= top ? vec3(0.0) : q.y >= top - 4.0 ? rockB.rgb : rockA.rgb;
    colour.rgb = col + vec3(0.75, 0.12, 0.08) * hit * 0.45;
    return;
  }

  // Night sky with thin high cloud.
  float sy = clamp(w.y / arena.y, 0.0, 1.0);
  float cloud = fbm(w * vec2(0.0028, 0.007) + vec2(t * 0.012, 0.0) + params.w);
  vec3 col = mix(mix(vec3(0.055, 0.070, 0.115), skyBottom.rgb * 0.45, 0.50), skyTop.rgb * 0.55, pow(sy, 0.68));
  col += mix(vec3(0.14, 0.18, 0.24), planet.rgb * 0.55, 0.35) * pow(cloud, 1.7) * 0.16 * smoothstep(0.14, 0.58, sy);
  if (sy > 0.25) {
    vec2 cell = floor(w / 18.0);
    float h = hash21(cell + 19.4);
    if (h < 0.020) {
      vec2 at = vec2(hash21(cell + 2.3), hash21(cell + 7.1)) * 0.7 + 0.15;
      float tw = 0.60 + 0.40 * sin(t * (2.0 + h * 22.0) + h * 31.0);
      col += vec3(0.88, 0.94, 1.0) * mstep(0.09, 0.0, length(fract(w / 18.0) - at)) * tw * smoothstep(0.25, 0.55, sy) * 0.72;
    }
  }

  // Two ranges of far mountains.
  if (w.y < 148.0 + 92.0 * pow(fbm(vec2(w.x * 0.004 + 6.4, params.w)), 1.45))
    col = mix(col, vec3(0.032, 0.038, 0.056) + skyBottom.rgb * 0.12, 0.80);
  if (w.y < 122.0 + 72.0 * pow(fbm(vec2(w.x * 0.0055 + 2.1, params.w)), 1.35))
    col = mix(col, vec3(0.018, 0.022, 0.034) + skyBottom.rgb * 0.08, 0.92);

  // The ground, and the light along its edge.
  float top = groundTop(w.x);
  if (w.y < top) {
    vec3 upper = mix(vec3(0.14, 0.125, 0.115), rockA.rgb * 0.34, 0.38), lower = mix(vec3(0.045, 0.045, 0.052), rockA.rgb * 0.12, 0.32);
    col = mix(upper, lower, clamp((top - w.y) / 56.0, 0.0, 1.0));
    col *= 0.80 + 0.34 * fbm(w * vec2(0.04, 0.14)) + 0.12 * (vnoise(w * 0.22) - 0.5);
  }
  float off = abs(w.y - top);
  col += mix(vec3(0.45, 0.50, 0.58), rockB.rgb * 0.72, 0.55) * (exp(-off / 1.4) * 0.42 + exp(-off / 6.0) * 0.08);

  // Light from explosions and exhausts.
  vec3 lit = vec3(0.0);
  for (int i = 0; i < 6; i++) {
    vec4 lp = lightPos(i);
    if (lp.w <= 0.0) continue;
    float dist = length(lp.xy - w);
    if (dist > lp.z) continue;
    float att = 1.0 - dist / lp.z;
    lit += lightCol(i).rgb * lp.w * att * att;
  }
  col += col * lit * 1.85 + lit * 0.065;

  // The horizon flashes red when a city is lost.
  colour.rgb = col + vec3(1.0, 0.20, 0.12) * hit * 0.32 * mstep(260.0, 40.0, abs(w.y - 104.0));
}`;

export const composite = `void main() {
  if (int(a.x + 0.5) == 2) {          // BBC Micro: straight from the sprites
    colour = vec4(clamp(drawn(scene, uv).rgb + flash.rgb, 0.0, 1.0) * a.w, 1.0);
    return;
  }
  vec2 dir = uv - 0.5;
  float ca = 0.0004 * dot(dir, dir) * 4.0;
  vec3 col = vec3(drawn(scene, uv - dir * ca).r, drawn(scene, uv).g, drawn(scene, uv + dir * ca).b);
  col += drawn(bloom, uv).rgb * a.y + flash.rgb;
  col = aces(col * 1.05);
  col *= 1.0 - dot(dir, dir) * 0.45;
  col += (hash21(gl_FragCoord.xy + fract(a.z) * 91.0) - 0.5) * 0.012;
  colour = vec4(col * a.w, 1.0);
}`;
