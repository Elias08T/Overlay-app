#include <metal_stdlib>
using namespace metal;

struct Eye {            // one per eye
    float4 vp;          // x, y, width, height of this eye in pixels
    float4 tanv;        // tan of half view x, y; room size factor; sideways shift
    float4 grade;       // brightness, warmth, color, sharpness
    float4 cam;         // fx/W, fy/H, cx/W, cy/H of the camera picture
    float4 misc;        // flipped picture (1 or -1), photo mix, edge fade, picture on
    float4 pano;        // photo angle x, y, full circle, yaw
    float4 depth;       // hide behind real things: on, nearest distance that counts, slack; fill the edges
    float4 mem;         // where the remembered room was seen from, and how far its walls are
    float4 night;       // how dark it is, how far the light has spread, floor height
    float4 who;         // which eye, 0 left 1 right
    float4 place;       // where you watch: which, how much of it shows, yaw of the screen, floor height
    float4 placeInfo;   // distance and width of the screen, 3D video, time
    float4 see;         // contrast, grain smoothing, clarity of windows
    float4 lens;        // what undoes the lenses: two bends, size of a dot, color fringe
    float4 lampInfo;    // how many lights, depth there, how dim the real room is
    float4 lamp[4];     // where each light is, and how strong
    float4 glow[4];     // its color
    float4 world;       // a place around you: which way is its front, how far it reaches round, what moves in it, time
    float4x4 head;      // head rotation in the room
    float4x4 turn;      // how far your head has turned since the camera picture was taken
};
struct Quad {
    float4x4 mvp;
    float4 size;        // width, height, corner, kind
    float4 look;        // fade, hover, has content, blur 0...1
    float4 tint;        // glass color, darkness
    float4 hover;       // centre x, y, width, height
    float4 uv;          // zoom, pan x, pan y, content aspect
    float4 extra;       // rim, hover glow, style, time
    float4 color;       // pointer color, press amount
    float4 hoverFix;    // edge bend, goes behind things, press light, hand shows through
    float4 hit;         // the button that lit up
    float4 hitColor;
    float4 eye;         // your eye, measured from this window
    float4 more;        // planet picture ready, ring picture ready, sky ready, planet size
    float4 bend;        // how curved, 3D video (1 side by side, 2 top and bottom), light it throws, slices
};
struct VOut { float4 pos [[position]]; float2 uv; float z; float3 g0 [[flat]]; float3 g1 [[flat]]; float3 g2 [[flat]]; float3 g3 [[flat]]; float3 g4 [[flat]]; float3 g5 [[flat]]; };

// the average color of one part of a picture, so its light is steady and has no stripes in it
static float3 patch(texture2d<float> t, float2 a, float2 b, float two) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float3 c = float3(0.0);
    for (int i = 0; i < 36; i++) { float2 u = mix(a, b, (float2(float(i % 6), float(i / 6)) + 0.5) / 6.0); if (two > 1.5) { u.y *= 0.5; } else if (two > 0.5) { u.x *= 0.5; } c += t.sample(s, u, level(0.0)).rgb; }
    return c / 36.0;
}
static float hash2(float2 p) { float3 q = fract(float3(p.x, p.y, p.x) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
static float hash3(float3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }

static float2 camUV(float2 frag, constant Eye& e) {
    float2 n = (frag - e.vp.xy) / e.vp.zw * 2.0 - 1.0;
    float2 d = float2(n.x * e.tanv.x + e.tanv.w, n.y * e.tanv.y) / e.tanv.z;
    float3 v = (e.turn * float4(d.x, -d.y, -1.0, 0.0)).xyz; d = float2(v.x, -v.y) / max(0.05, -v.z);
    return float2(e.cam.z + d.x * e.cam.x * e.misc.x, e.cam.w + d.y * e.cam.y * e.misc.x);
}
static float3 tone(float3 c, constant Eye& e) {
    float l = dot(c, float3(0.3, 0.59, 0.11));
    c = mix(float3(l), c, e.grade.z);
    c *= float3(1.0 + e.grade.y * 0.28, 1.0, 1.0 - e.grade.y * 0.28); c = max(mix(float3(0.42), c, e.see.x), 0.0);
    return clamp(c * e.grade.x, 0.0, 1.0);
}
static float3 around(float2 frag, constant Eye& e, texture2d<float> photo, float lod) {
    constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float2 n = (frag - e.vp.xy) / e.vp.zw * 2.0 - 1.0;
    float3 d = normalize((e.head * float4(n.x * e.tanv.x, -n.y * e.tanv.y, -1.0, 0.0)).xyz);
    float yaw = atan2(d.x, -d.z) - e.pano.w, pit = asin(clamp(d.y, -1.0, 1.0));
    yaw = atan2(sin(yaw), cos(yaw));
    float a = yaw / e.pano.x + 0.5;
    if (e.pano.z < 0.5) { a = abs(fract((a + 1.0) * 0.5) * 2.0 - 1.0); }
    float b = 0.5 - pit / e.pano.y;
    float o = max(abs(b - 0.5) - 0.5, 0.0);
    float base = max(0.0, log2(float(photo.get_width()) / e.pano.x * e.tanv.x * 2.0 / e.vp.z));
    return photo.sample(s, float2(a, clamp(b, 0.004, 0.996)), level(base + lod + min(6.0, o * 34.0))).rgb * (1.0 - 0.55 * smoothstep(0.0, 1.2, o));
}

// how much of the place shows here. It opens from straight ahead and its edge is soft
static float3 lookAt(float2 frag, constant Eye& e) { float2 n = (frag - e.vp.xy) / e.vp.zw * 2.0 - 1.0; return normalize((e.head * float4(n.x * e.tanv.x, -n.y * e.tanv.y, -1.0, 0.0)).xyz); }
static float reach(float2 frag, constant Eye& e) {
    if (e.world.y > 3.5) { return 1.0; } float3 d = lookAt(frag, e); float a = acos(clamp(d.x * sin(e.world.x) - d.z * cos(e.world.x), -1.0, 1.0)), wide = 0.05 + 0.2 * smoothstep(0.0, 0.8, e.world.y);
    return smoothstep(e.world.y + wide, e.world.y - wide, a) * smoothstep(0.0, 0.12, e.world.y);
}
// small things in the air: 1 snow, 2 leaves, 3 glints of light, 4 a shooting star
static float3 alive(float2 frag, constant Eye& e, float3 c) {
    int kind = int(e.world.z + 0.5); if (kind == 0) { return c; } float3 d = lookAt(frag, e); float t = e.world.w, side = e.who.x > 0.5 ? 1.0 : -1.0;
    if (kind == 4) {   // now and then a shooting star
        float n = floor(t / 11.0), f = t - n * 11.0; if (f > 0.8 || d.y < 0.05) { return c; } float y = e.world.x + (hash2(float2(n, 3.0)) - 0.5) * 1.3, p = 0.35 + 0.4 * hash2(float2(n, 8.0)), a = hash2(float2(n, 5.0)) > 0.5 ? 1.0 : -1.0;
        float2 q = float2(atan2(d.x, -d.z) - y, asin(clamp(d.y, -1.0, 1.0)) - p), way = normalize(float2(a, -0.45)); float l = dot(q, way), w = length(q - way * l), head = f * 0.55;
        return c + float3(0.85, 0.92, 1.0) * smoothstep(0.0028, 0.0005, w) * smoothstep(head - 0.2, head, l) * step(l, head) * (1.0 - f / 0.8) * 1.3;
    }
    float yaw = atan2(d.x, -d.z), pit = d.y / max(0.25, length(d.xz)); if (abs(pit) > 2.2) { return c; }
    for (int i = 0; i < 4; i++) {
        float n = 9.0 + float(i) * 8.0, far = 0.8 + float(i) * 0.9, fall = kind == 1 ? 0.55 : kind == 2 ? 0.34 : 0.05; n = round(n * 6.2831853) / 6.2831853;
        float2 q = float2((yaw + side * 0.032 / far) * n + (kind == 3 ? 0.0 : 0.35 * sin(t * 0.4 + float(i))), pit * n + t * fall * n / 9.0), id = floor(q), f = fract(q) - 0.5; id.x = fmod(id.x + 400.0 * round(n * 6.2831853), round(n * 6.2831853));
        float h = hash2(id + float(i) * 37.0); if (h > (kind == 1 ? 0.5 : kind == 2 ? 0.07 : 0.1)) { continue; }
        float2 o = (float2(hash2(id + 5.3), hash2(id + 9.1)) - 0.5) * 0.6 + float2(sin(t * (0.6 + h * 3.0) + h * 50.0), 0.0) * 0.1, g = f - o; if (kind == 2) { float a = t * (1.0 + h * 9.0) + h * 60.0; g = float2(g.x * cos(a) - g.y * sin(a), (g.x * sin(a) + g.y * cos(a)) * (1.6 + sin(a * 1.3))); }
        float z = kind == 1 ? 0.05 + 0.04 * hash2(id + 2.0) : kind == 2 ? 0.07 : 0.025, m = smoothstep(z, z * (kind == 2 ? 0.6 : 0.15), length(g));
        c = kind == 1 ? mix(c, float3(0.97, 0.98, 1.0), m * 0.75) : kind == 2 ? mix(c, mix(float3(0.62, 0.26, 0.07), float3(0.85, 0.55, 0.15), hash2(id + 7.0)), m) : c + float3(1.0, 0.85, 0.6) * m * 0.5 * (0.5 + 0.5 * sin(t * 1.3 + h * 90.0));
    }
    return c;
}

// what the camera saw of this direction a moment ago. alpha 0 where it never looked
static float4 remembered(float2 frag, constant Eye& e, texture2d<float> mem) {
    constexpr sampler s(filter::linear, s_address::repeat, t_address::clamp_to_edge);
    float2 n = (frag - e.vp.xy) / e.vp.zw * 2.0 - 1.0;
    float3 d = normalize((e.head * float4(n.x * e.tanv.x, -n.y * e.tanv.y, -1.0, 0.0)).xyz), o = e.head[3].xyz - e.mem.xyz;
    float b = dot(o, d), t = -b + sqrt(max(0.01, b * b - dot(o, o) + e.mem.w * e.mem.w)); float3 q = normalize(o + d * t);
    float4 c = mem.sample(s, float2(atan2(q.x, -q.z) / 6.2831853 + 0.5, 0.5 - asin(clamp(q.y, -1.0, 1.0)) / 3.1415927));
    return float4(c.rgb / max(c.a, 0.02), smoothstep(0.1, 0.7, c.a));
}

vertex VOut fullV(uint i [[vertex_id]]) {
    float2 p = float2((i << 1) & 2, i & 2);
    VOut o; o.pos = float4(p * float2(2, -2) + float2(-1, 1), 0, 1); o.uv = p; o.z = 1; return o;
}
// camera picture (two planes) to plain color
fragment float4 rgbF(VOut in [[stage_in]], texture2d<float> Y [[texture(0)]], texture2d<float> C [[texture(1)]], constant float4& full [[buffer(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float y = Y.sample(s, in.uv).r; float2 c = C.sample(s, in.uv).rg - 0.5;
    if (full.x < 0.5) { y = (y - 0.0627) * 1.164; c *= 1.138; }
    if (full.y > 0.5) { c *= 0.94; }
    return float4(saturate(float3(y + 1.5748 * c.y, y - 0.1873 * c.x - 0.4681 * c.y, y + 1.8556 * c.x)), 1);
}
// Averages the camera over time. The last result is turned to match where you look now, and kept only where it still agrees with the new picture, so nothing smears
struct Mem0 { float4x4 turn; float4 cam; float4 mem; float4 more; };
fragment float4 steadyF(VOut in [[stage_in]], constant Mem0& m [[buffer(0)]], texture2d<float> now [[texture(0)]], texture2d<float> old [[texture(1)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float2 px = 1.0 / float2(now.get_width(), now.get_height()); float3 c = now.sample(s, in.uv).rgb; if (m.more.y > 0.5) { return float4(c, 1); }
    float2 d = float2((in.uv.x - m.cam.z) / m.cam.x, (in.uv.y - m.cam.w) / m.cam.y) * m.more.x; float3 v = (m.turn * float4(d.x, -d.y, -1.0, 0.0)).xyz;
    if (v.z > -0.05) { return float4(c, 1); } float2 u = float2(m.cam.z + v.x / -v.z * m.cam.x * m.more.x, m.cam.w - v.y / -v.z * m.cam.y * m.more.x); if (any(u < 0.0) || any(u > 1.0)) { return float4(c, 1); }
    float3 a = c, b = c * c; for (int i = 0; i < 8; i++) { int k = i < 4 ? i : i + 1; float3 q = now.sample(s, in.uv + float2(float(k % 3) - 1.0, float(k / 3) - 1.0) * px).rgb; a += q; b += q * q; }
    a /= 9.0; float3 dev = sqrt(max(b / 9.0 - a * a, 0.0)) * 1.15 + m.more.z * 0.35 + 0.002; float3 h = old.sample(s, u, level(0.0)).rgb, k = clamp(h, a - dev, a + dev);
    float off = length(h - k) / (length(dev) + 0.004), fast = length((u - in.uv) / px); return float4(mix(k, c, clamp(0.13 + off * 0.5 + min(0.2, fast * 0.012), 0.13, 1.0)), 1);
}
// adds this camera picture to the remembered room
struct Mem { float4x4 unhead; float4 cam; float4 mem; float4 more; };
fragment float4 memF(VOut in [[stage_in]], constant Mem& m [[buffer(0)]], texture2d<float> room [[texture(0)]], texture2d<float, access::read> real [[texture(4)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float yaw = (in.uv.x - 0.5) * 6.2831853, pit = (0.5 - in.uv.y) * 3.1415927;
    float3 p = m.mem.xyz + float3(sin(yaw) * cos(pit), sin(pit), -cos(yaw) * cos(pit)) * m.mem.w; float3 c = (m.unhead * float4(p, 1)).xyz;
    if (c.z > -0.05) { discard_fragment(); }
    float2 u = float2(m.cam.z + c.x / -c.z * m.cam.x * m.more.x, m.cam.w - c.y / -c.z * m.cam.y * m.more.x), f = smoothstep(float2(0), float2(0.08), u) * smoothstep(float2(0), float2(0.08), 1.0 - u);
    float w = f.x * f.y; if (w < 0.01) { discard_fragment(); }
    if (m.more.y > 0.5) { float d = real.read(uint2(u * float2(real.get_width(), real.get_height()))).r; w *= smoothstep(0.55, 0.8, d); }   // leaves your hands out of it
    w *= m.more.z; return float4(room.sample(s, u).rgb * w, w);
}
static float deep(float2 u, texture2d<float, access::read> real) {
    float2 s = float2(real.get_width(), real.get_height()), p = clamp(u, 0.0, 1.0) * s - 0.5, f = fract(p); int2 b = int2(floor(p)), m = int2(s) - 1; float v[4];
    for (int i = 0; i < 4; i++) { v[i] = real.read(uint2(clamp(b + int2(i & 1, i >> 1), int2(0), m))).r; }
    return mix(mix(v[0], v[1], f.x), mix(v[2], v[3], f.x), f.y);
}
static float3 spot(float2 u, constant Eye& e, texture2d<float, access::read> real) {   // where in the room this bit of picture is
    float d = deep(u, real); return (e.head * transpose(e.turn) * float4((u.x - e.cam.z) / (e.cam.x * e.misc.x) * d, -(u.y - e.cam.w) / (e.cam.y * e.misc.x) * d, -d, 1.0)).xyz;
}
// a dark room, lit by what the depth sensor feels: soft light along the foot of walls and furniture, spreading out from you
static float3 nightLight(float2 u, constant Eye& e, texture2d<float, access::read> real) {
    float2 px = 2.0 / float2(real.get_width(), real.get_height());
    float3 p = spot(u, e, real), a = spot(u + float2(px.x, 0.0), e, real) - spot(u - float2(px.x, 0.0), e, real), b = spot(u + float2(0.0, px.y), e, real) - spot(u - float2(0.0, px.y), e, real);
    float3 n = normalize(cross(a, b) + 1e-6), eye = e.head[3].xyz, v = normalize(eye - p); n = dot(n, v) < 0.0 ? -n : n;
    float d = length(eye - p), up = smoothstep(0.55, 0.9, n.y), side = 1.0 - smoothstep(0.25, 0.6, abs(n.y)), h = max(0.0, p.y - e.night.z);
    float seen = 1.0 - smoothstep(e.night.y - 1.6, e.night.y, d), front = exp(-pow((d - e.night.y + 0.8) * 1.6, 2.0)) * (1.0 - smoothstep(5.0, 7.0, e.night.y));
    float foot = side * exp(-h * 4.5), floorGlow = up * (1.0 - smoothstep(0.05, 0.3, h)) * 0.16, form = 0.05 + 0.13 * max(dot(n, v), 0.0), edge = smoothstep(0.1, 0.5, (length(a) + length(b)) / max(d, 0.3));
    float3 warm = float3(1.0, 0.76, 0.5), cool = float3(0.5, 0.66, 0.9);
    return (warm * (foot * 0.75 + floorGlow) + cool * (form + edge * 0.16)) * 1.8 * exp(-d * 0.13) * seen + warm * front * 0.16;
}
// ---- places to watch in. Everything is worked out from the direction you look, so it's sharp, still and light on the phone
static float3 stars(float3 d, float n, float many, float pix) {
    float3 q = d * n, id = floor(q), c = float3(0.0);
    for (int i = 0; i < 2; i++) {
        float3 k = id + (i == 0 ? float3(0.0) : sign(fract(q) - 0.5)); float r = hash3(k + 3.1); if (r > many) { continue; }
        float3 o = float3(hash3(k + 11.7), hash3(k + 27.3), hash3(k + 41.9)); float far = length(normalize(k + 0.2 + o * 0.6) - d), w = pix * mix(0.75, 1.25, o.x);
        float lit = o.y * o.y * 0.85 + 0.12; c += mix(float3(0.72, 0.83, 1.0), float3(1.0, 0.88, 0.74), o.z) * lit * exp(-far * far / (w * w));
    }
    return c;
}
static float ridge(float y, float k) { return 0.055 * k + 0.03 * sin(y * 3.0 + 1.0) + 0.017 * sin(y * 7.0 + 2.0 * k) + 0.007 * sin(y * 17.0 + 0.5) + 0.0035 * sin(y * 41.0 + k); }
// northern lights: thin curtains, stacked and folded, green low down and violet where they end
static float3 lights(float3 d, float t) {
    if (d.y < 0.02) { return float3(0.0); } float3 c = float3(0.0); float2 b = d.xz / (d.y + 0.22);
    for (int i = 0; i < 12; i++) {
        float k = float(i) / 11.0; float2 p = b * (1.0 + k * 0.5); float w = p.y * 1.1 + 0.55 * sin(p.x * 0.9 + t * 0.07) + 0.22 * sin(p.x * 2.3 - t * 0.11 + 1.0), fold = abs(sin(w * 1.7 + 0.35 * sin(p.x * 1.3 + t * 0.05)));
        float ray = 0.65 + 0.35 * sin(p.x * 13.0 + 3.0 * sin(p.x * 3.1 + t * 0.2)) * sin(p.x * 5.0 - t * 0.3), sheet = pow(1.0 - fold, 7.0) * ray * (0.45 + 0.55 * sin(p.x * 0.6 - t * 0.04 + 2.0));
        c += max(0.0, sheet) * mix(float3(0.10, 0.95, 0.48), float3(0.52, 0.16, 0.85), smoothstep(0.25, 1.0, k)) * (1.0 - k * 0.75);
    }
    return c * 0.62 * smoothstep(0.03, 0.3, d.y);
}
static float3 evening(float3 d, float pix, bool sharp) {
    float up = max(d.y, 0.0), y = atan2(d.x, -d.z), to = pow(max(-d.z, 0.0), 2.0);
    float3 c = mix(float3(0.075, 0.115, 0.17), float3(0.007, 0.012, 0.034), pow(saturate(up * 1.15), 0.42)) + float3(0.17, 0.075, 0.05) * exp(-up * 7.5) * to;
    if (sharp) { c += stars(d, 38.0, 0.3, pix) * smoothstep(0.1, 0.5, up) * 0.9; }
    float soft = sharp ? pix : 0.012, b = ridge(y + 0.6, 1.9), f = ridge(y, 0.9) * 0.8;
    c = mix(c, float3(0.028, 0.045, 0.074) + float3(0.04, 0.018, 0.012) * to, smoothstep(soft, -soft, d.y - b)); return mix(c, float3(0.008, 0.014, 0.026), smoothstep(soft, -soft, d.y - f));
}
static float3 venue(float2 frag, constant Eye& e, float3 left, float3 right, texture2d<float> sky) {
    float2 n = (frag - e.vp.xy) / e.vp.zw * 2.0 - 1.0; float3 w = normalize((e.head * float4(n.x * e.tanv.x, -n.y * e.tanv.y, -1.0, 0.0)).xyz);
    float a = e.place.z, sa = sin(a), ca = cos(a), pix = 2.0 * e.tanv.y / e.vp.w; float3 d = float3(w.x * ca - w.z * sa, w.y, w.x * sa + w.z * ca);
    float h = max(0.35, e.head[3].y - e.place.w), far = e.placeInfo.x, half1 = e.placeInfo.y * 0.5; int kind = int(e.place.x + 0.5); float3 c;
    float3 mean = (left + right) * 0.5; float side = smoothstep(-0.7, 0.7, d.x / max(0.2, -d.z));
    if (kind == 1) {
        float3 col = mix(left, right, side); float front = pow(saturate(-d.z * 0.5 + 0.5), 2.5);
        c = float3(0.011, 0.010, 0.013) + col * 0.05 * front * exp(-abs(d.y) * 2.4);
        if (d.y < -0.01) {
            float3 p = d * (h / -d.y); float2 q = float2(max(abs(p.x) - half1, 0.0), p.z + far); float near = exp(-length(p.xz) * 0.16);
            c += mix(left, right, smoothstep(-half1, half1, p.x)) * 0.2 / (1.0 + dot(q, q) * 1.3) * near;
            // small warm lights along the aisles
            for (int i = 0; i < 2; i++) { float x = (i == 0 ? -1.0 : 1.0) * (half1 + 0.55), z = (floor(p.z / 0.9) + 0.5) * 0.9; float2 g = p.xz - float2(x, z); float r = dot(g, g); c += float3(1.0, 0.6, 0.3) * (exp(-r * 260.0) * 0.42 + exp(-r * 14.0) * 0.045) * near * smoothstep(-far - 1.2, -far - 0.4, z); }
        }
    } else if (kind == 2 || kind == 5) {
        if (d.y > 0.0) { c = evening(d, pix, true); if (kind == 5) { c += lights(d, e.placeInfo.w) * smoothstep(0.0, pix * 2.0, d.y - ridge(atan2(d.x, -d.z) + 0.6, 1.9)); } }
        else {
            float3 p = d * (h / min(d.y, -0.004)) * -1.0; float t = e.placeInfo.w, calm = exp(-length(p.xz) * 0.07);
            float2 rip = float2(sin(p.x * 2.1 + p.z * 1.3 + t * 0.7) + 0.6 * sin(p.x * 5.3 - p.z * 3.1 - t * 1.1), sin(p.z * 3.7 + t * 0.9) + 0.6 * sin(p.z * 7.9 + p.x * 2.3 + t * 1.3)) * 0.008 * calm;
            float3 up = normalize(float3(d.x + rip.x, -d.y + abs(rip.y) * 0.6, d.z)); float edge = pow(1.0 - saturate(-d.y), 3.0);
            c = evening(up, pix, false); if (kind == 5) { c += lights(up, e.placeInfo.w) * smoothstep(0.0, 0.03, up.y - ridge(atan2(up.x, -up.z) + 0.6, 1.9)); } c = c * mix(0.35, 0.9, edge) + float3(0.002, 0.005, 0.009);
            float2 q = float2(max(abs(p.x) - half1, 0.0), p.z + far); c += mix(left, right, smoothstep(-half1, half1, p.x)) * 0.09 / (1.0 + dot(q, q) * 0.9) * (1.0 + rip.y * 30.0);
        }
    } else {
        float3 m = normalize(float3(0.35, 0.8, 0.48)); float b = dot(d, m); c = float3(0.004, 0.005, 0.012) + float3(0.022, 0.02, 0.034) * exp(-b * b * 9.0);
        if (e.who.z > 0.5) { constexpr sampler z(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge); c = pow(sky.sample(z, float2(atan2(d.x, -d.z) / 6.2831853 + 0.5, 0.5 - asin(clamp(d.y, -1.0, 1.0)) / 3.1415927), level(0.0)).rgb, float3(1.15)) * 0.95; }
        else { c += stars(d, 30.0, 0.34, pix) + stars(d.yzx, 64.0, 0.2, pix) * 0.55; }
        c += mean * 0.012; if (e.world.y < 8.0) { c *= 2.4; }   // around you it can be brighter than behind a film
    }
    return max(c + (hash2(frag + fract(e.placeInfo.w) * 61.0) - 0.5) / 255.0, 0.0);   // a hair of noise, too fine to see, so dark fades have no bands
}
// The camera as it is. Every dot on the screen is the average of all the camera's dots behind it, which is what keeps it clean and crisp at once
static float3 plainly(float2 u, float2 ur, float2 ub, constant Eye& e, texture2d<float> room) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float2 z = float2(room.get_width(), room.get_height()), dx = dfdx(u), dy = dfdy(u); float n = max(length(dx * z), length(dy * z));
    int k = e.see.w > 0.5 ? 2 : n > 2.3 ? 3 : 2; float3 c = float3(0.0); bool split = any(abs(ur - ub) * z > 0.3);
    for (int i = 0; i < k * k; i++) {
        float2 o = (float2(float(i % k), float(i / k)) + 0.5) / float(k) - 0.5, q = dx * o.x + dy * o.y;
        c += split ? float3(room.sample(s, ur + q, level(0.0)).r, room.sample(s, u + q, level(0.0)).g, room.sample(s, ub + q, level(0.0)).b) : room.sample(s, u + q, level(0.0)).rgb;
    }
    c /= float(k * k); if (e.grade.w < 0.004) { return c; }
    // a touch of crispness, only on edges that stand clear of the grain
    const float3 w = float3(0.3, 0.59, 0.11); float3 a = room.sample(s, u + dx, level(0.0)).rgb, b = room.sample(s, u - dx, level(0.0)).rgb, d = room.sample(s, u + dy, level(0.0)).rgb, f = room.sample(s, u - dy, level(0.0)).rgb;
    float l = dot(c, w), la = dot(a, w), lb = dot(b, w), ld = dot(d, w), lf = dot(f, w), lo = min(l, min(min(la, lb), min(ld, lf))), hi = max(l, max(max(la, lb), max(ld, lf))), noise = clamp(e.who.w, 0.004, 0.09);
    float more = (l - (la + lb + ld + lf) * 0.25) * e.grade.w * 2.2 * smoothstep(noise * 1.5, noise * 5.0, hi - lo); return saturate(c + clamp(more, lo - l - 0.02, hi - l + 0.02));
}
// the camera, cleaned up: grain is averaged away where nothing is going on, and only real edges get sharpened
static float3 cleaned(float2 u, constant Eye& e, texture2d<float> room) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); const float3 w = float3(0.3, 0.59, 0.11);
    float2 st = max(1.0 / float2(room.get_width(), room.get_height()), fwidth(u)) * 0.9; float3 c = room.sample(s, u).rgb; float l = dot(c, w);
    float noise = clamp(e.who.w, 0.004, 0.09) * mix(1.7, 0.9, smoothstep(0.05, 0.6, l)), calm = e.see.y, wide = noise * (0.5 + calm * 1.6), sum = 1.0, lo = l, hi = l; float3 avg = c, ring = float3(0.0);
    int many = e.see.w > 0.5 ? 4 : calm > 0.01 ? 12 : 4; for (int i = 0; i < many; i++) {
        float a = float(i) * 1.5708 + (i > 3 ? 0.7854 : 0.0) + (i > 7 ? 0.39 : 0.0), r = i < 4 ? 1.0 : i < 8 ? 1.5 : 2.6; float3 k = room.sample(s, u + float2(cos(a), sin(a)) * r * st).rgb; float kl = dot(k, w), d = (kl - l) / wide;
        float g = exp(-0.5 * d * d); avg += k * g; sum += g; if (i < 4) { ring += k * 0.25; lo = min(lo, kl); hi = max(hi, kl); }
    }
    avg /= sum; float edge = smoothstep(noise * 1.2, noise * 4.0, hi - lo); float3 base = mix(c, avg, min(1.0, calm * 1.5));
    float3 more = clamp((c - ring) * e.grade.w * 1.5, -0.16, 0.16); return saturate(base + more * edge);
}
// light you placed in the room, falling on the real things near it
static float3 lamps(float3 c, float2 frag, float2 u, constant Eye& e, texture2d<float, access::read> real) {
    float3 out1 = c * e.lampInfo.z; int n = int(e.lampInfo.x + 0.5); if (n == 0) { return out1; }
    bool deep1 = e.lampInfo.y > 0.5 && all(u > 0.0) && all(u < 1.0); float2 k = (frag - e.vp.xy) / e.vp.zw * 2.0 - 1.0; float3 look = normalize((e.head * float4(k.x * e.tanv.x, -k.y * e.tanv.y, -1.0, 0.0)).xyz), eye = e.head[3].xyz;
    float3 p = deep1 ? spot(u, e, real) : eye + look * 2.4; float lum = dot(c, float3(0.3, 0.59, 0.11)); float3 paint = mix(float3(lum), c, 0.75) + 0.03;
    for (int i = 0; i < min(n, 4); i++) { float3 d = p - e.lamp[i].xyz; float fall = e.lamp[i].w / (0.12 + dot(d, d) * 1.5); out1 += paint * e.glow[i].rgb * fall * 0.62; }
    return out1;
}
vertex VOut backV(uint i [[vertex_id]], constant Eye& e [[buffer(0)]], texture2d<float> film [[texture(3)]]) {
    float2 p = float2((i << 1) & 2, i & 2); VOut o; o.pos = float4(p * float2(2, -2) + float2(-1, 1), 0, 1); o.uv = p; o.z = 1; o.g0 = o.g1 = o.g2 = o.g3 = o.g4 = o.g5 = float3(0.0);
    if (e.place.y > 0.003) { o.g0 = patch(film, float2(0.0), float2(0.5, 1.0), e.placeInfo.z); o.g1 = patch(film, float2(0.5, 0.0), float2(1.0), e.placeInfo.z); }
    return o;
}
fragment float4 backF(VOut in [[stage_in]], constant Eye& e [[buffer(0)]], texture2d<float> room [[texture(0)]], texture2d<float> blur [[texture(1)]], texture2d<float> photo [[texture(2)]], texture2d<float, access::read> real [[texture(4)]], texture2d<float> mem [[texture(5)]], texture2d<float> sky [[texture(8)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    // where this dot ends up once the lens has bent it
    float2 mid = e.vp.xy + e.vp.zw * 0.5, off = in.pos.xy - mid, t0 = off * e.lens.z; float r2 = dot(t0, t0), bend = 1.0 + e.lens.x * r2 + e.lens.y * r2 * r2; float2 at = mid + off * bend;
    if (e.who.y > 0.5) {   // the grid for photographing a lens: a line every twelfth of the screen's height, thicker every third, and a cross in the middle
        float step1 = e.vp.w / 12.0; float2 g = off / step1, n1 = round(g), d1 = abs(g - n1) * step1; float2 wide = select(float2(1.2), float2(2.6), fmod(abs(n1), 3.0) < 0.5); float2 on = 1.0 - smoothstep(wide, wide + 1.0, d1);
        float ring = 1.0 - smoothstep(1.5, 2.5, abs(length(off) - step1 * 0.5)), cross = max(on.x, on.y); bool main = abs(off.x) < 3.0 || abs(off.y) < 3.0; return float4(main ? float3(1.0, 0.25, 0.2) : float3(max(cross, ring)), 1);
    }
    if (e.place.y > 0.997 && e.world.y > 3.4) { float2 v = abs((in.pos.xy - e.vp.xy) / e.vp.zw * 2.0 - 1.0); return float4(venue(at, e, in.g0, in.g1, sky) * (1.0 - e.misc.z * smoothstep(0.85, 1.35, length(v))), 1); }
    // the place is everywhere you look, so the camera's picture isn't needed at all
    if (e.misc.y > 0.997 && e.world.y > 3.4 && e.place.y < 0.003) { float2 v = abs((in.pos.xy - e.vp.xy) / e.vp.zw * 2.0 - 1.0); return float4(tone(alive(at, e, around(at, e, photo, 0)), e) * (1.0 - e.misc.z * smoothstep(0.85, 1.35, length(v))), 1); }
    float2 u = camUV(at, e), ur = u, ub = u; if (e.lens.w > 0.0) { ur = camUV(mid + off * bend * (1.0 - e.lens.w * r2), e); ub = camUV(mid + off * bend * (1.0 + e.lens.w * r2), e); }
    float3 c = e.see.y < 0.02 ? plainly(u, ur, ub, e, room) : cleaned(u, e, room);
    float2 f = smoothstep(float2(0), float2(0.03), u) * smoothstep(float2(0), float2(0.03), 1.0 - u);
    // past the edge of the camera the light of the room carries on, softly, and never has to be painted in
    float2 o = max(abs(u - 0.5) - 0.44, 0.0), fold = 0.5 + clamp(u - 0.5, -0.44, 0.44);
    float3 far = float3(0.0); for (int i = 0; i < 6; i++) { float t = float(i) * 1.047; far += blur.sample(s, clamp(fold + float2(cos(t), sin(t)) * (0.05 + length(o) * 0.7), 0.03, 0.97)).rgb; }
    far *= exp(-2.6 * length(o)) * 0.72 / 6.0;
    if (e.depth.w > 0.5) { float4 old = remembered(at, e, mem); far = mix(far, old.rgb * 0.92, old.a); }
    float3 r = tone(mix(far, c, f.x * f.y), e);
    if (e.night.x > 0.005) { r = r * (1.0 + e.night.x * 0.8) * (1.0 - 0.35 * e.night.x) + nightLight(u, e, real) * e.night.x * f.x * f.y; }
    if (e.lampInfo.x > 0.5 || e.lampInfo.z < 0.995) { r = lamps(r, at, u, e, real); r = r / (1.0 + max(0.0, max(r.r, max(r.g, r.b)) - 0.85) * 0.8); }
    if (e.misc.y > 0.005) { float k = e.misc.y * reach(at, e); if (k > 0.002) { r = mix(r, tone(alive(at, e, around(at, e, photo, 0)), e), k); } }
    float2 n = abs((in.pos.xy - e.vp.xy) / e.vp.zw * 2.0 - 1.0);
    r *= e.misc.w; if (e.place.y > 0.003) { float k = e.place.y * reach(at, e); if (k > 0.002) { r = mix(r, venue(at, e, in.g0, in.g1, sky), k); } }
    return float4(r * (1.0 - e.misc.z * smoothstep(0.85, 1.35, length(n))), 1);
}

vertex VOut quadV(uint i [[vertex_id]], constant Quad& q [[buffer(1)]], texture2d<float> ui [[texture(3)]]) {
    float2 p = float2(float(i >> 1) / max(1.0, q.bend.w), float(i & 1)); float x = (p.x - 0.5) * q.size.x, z = 0.0;
    if (q.bend.x > 0.0001) { float a = x * q.bend.x; x = sin(a) / q.bend.x; z = (1.0 - cos(a)) / q.bend.x; }   // wraps around you, like a cinema screen
    int kd = int(q.size.w + 0.5);
    if (kd < 2 && abs(q.more.x) > 0.0005) { float h = q.size.x / 6.0, d = abs(x) - h; if (d > 0.0) { x = sign(x) * (h + d * cos(q.more.x)); z += d * sin(q.more.x); } }   // opens like a folded map: the sides swing out flat
    VOut o; o.pos = q.mvp * float4(x, (0.5 - p.y) * q.size.y, z, 1); o.uv = p; o.z = o.pos.w; o.g0 = o.g1 = o.g2 = o.g3 = o.g4 = o.g5 = float3(0.0);
    if (int(q.size.w + 0.5) == 2 && q.bend.z > 0.01) {
        o.g0 = patch(ui, float2(0.0, 0.0), float2(0.34, 0.5), q.bend.y); o.g1 = patch(ui, float2(0.33, 0.0), float2(0.67, 0.5), q.bend.y); o.g2 = patch(ui, float2(0.66, 0.0), float2(1.0, 0.5), q.bend.y);
        o.g3 = patch(ui, float2(0.0, 0.5), float2(0.34, 1.0), q.bend.y); o.g4 = patch(ui, float2(0.33, 0.5), float2(0.67, 1.0), q.bend.y); o.g5 = patch(ui, float2(0.66, 0.5), float2(1.0, 1.0), q.bend.y);
    }
    return o;
}
// undoes what the viewer's lenses do: straight lines come out straight, and the color fringes near the edge close up
struct Warp { float4 mid; float4 lens; float4 area; };
// reads between dots without going soft
static float4 crisp(texture2d<float> t, float2 p, float2 z) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float2 c = floor(p - 0.5) + 0.5, f = p - c, w0 = f * (-0.5 + f * (1.0 - 0.5 * f)), w1 = 1.0 + f * f * (-2.5 + 1.5 * f), w2 = f * (0.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (-0.5 + 0.5 * f), w = w1 + w2, m = (c + w2 / w) / z, a = (c - 1.0) / z, b = (c + 2.0) / z;
    float4 o = t.sample(s, float2(m.x, a.y)) * (w.x * w0.y) + t.sample(s, float2(a.x, m.y)) * (w0.x * w.y) + t.sample(s, m) * (w.x * w.y) + t.sample(s, float2(b.x, m.y)) * (w3.x * w.y) + t.sample(s, float2(m.x, b.y)) * (w.x * w3.y);
    return max(o / (w.x * w0.y + w0.x * w.y + w.x * w.y + w3.x * w.y + w.x * w3.y), 0.0);
}
fragment float4 warpF(VOut in [[stage_in]], constant Warp& w [[buffer(0)]], texture2d<float> scene [[texture(0)]]) {
    float2 o = in.pos.xy - w.mid.xy; float2 t = o * w.lens.z; float r = dot(t, t), f = (1.0 + w.lens.x * r + w.lens.y * r * r) * w.area.z, c = w.lens.w * r;
    float2 b = w.mid.zw + o * f, z = float2(scene.get_width(), scene.get_height());
    if (b.x < w.area.x || b.x > w.area.y || b.y < 0.0 || b.y > z.y) { return float4(0); }
    float4 k = crisp(scene, b, z); if (c > 0.00002 && k.a > 0.0) { k.r = crisp(scene, w.mid.zw + o * f * (1.0 - c), z).r; k.b = crisp(scene, w.mid.zw + o * f * (1.0 + c), z).b; }
    if (w.area.w > 0.01) { float v = w.area.w; k = (k + crisp(scene, b + float2(v, v * 0.5), z) + crisp(scene, b + float2(-v * 0.5, v), z) + crisp(scene, b - float2(v, v * 0.5), z) + crisp(scene, b + float2(v * 0.5, -v), z)) * 0.2; }   // a hair softer, so the screen's own dots stand out less
    return float4(min(k.rgb, 1.0), min(k.a, 1.0));
}
static float box(float2 p, float2 b, float r) { float2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }


// a planet from a real map, with rings of drifting dust. Everything is worked out along your line of sight.
static float4 heaven(float3 ro, float3 rd, float3 C, float R, constant Eye& e, constant Quad& q, texture2d<float> map, texture2d<float> ring, texture2d<float> mem) {
    constexpr sampler z(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge, max_anisotropy(4));
    float style = q.extra.z, turn = q.extra.w; float3 L = normalize(float3(-0.72, 0.3, 0.62)); float pix = 2.0 * e.tanv.y / e.vp.w;
    // the planet leans, so work in its own frame
    float ct = cos(0.45), st = sin(0.45), cr = cos(0.3), sr = sin(0.3);
    float3 X = float3(cr, sr, 0.0), Y = float3(-sr * ct, cr * ct, st), Z = float3(sr * st, -cr * st, ct);
    float3 o0 = ro - C, o = float3(dot(o0, X), dot(o0, Y), dot(o0, Z)) / R, d = float3(dot(rd, X), dot(rd, Y), dot(rd, Z)), l = float3(dot(L, X), dot(L, Y), dot(L, Z));
    float squash = (style < 0.5) ? 1.08 : 1.0; float3 os = o * float3(1.0, squash, 1.0), ds = d * float3(1.0, squash, 1.0);
    float A = dot(ds, ds), b = dot(os, ds), k = dot(os, os) - 1.0, h = b * b - A * k; float miss = sqrt(max(0.0, dot(os, os) - b * b / A)), dist = length(o); float tb = h > 0.0 ? (-b - sqrt(h)) / A : 1e9;
    float4 ball = float4(0.0);
    float cover = smoothstep(pix * dist * 1.2, -pix * dist * 1.2, miss - 1.0);
    if (b < 0.0 && cover > 0.0) {
        float3 n = normalize(os + ds * (h > 0.0 ? tb : -b / A)); float2 u = float2((atan2(n.x, n.z) + turn) / 6.2831853, 0.5 - asin(clamp(n.y, -1.0, 1.0)) / 3.1415927);
        float face = max(0.06, -dot(n, normalize(ds))), lod = max(0.0, log2(float(map.get_width()) * pix * dist / 6.2831853 / sqrt(face)) - 0.4); float3 c;
        if (q.more.x > 0.5) {
            c = map.sample(z, u, level(lod)).rgb;
            if (style > 1.5) {   // hills catch the light
                float2 t1 = float2(exp2(lod) * 1.5 / float(map.get_width()), exp2(lod) * 1.5 / float(map.get_height())); float3 w = float3(0.3, 0.6, 0.1);
                float gx = dot(map.sample(z, u + float2(t1.x, 0.0), level(lod)).rgb - map.sample(z, u - float2(t1.x, 0.0), level(lod)).rgb, w), gy = dot(map.sample(z, u + float2(0.0, t1.y), level(lod)).rgb - map.sample(z, u - float2(0.0, t1.y), level(lod)).rgb, w);
                float3 ea = normalize(float3(n.z, 0.0, -n.x) + 1e-5), no = cross(n, ea); n = normalize(n - ea * gx * 1.5 + no * gy * 1.5);
            }
        } else { float y = n.y * 13.0 + 0.3 * sin(u.x * 18.0 + n.y * 7.0); c = mix(q.color.rgb, q.tint.rgb, 0.5 + 0.28 * sin(y) + 0.16 * sin(y * 2.7 + 1.3)); }
        float sun = dot(n, l), day = smoothstep(-0.06, 0.22, sun) * (0.25 + 0.75 * max(sun, 0.0)) * 1.28;
        if (q.more.y > 0.5 && l.y != 0.0) { float3 sp = n * float3(1.0, 1.0 / squash, 1.0); float ts = -sp.y / l.y; if (ts > 0.0) { float rr = length(sp.xz + l.xz * ts); if (rr > 1.24 && rr < 2.27) { day *= 1.0 - 0.8 * ring.sample(z, float2((rr - 1.24) / 1.03, 0.5), level(1.0)).a; } } }
        float limb = 1.0 - face; float3 air = (style < 0.5) ? float3(0.95, 0.82, 0.6) : (style < 1.5) ? float3(0.35, 0.6, 1.0) : float3(0.0);
        c = c * (day + 0.006) * (1.0 - 0.32 * limb * limb) + air * pow(limb, 3.5) * smoothstep(-0.15, 0.5, sun) * 0.42; ball = float4(c, 1.0) * cover;
    }
    if (style > 0.5 && style < 1.5 && b < 0.0) { float halo = exp(-max(0.0, miss - 1.0) * 34.0) * (1.0 - cover) * 0.5; float3 hn = normalize(os - ds * b / A); halo *= smoothstep(-0.2, 0.6, dot(hn, l)); ball.rgb += float3(0.3, 0.56, 1.0) * halo; ball.a = max(ball.a, halo * 0.5); }
    if (q.extra.x < 0.5) { return ball; }
    float tr = -o.y / d.y; if (tr <= 0.0) { return ball; }
    float3 g = o + d * tr; float rr = length(g.xz), f = (rr - 1.24) / 1.03, wide = pix * tr / max(0.02, abs(d.y)); if (f < -0.02 || f > 1.02) { return ball; }
    float4 rc = q.more.y > 0.5 ? ring.sample(z, float2(clamp(f, 0.001, 0.999), 0.5), level(max(0.0, log2(wide / 1.03 * float(ring.get_width())) - 0.5))) : float4(float3(0.85, 0.77, 0.63), (f > 0.66 && f < 0.71) ? 0.04 : 0.55 + 0.25 * sin(f * 90.0));
    rc.a *= smoothstep(-0.02, 0.01, f) * smoothstep(1.02, 0.99, f);
    // the dust: grains on their own orbits, quicker near the planet. They melt into the ring when too small to see.
    float phi = atan2(g.z, g.x), grain = 0.0, light = 0.0;
    for (int i = 0; i < 2; i++) {
        float size = (i == 0) ? 0.011 : 0.0042, row = floor(rr / size), rate = 0.16 * pow(max(rr, 1.0), -1.5), count = floor(6.2831853 * row); float col = (phi + turn * 0.0 + q.hitColor.w * rate) / 6.2831853 * count, id = floor(col);
        id -= count * floor(id / count); float r1 = hash2(float2(row, id)), r2 = hash2(float2(id + 7.0, row + 3.0)); float2 c2 = float2(fract(rr / size), fract(col)) - 0.5 - (float2(r1, r2) - 0.5) * 0.5;
        float show = 1.0 - smoothstep(0.25, 1.1, wide / size); grain += (r1 - 0.5) * 0.55 * show; light += exp(-dot(c2, c2) * 26.0) * step(0.55, r2) * show * (0.5 + r1);
    }
    float3 col3 = rc.rgb * (0.92 + grain) + rc.rgb * light * 0.55; rc.a = clamp(rc.a * (1.0 + grain * 0.5), 0.0, 1.0);
    // the planet's shadow across the ring
    float3 gs = g * float3(1.0, squash, 1.0); float bl = dot(gs, l); if (bl < 0.0) { float m2 = sqrt(max(0.0, dot(gs, gs) - bl * bl)); col3 *= mix(0.03, 1.0, smoothstep(0.97, 1.05, m2)); }
    float4 rg = float4(col3 * 1.05, 1.0) * rc.a; bool front = tr < tb || h <= 0.0;
    return front ? rg + ball * (1.0 - rg.a) : ball + rg * (1.0 - ball.a);
}

// Shrinks a picture or a page without the sparkle you get from skipping dots. Videos have no smaller copies, so more spots are read.
static float4 clear1(texture2d<float> t, float2 u, float crisp, bool light) {
    constexpr sampler m(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
    float2 dx = dfdx(u), dy = dfdy(u), z = float2(t.get_width(), t.get_height()); float4 c = float4(0.0);
    if (t.get_num_mip_levels() < 2) {
        float n = max(length(dx * z), length(dy * z)); if (n < 1.15) { return t.sample(m, u, level(0.0)); }
        int k = light ? 2 : n > 2.4 ? 4 : n > 1.6 ? 3 : 2; float g = mix(1.0, 0.7, crisp); for (int i = 0; i < k * k; i++) { float2 o = ((float2(float(i % k), float(i / k)) + 0.5) / float(k) - 0.5) * g; c += t.sample(m, u + dx * o.x + dy * o.y, level(0.0)); } return c / float(k * k);
    }
    if (light) { return t.sample(m, u, bias(mix(0.1, -0.8, crisp))); }
    float g = mix(1.0, 0.75, crisp); float2 a = dx * g, b = dy * g; float l = exp2(mix(0.1, -1.5, crisp));
    c = t.sample(m, u + a * 0.125 + b * 0.375, gradient2d(dx * l, dy * l)) + t.sample(m, u - a * 0.125 - b * 0.375, gradient2d(dx * l, dy * l)) + t.sample(m, u + a * 0.375 - b * 0.125, gradient2d(dx * l, dy * l)) + t.sample(m, u - a * 0.375 + b * 0.125, gradient2d(dx * l, dy * l));
    return c * 0.25;
}

// ---- a living sky: clouds that drift, sun, rain, snow and stars, worked out on the spot
static float vnoise(float2 p) { float2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash2(i), hash2(i + float2(1, 0)), f.x), mix(hash2(i + float2(0, 1)), hash2(i + 1.0), f.x), f.y); }
static float cloud(float2 p, int n) { float a = 0.5, s = 0.0; for (int i = 0; i < n; i++) { s += a * vnoise(p); p = float2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6) + 7.3; a *= 0.5; } return s; }
static float3 skyscape(float2 uv, float wide, float4 k, float day, float t, bool light) {   // k: cloud, rain, snow, storm
    float2 p = float2((uv.x - 0.5) * wide, uv.y); float dusk = 1.0 - abs(day * 2.0 - 1.0), gray = saturate(k.x * 0.75 + k.y * 0.35 + k.w * 0.3);
    float3 top = mix(float3(0.015, 0.03, 0.085), float3(0.10, 0.30, 0.66), day), low = mix(float3(0.07, 0.10, 0.20), float3(0.50, 0.71, 0.90), day);
    low = mix(low, float3(0.93, 0.53, 0.38), dusk * 0.8); top = mix(top, float3(0.20, 0.19, 0.42), dusk * 0.6);
    top = mix(top, float3(dot(top, float3(0.33))) * float3(0.66, 0.74, 0.86), gray); low = mix(low, float3(dot(low, float3(0.33))) * float3(0.74, 0.81, 0.90), gray);
    float3 c = mix(top, low, smoothstep(0.0, 1.05, uv.y)); float2 sun = float2(wide * (wide > 1.6 ? 0.07 : 0.27), 0.20); float ds = length(p - sun);
    if (day < 0.4 && k.x < 0.85) { float2 g = p * 34.0, id = floor(g); float h = hash2(id + 3.0); float2 o = fract(g) - 0.5 - (float2(hash2(id + 9.0), hash2(id + 17.0)) - 0.5) * 0.7; c += step(0.82, h) * exp(-dot(o, o) * 150.0) * (0.5 + 0.5 * sin(t * (0.6 + h) + h * 60.0)) * (1.0 - day * 2.5) * (1.0 - uv.y * 0.8); }
    float3 glow = mix(float3(0.62, 0.72, 0.95), mix(float3(1.0, 0.95, 0.82), float3(1.0, 0.72, 0.45), dusk), smoothstep(0.1, 0.4, day)); float clear = 1.0 - gray;
    c += glow * (exp(-ds * 3.2) * 0.34 + exp(-ds * 13.0) * 0.5) * clear * mix(0.5, 1.0, day); c = mix(c, glow * 1.08, smoothstep(0.066, 0.060, ds) * clear * mix(0.85, 1.0, day));
    if (k.x > 0.02) {
        int n = light ? 3 : 5; float2 q = float2(p.x * 1.5 - t * 0.012, uv.y * 2.3); float warp = cloud(q * 0.8 + 3.0, 2); q += warp * 0.55;
        float d = cloud(q * 1.5, n), lo = mix(0.64, 0.20, k.x), body = smoothstep(lo, lo + 0.34, d) * smoothstep(1.3, 0.35, uv.y * (1.2 - k.x * 0.5));
        float2 to = normalize(sun - p) * 0.11; float lit = saturate((d - cloud((q + to) * 1.5, n)) * 2.6 + 0.5); float3 shade = mix(float3(0.10, 0.13, 0.20), float3(0.44, 0.51, 0.62), day) * mix(1.0, 0.62, max(k.w, k.y * 0.6)), bright = mix(float3(0.30, 0.35, 0.47), float3(0.98, 0.98, 1.0), day) * mix(1.0, 0.66, gray);
        bright = mix(bright, float3(1.0, 0.72, 0.58), dusk * 0.55); c = mix(c, mix(shade, bright, lit), body * 0.94);
    }
    if (k.w > 0.5) { float b = fract(t * 0.13), f = step(0.93, hash2(float2(floor(t * 0.13), 5.0)) * 0.2 + b * 0.9) * exp(-fract(t * 3.0) * 5.0); c += f * 0.4 * exp(-length(p - float2(-wide * 0.2, 0.1)) * 1.6); }
    if (k.y > 0.02) { for (int i = 0; i < 2; i++) { float z = 1.0 + float(i) * 0.7; float2 g = float2((p.x + uv.y * 0.10) * 46.0 * z, uv.y * 3.4 * z - t * (4.2 + float(i))); float2 id = floor(float2(g.x, 0.0)); g.y += hash2(id + float(i) * 7.0) * 9.0; float2 cell = floor(g), f = fract(g); float h = hash2(cell + 31.0 * float(i)); c += step(1.0 - k.y * 0.55, h) * smoothstep(0.24, 0.0, abs(f.x - 0.5)) * smoothstep(0.0, 0.55, f.y) * smoothstep(1.0, 0.62, f.y) * 0.17 / z; } }
    if (k.z > 0.02) { for (int i = 0; i < 3; i++) { float z = 7.0 + float(i) * 5.0; float2 g = p * z + float2(sin(t * 0.5 + uv.y * 4.0 + float(i)) * 0.35, -t * (0.75 - 0.12 * float(i)) ), id = floor(g), f = fract(g) - 0.5; float h = hash2(id + float(i) * 13.0); float2 o = (float2(hash2(id + 5.0), hash2(id + 8.0)) - 0.5) * 0.6; c += step(1.0 - k.z * 0.6, h) * smoothstep(0.17, 0.04, length(f - o)) * (0.75 - 0.18 * float(i)); } }
    return saturate(c);
}
// glass handwriting. The picture holds, for two layers of stroke, how near each spot is to the line and how far along the pen was there
static float pen(texture2d<float> t, float2 u, float at) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float4 k = t.sample(s, u); return max(k.r * smoothstep(at + 0.0015, at - 0.0015, k.g), k.b * smoothstep(at + 0.0015, at - 0.0015, k.a));
}
// how soft a copy to read, so the spots touch each other and no edge shows up twice
static float taps0(float wide, float across) { return max(0.0, log2(max(1.0, wide * 0.026 * across * 0.62))); }

// kinds: 0 glass, 1 media, 2 shadow, 3 pointer, 4 plain picture, 5 planet, 6 corner arc, 7 zoomed camera, 8 a portal
static float4 quadC(VOut in, constant Eye& e, constant Quad& q, texture2d<float> room, texture2d<float> blur, texture2d<float> photo, texture2d<float> ui, texture2d<float> mem, texture2d<float> planet, texture2d<float> ring, texture2d<float> sky, texture2d<float, access::read> real) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    constexpr sampler m(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
    float2 size = q.size.xy, p = (in.uv - 0.5) * size; int kind = int(q.size.w + 0.5); float fade = q.look.x;
    if (kind == 2) {
        float mar = q.hover.x > 0.0 ? q.hover.x : 0.3, d = box(p, (size - mar) * 0.5, 0.05); float k = 1.0 - smoothstep(-0.02, 0.14, d);
        float a = k * k * 0.095 * q.extra.x * fade; float3 g = float3(0.0);
        if (q.bend.z > 0.01) {   // the screen lights the air around it. Six soft colors that melt into each other, so nothing streaks
            float2 sc = size - mar; float3 k[6] = { in.g0, in.g1, in.g2, in.g3, in.g4, in.g5 }; float sum = 0.0;
            for (int i = 0; i < 6; i++) { float2 o = (p - float2((float(i % 3) - 1.0) * 0.36, (float(i / 3) - 0.5) * 0.5) * sc) / sc.x; float w1 = exp(-dot(o, o) * 7.0) + 1e-4; g += k[i] * w1; sum += w1; }
            float l = 1.0 - smoothstep(-0.05, mar * 0.48, d); g *= l * l * q.bend.z * fade / sum; g = max(g + (hash2(in.pos.xy) - 0.5) / 255.0 * step(0.002, l), 0.0);
        }
        return float4(g, a);
    }
    if (kind == 10) {   // the picture mirrored in water, or in a dark polished floor
        bool lake = q.look.z > 0.5; float far = 1.0 - in.uv.y; float3 c = float3(0.0); float2 t = in.uv - 0.5; if (lake) { t.x += (sin(far * 46.0 + q.extra.w * 1.5) + 0.6 * sin(far * 83.0 - q.extra.w * 2.1)) * 0.0045 * (0.3 + far); }
        float sa = size.x / size.y, ca = q.uv.w; if (ca > sa) { t.y *= ca / sa; } else { t.x *= sa / ca; }
        float blurY = (lake ? 0.012 : 0.03) + far * (lake ? 0.05 : 0.16), blurX = blurY * (lake ? 0.15 : 0.5);
        for (int i = 0; i < 15; i++) { float2 o = float2((float(i % 3) - 1.0) * blurX, (float(i / 3) - 2.0) * 0.5 * blurY), su = t + o; float in1 = step(abs(su.x), 0.5) * step(abs(su.y), 0.5); su += 0.5; if (q.bend.y > 1.5) { su.y = (su.y + e.who.x) * 0.5; } else if (q.bend.y > 0.5) { su.x = (su.x + e.who.x) * 0.5; } c += ui.sample(s, su, level(1.0)).rgb * in1; }
        return float4(c / 15.0 * exp(-far * (lake ? 2.2 : 3.4)) * (lake ? 0.42 : 0.2) * fade, 0.0);
    }
    if (kind == 9) {   // a glowing ball
        float2 v = (in.uv - 0.5) * 2.0; float r = length(v), R0 = 0.5, pix = fwidth(r), hot = q.color.w; float3 col = q.color.rgb;
        float body = 1.0 - smoothstep(R0 - pix, R0 + pix, r); float2 nv = v / R0; float nz = sqrt(max(0.0, 1.0 - dot(nv, nv))); float3 n = float3(nv.x, -nv.y, nz);
        float rimL = pow(1.0 - nz, 2.2), key = max(dot(n, normalize(float3(-0.45, 0.7, 0.55))), 0.0), spec = pow(key, 42.0), core = pow(nz, 3.0);
        float swirl = 0.5 + 0.5 * sin(n.x * 5.0 + sin(n.y * 6.0 + q.extra.w * 1.3) * 1.4 + q.extra.w); float3 c = col * (0.22 + 0.5 * core * (0.7 + 0.5 * swirl) + 0.9 * rimL) + spec * 0.9 + hot * 0.35;
        float halo = exp(-max(0.0, r - R0) * 7.5) * (1.0 - body) * (0.5 + 0.5 * hot) * (1.0 - smoothstep(0.8, 1.0, r));
        float a = body * 0.94; return float4(c * body + col * halo * 0.8, a + halo * 0.12) * fade;
    }
    if (kind == 3) {
        float r = length(in.uv - 0.5) * 2.0, press = q.color.w, k = mix(0.46, 0.3, press), a = 0; float3 col = q.color.rgb; int st = int(q.extra.z + 0.5);
        if (st == 1) { a = smoothstep(0.1, 0.04, abs(r - k)); a = max(a, press * (1.0 - smoothstep(k - 0.07, k, r))); }
        else if (st == 2) { float2 c = abs(in.uv - 0.5) * 2.0; float l = mix(0.5, 0.32, press); a = (c.x < 0.05 && c.y < l) || (c.y < 0.05 && c.x < l) ? 1.0 : 0.0; }
        else if (st == 3) { a = pow(saturate(1.0 - r), 1.6) + (1.0 - smoothstep(0.1, 0.16, r)); a = min(a, 1.0); }
        else { a = 1.0 - smoothstep(k - 0.07, k, r); }
        float o = (1.0 - smoothstep(k, k + 0.34, r)) * 0.4 * (st == 3 ? 0.0 : 1.0); float t = max(a, o) * fade;
        return float4(col * a * fade, t);
    }
    if (kind == 4) { float4 t = ui.sample(m, in.uv) * fade; if (q.extra.y > 0.5) { t *= 1.0 - smoothstep(q.extra.z - 0.22, q.extra.z, in.uv.x); } return t; }
    if (kind == 12) {   // a small living ball of light. Slow color drifts through it, and it swells with your voice
        float2 u = (in.uv - 0.5) * 3.0; float t = q.extra.w, v = q.extra.y, r = length(u), a = atan2(u.y, u.x);
        float R = 0.62 * (1.0 + 0.045 * sin(t * 1.35) + 0.2 * v) * (1.0 + (0.012 + 0.05 * v) * sin(3.0 * a + t * 1.9) + (0.008 + 0.035 * v) * sin(5.0 * a - t * 2.6));
        float2 w = u / R; float z = sqrt(max(0.0, 1.0 - min(1.0, dot(w, w)))); float2 f = w * (1.35 - 0.45 * z); float k = t * (0.35 + 0.5 * v);
        for (int i = 0; i < 4; i++) { float g = float(i); f += 0.42 * sin(f.yx * (1.5 + g * 0.55) + k * (1.0 + g * 0.3) + float2(g * 1.7, g * 2.3)); }
        float3 c1 = mix(float3(0.28, 0.55, 1.0), float3(0.78, 0.36, 1.0), 0.5 + 0.5 * sin(f.x * 1.6)), c2 = mix(float3(1.0, 0.42, 0.62), float3(0.36, 0.95, 0.92), 0.5 + 0.5 * sin(f.y * 1.5 + 1.2)); float3 c = mix(c1, c2, 0.5 + 0.5 * sin(f.x + f.y * 1.3 + k)); c = mix(c, q.color.rgb, 0.12);
        float in1 = smoothstep(1.02, 0.96, r / R), heart = exp(-dot(w, w) * 2.6) * (0.55 + 0.5 * v), rim = pow(1.0 - z, 3.0); c = c * (0.62 + 0.5 * z) + heart + rim * 0.35 * c + 0.5 * pow(saturate(dot(float3(w * float2(1, 1), z), normalize(float3(-0.45, -0.6, 0.66)))), 40.0);
        float halo = exp(-max(0.0, r - R) * 5.2) * (1.0 - in1) * (0.34 + 0.4 * v) * smoothstep(1.5, 1.05, r); return float4((saturate(c) * in1 * 0.96 + mix(c1, c2, 0.4) * halo) * fade, (in1 * 0.9 + halo * 0.12) * fade);
    }
    if (kind == 13) {   // a bulb with no lamp: a soft bright heart and its own haze
        float r = length(in.uv - 0.5) * 2.6, core = smoothstep(0.52, 0.36, r), haze = exp(-r * r * 3.4) * smoothstep(1.3, 0.8, r); float3 c = mix(q.color.rgb, float3(1.0), core * 0.72); float a = core * 0.95; return float4((c * a + q.color.rgb * haze * 0.55 * (1.0 - a)) * fade, a * fade);
    }
    if (kind == 6) {
        float2 c = p - float2(-size.x * 0.5, size.y * 0.5); float d = abs(length(c) - size.x * 0.86);
        float a = (1.0 - smoothstep(0.0012, 0.0024, d)) * fade * 0.9; return float4(float3(a), a);
    }
    if (kind == 11) {
        float at = q.extra.y; float2 px = 1.5 / float2(ui.get_width(), ui.get_height()); float v = pen(ui, in.uv, at); if (v < 0.3) { discard_fragment(); }
        float2 g = float2(pen(ui, in.uv + float2(px.x, 0), at) - pen(ui, in.uv - float2(px.x, 0), at), pen(ui, in.uv + float2(0, px.y), at) - pen(ui, in.uv - float2(0, px.y), at));
        float d = clamp((1.0 - v) * 2.0, 0.0, 1.0), a1 = saturate((v - 0.5) / max(1e-4, fwidth(v)) + 0.5); float2 dir = -g / max(length(g), 1e-5); float3 n = float3(dir * d, sqrt(max(0.0, 1.0 - d * d)));
        float per = size.x / max(1e-6, fwidth(in.uv.x) * size.x) * 0.02; float2 bent = camUV(in.pos.xy - n.xy * n.xy * sign(n.xy) * per * 1.4, e); float3 c = tone(room.sample(s, bent, level(2.0)).rgb, e) * mix(0.55, 1.0, e.misc.w);
        float fr = pow(1.0 - n.z, 2.5); float3 hue = 0.5 + 0.5 * cos(6.2832 * (n.x * 0.5 + n.y * 0.35 + in.uv.x * 0.6 + float3(0.0, 0.33, 0.67)));
        float key = pow(max(dot(n, normalize(float3(-0.45, -0.72, 0.53))), 0.0), 26.0), low = pow(max(dot(n, normalize(float3(0.5, 0.75, 0.42))), 0.0), 10.0) * 0.5, tip = exp(-abs(in.uv.x - q.extra.z) * 30.0) * q.hover.x;
        c = c * 1.1 + 0.16 + fr * (0.6 + 0.45 * hue) + key + low * hue + tip * 0.3; return float4(saturate(c) * a1 * fade, a1 * fade);
    }
    float aa;
    float3 ro = q.eye.xyz, at = float3(p.x, -p.y, 0.0), rd = normalize(at - ro);   // the look, measured from the window itself
    if (kind == 5) { return heaven(ro, rd, float3(0.0), q.more.w, e, q, planet, ring, mem) * fade; }
    float rad = min(q.size.z, min(size.x, size.y) * 0.5), d = box(p, size * 0.5, rad); aa = fwidth(d); float a = 1.0 - smoothstep(-2.0 * aa, 0.0, d); if (a < 0.003) { discard_fragment(); }
    // liquid glass: the edge is a curved lens, so it bends the room most right at the rim
    float lip = min(0.05, min(size.x, size.y) * 0.42), t0 = saturate(1.0 + d / lip);
    // the bend real glass has where its edge curves over (after the refraction in liquid-glass-studio, MIT, Charles Yin)
    float tilt = asin(min(0.995, t0 * t0)), bow = tan(tilt - asin(sin(tilt) / 1.5)) * 0.95 * q.hoverFix.x, per = aa > 0.0 ? 1.0 / aa : 400.0;
    float2 nn = float2(box(p + float2(0.0005, 0), size * 0.5, rad) - box(p - float2(0.0005, 0), size * 0.5, rad), box(p + float2(0, 0.0005), size * 0.5, rad) - box(p - float2(0, 0.0005), size * 0.5, rad));
    nn = nn / max(length(nn), 1e-5);
    float2 push = -nn * bow * lip * per * 1.7;
    float2 u = camUV(in.pos.xy + push, e), ur = camUV(in.pos.xy + push * 0.9, e), ub = camUV(in.pos.xy + push * 1.1, e); float wide = q.look.w * (1.0 - 0.5 * t0);
    // Clear glass: a true soft focus. Mixing a sharp picture with a blurry one is what makes glass look foggy
    constexpr sampler soft1(filter::linear, mip_filter::linear, address::clamp_to_edge); float lod = taps0(wide, float(room.get_width()));
    float3 g = float3(0.0); bool open1 = kind == 0 && q.more.z > 0.5; int taps = wide < 0.02 || open1 && q.uv.z < 0.001 ? 1 : e.see.w > 0.5 ? 7 : 14;
    for (int i = 0; i < taps; i++) { float t = float(i) * 2.39996, r = wide * 0.026 * sqrt((float(i) + 0.5) / float(taps)) * (taps > 1 ? 1.0 : 0.0); float2 o = float2(cos(t), sin(t) * 1.33) * r; g += float3(room.sample(soft1, ur + o, level(lod)).r, room.sample(soft1, u + o, level(lod)).g, room.sample(soft1, ub + o, level(lod)).b); }
    g /= float(taps); if (wide > 0.3) { g = mix(g, float3(blur.sample(s, ur).r, blur.sample(s, u).g, blur.sample(s, ub).b), smoothstep(0.3, 0.75, wide)); }
    float2 out2 = max(abs(u - 0.5) - 0.47, 0.0); float beyond = smoothstep(0.0, 0.03, max(out2.x, out2.y));
    if (beyond > 0.0 && e.depth.w > 0.5) { float4 old = remembered(in.pos.xy + push, e, mem); g = mix(g, mix(g * 0.5, old.rgb, old.a), beyond); }
    if (e.misc.y > 0.005) { float3 ph = float3(0); for (int i = 0; i < 5; i++) { float t = float(i) * 2.399; ph += around(in.pos.xy + float2(cos(t), sin(t)) * 26.0 * q.look.w, e, photo, 4.5 * q.look.w); } g = mix(g, ph * 0.2, e.misc.y * reach(in.pos.xy, e)); }
    g = tone(g, e) * e.misc.w * mix(1.0, e.lampInfo.z, 0.85); if (e.place.y > 0.003) { g = mix(g, venue(in.pos.xy + push, e, e.world.y > 8.0 ? float3(0.25) : float3(0.0), e.world.y > 8.0 ? float3(0.25) : float3(0.0), sky), e.place.y * reach(in.pos.xy, e)); }
    float l = dot(g, float3(0.3, 0.59, 0.11)); g = mix(float3(l), g, 0.82); float dark = min(0.96, q.tint.w + 0.26 * smoothstep(0.42, 0.85, l) * (1.0 - t0 * 0.6));
    g = mix(g, g * q.tint.rgb * 1.15, 0.6); g = g * (1.0 - dark) + q.tint.rgb * 0.018; g += (0.5 - in.uv.y) * 0.06 + 0.012;
    if (open1) {   // the weather, through the window or on one card of it
        if (q.uv.z < 0.001) { g = skyscape(in.uv, size.x / size.y, q.color, q.more.w, q.extra.w, e.see.w > 0.5); }
        else { float2 o = p - q.uv.xy, h = q.uv.zw * 0.5; float sd = box(o, h, 0.029); if (sd < aa * 2.0) { g = mix(g, skyscape(o / q.uv.zw + 0.5, q.uv.z / q.uv.w, q.color, q.more.w, q.extra.w, e.see.w > 0.5), 1.0 - smoothstep(-aa, aa, sd)); } }
    }
    g *= 1.0 + 0.55 * smoothstep(0.35, 1.0, t0) * q.hoverFix.x;   // the lip gathers light
    // the color and strength of the light in your room, so a window belongs to it
    float3 amb = (blur.sample(s, float2(0.25, 0.3)).rgb + blur.sample(s, float2(0.75, 0.3)).rgb + blur.sample(s, float2(0.5, 0.6)).rgb + blur.sample(s, float2(0.5, 0.15)).rgb) * 0.25; float al = max(0.02, dot(amb, float3(0.3, 0.59, 0.11)));
    float3 room1 = kind < 2 && q.eye.x > 0.5 ? mix(float3(1.0), clamp(amb / al, 0.6, 1.5), 0.16) * mix(0.74, 1.0, smoothstep(0.03, 0.34, al)) : float3(1.0);
    float3 c = g;
    if (kind == 8) {   // a real opening: what you see through it depends on where you stand
        float3 w = at + rd * (0.045 / max(0.05, -rd.z)); float wd = box(float2(w.x, -w.y), size * 0.5 - 0.004, max(0.004, rad - 0.004));
        constexpr sampler z(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
        float2 su = float2(atan2(rd.x, -rd.z) / 6.2831853 + 0.5, 0.5 - asin(clamp(rd.y, -1.0, 1.0)) / 3.1415927);
        float3 space = q.more.z > 0.5 ? sky.sample(z, su, level(0.0)).rgb : float3(0.004, 0.005, 0.01); space = pow(space, float3(1.15)) * 1.1;
        float pix = 2.0 * e.tanv.y / e.vp.w;
        float4 pl = heaven(ro, rd, float3(0.34, 0.02, -2.6), 0.78, e, q, planet, ring, mem); space = space * (1.0 - pl.a) + pl.rgb;
        // dust close to the opening, drifting, so it moves against the stars when you lean
        for (int i = 0; i < 4; i++) {
            float far = 0.25 + float(i) * 0.4; float3 h = ro + rd * ((-far - ro.z) / min(rd.z, -0.05)); float2 g = h.xy / (0.09 + 0.05 * float(i)) + float2(q.extra.w * 0.012 * (1.0 + float(i)), q.extra.w * 0.005); float2 id = floor(g), f2 = fract(g) - 0.5;
            float r1 = hash2(id + float(i) * 17.3), r2 = hash2(id + 41.7 + float(i)); float2 o = (float2(r1, r2) - 0.5) * 0.7; float sz = mix(0.006, 0.02, r2);
            float soft = pix * (far + 0.5) / (0.09 + 0.05 * float(i)); float m1 = exp(-pow(length(f2 - o) / (sz + soft), 2.0)) * step(0.62, r1); space += float3(1.0, 0.93, 0.82) * m1 * 0.38 * (0.6 + 0.4 * sin(q.extra.w * 0.7 + r2 * 40.0));
        }
        // the thickness of the wall it's cut into
        float side = smoothstep(-pix, pix, wd); float lit = 0.10 + 0.22 * saturate(dot(normalize(float2(w.x, w.y) + 1e-5), float2(0.45, -0.9)) * 0.5 + 0.5);
        c = mix(space, float3(lit) * float3(0.95, 0.97, 1.0), side);
    } else if (kind == 7) {
        float2 z = q.uv.xy + (in.uv.x - 0.5) * q.hover.xy + (in.uv.y - 0.5) * q.hover.zw, px = 1.0 / float2(room.get_width(), room.get_height());
        float3 v = room.sample(s, z).rgb, b = (room.sample(s, z + px * float2(1.5, 0.0)).rgb + room.sample(s, z - px * float2(1.5, 0.0)).rgb + room.sample(s, z + px * float2(0.0, 1.5)).rgb + room.sample(s, z - px * float2(0.0, 1.5)).rgb) * 0.25;
        v = clamp(v + clamp((v - b) * 0.9, -0.1, 0.1), 0.0, 1.0); float2 o = max(abs(z - 0.5) - 0.47, 0.0);
        c = mix(tone(v, e), c, smoothstep(0.0, 0.03, max(o.x, o.y)));
    } else if (kind == 1) {
        float2 t = in.uv - 0.5; float sa = size.x / size.y, ca = q.uv.w; if (ca > sa) { t.y *= ca / sa; } else { t.x *= sa / ca; }
        if (q.look.z > 0.5) { c = float3(0.01); if (abs(t.x) <= 0.5 && abs(t.y) <= 0.5) { float z = q.uv.x; float2 pan = clamp(q.uv.yz, 0.5 / z, 1.0 - 0.5 / z), su = t / z + pan; if (q.more.z != 0.0) { su.y += q.more.z; su.y = su.y > 1.0 ? 2.0 - su.y : abs(su.y); } if (q.bend.y > 1.5) { su.y = (clamp(su.y, 0.002, 0.998) + e.who.x) * 0.5; } else if (q.bend.y > 0.5) { su.x = (clamp(su.x, 0.002, 0.998) + e.who.x) * 0.5; } c = clear1(ui, su, e.see.z, e.see.w > 0.5).rgb * mix(room1, float3(1.0), 0.35); } }
    } else if (q.look.z > 0.5) {
        if (q.extra.y > 0.01) { float hd = box(p - q.hover.xy, q.hover.zw * 0.5, min(q.hover.z, q.hover.w) * 0.42); c += (1.0 - smoothstep(-0.002, 0.001, hd)) * 0.13 * q.extra.y; }
        // the button you just pressed: it lights, and fades on its own
        if (q.hoverFix.z > 0.01) { float pd = box(p - q.hit.xy, q.hit.zw * 0.5, min(q.hit.z, q.hit.w) * 0.34); c += ((1.0 - smoothstep(-0.0015, 0.0005, pd)) * 0.2 + exp(-max(pd, 0.0) * 130.0) * 0.06) * q.hoverFix.z * q.hitColor.rgb; }
        // your hand shows through the window when it's in front of it
        if (q.hoverFix.w > 0.01 && e.depth.x > 0.5) {
            float2 hu = camUV(in.pos.xy, e), st = 1.6 / float2(real.get_width(), real.get_height()); float near = 0.0;
            for (int i = 0; i < 5; i++) { float2 o = i == 0 ? float2(0.0) : float2(i < 3 ? st.x : -st.x, i % 2 == 0 ? st.y : -st.y); near += 1.0 - smoothstep(in.z - 0.16, in.z - 0.03, deep(hu + o, real)); }
            float2 in1 = step(float2(0.0), hu) * step(hu, float2(1.0)); c = mix(c, tone(room.sample(s, hu).rgb, e) * 0.92, near * 0.2 * q.hoverFix.w * in1.x * in1.y);
        }
        float2 tu = in.uv;
        if (q.hoverFix.z > 0.01) { float pd = box(p - q.hit.xy, q.hit.zw * 0.5, min(q.hit.z, q.hit.w) * 0.34); if (pd < 0.001) { tu = ((p - q.hit.xy) * (1.0 + 0.07 * q.hoverFix.z) + q.hit.xy) / size + 0.5; } }   // what you press gives a little
        float4 t = clear1(ui, tu, e.see.z, e.see.w > 0.5) * (1.0 - q.more.y); c = c * (1.0 - t.a) + t.rgb * room1;
    }
    float2 up = nn, ld = normalize(float2(-0.5, -1.0)); float rim = smoothstep(-0.0019, -0.0005, d + aa * 1.6); float sp = pow(max(dot(up, ld), 0.0), 2.0) + 0.55 * pow(max(dot(up, -ld), 0.0), 3.0);
    float glow = smoothstep(-0.011, 0.0, d) * (1.0 - rim);
    float3 hue1 = float3(1.0); if (kind < 2 && q.more.x == 0.0 && q.eye.w > 0.01) { float w1 = saturate(in.uv.x * 0.7 + in.uv.y * 0.5); hue1 = mix(float3(0.42, 0.62, 1.0), float3(0.86, 0.50, 1.0), w1); c += hue1 * (exp(d * 95.0) * 0.55 + exp(d * 22.0) * 0.16) * q.eye.w; }
    c += hue1 * mix(float3(1.0), clamp(amb / al, 0.6, 1.5), 0.4) * (rim * (0.2 + 0.72 * sp) * 0.72 + glow * (0.012 + 0.13 * sp)) * (kind == 8 ? 0.9 : q.extra.x) + q.look.y * 0.02;
    return float4(c * a * fade, a * fade);
}

// how much of this spot is in front of the real thing there, from the depth sensor
static float inFront(VOut in, constant Eye& e, texture2d<float, access::read> real) {
    float2 u = camUV(in.pos.xy, e); if (any(u < 0.0) || any(u > 1.0)) { return 1.0; }
    float2 s = float2(real.get_width(), real.get_height()), p = u * s - 0.5, f = fract(p); int2 b = int2(floor(p)), m = int2(s) - 1; float v[4];
    for (int i = 0; i < 4; i++) { float d = real.read(uint2(clamp(b + int2(i & 1, i >> 1), int2(0), m))).r; v[i] = (d < e.depth.y) ? 1.0 : smoothstep(-e.depth.z - 0.06, -e.depth.z + 0.02, d - in.z); }
    return mix(mix(v[0], v[1], f.x), mix(v[2], v[3], f.x), f.y);
}
fragment float4 quadF(VOut in [[stage_in]], constant Eye& e [[buffer(0)]], constant Quad& q [[buffer(1)]], texture2d<float> room [[texture(0)]], texture2d<float> blur [[texture(1)]], texture2d<float> photo [[texture(2)]], texture2d<float> ui [[texture(3)]], texture2d<float, access::read> real [[texture(4)]], texture2d<float> mem [[texture(5)]], texture2d<float> planet [[texture(6)]], texture2d<float> ring [[texture(7)]], texture2d<float> sky [[texture(8)]]) {
    float4 c = quadC(in, e, q, room, blur, photo, ui, mem, planet, ring, sky, real);
    if (e.depth.x > 0.5 && q.hoverFix.y > 0.5) { c *= inFront(in, e, real); }
    return c;
}

// a 3D print file standing in the room
struct Mesh { float4x4 mvp; float4x4 turn; float4 color; float4 cut; };   // cut: height shown, layer height in the file, fade
struct MOut { float4 pos [[position]]; float3 n; float3 p; float z; };
vertex MOut meshV(uint i [[vertex_id]], const device float4* v [[buffer(0)]], constant Mesh& m [[buffer(1)]]) {
    MOut o; float3 p = v[i * 2].xyz; o.pos = m.mvp * float4(p, 1); o.n = (m.turn * float4(v[i * 2 + 1].xyz, 0)).xyz; o.p = p; o.z = o.pos.w; return o;
}
fragment float4 meshF(MOut in [[stage_in]], bool front [[front_facing]], constant Eye& e [[buffer(0)]], constant Mesh& m [[buffer(1)]], texture2d<float, access::read> real [[texture(4)]]) {
    if (in.p.y > m.cut.x) { discard_fragment(); }
    float3 n = normalize(front ? in.n : -in.n);
    float key = max(dot(n, normalize(float3(-0.5, 0.9, 0.55))), 0.0), fill = max(dot(n, normalize(float3(0.8, 0.1, 0.4))), 0.0);
    float3 c = m.color.rgb * (0.26 + 0.72 * key + 0.2 * fill); if (!front) { c = mix(c * 0.45, float3(0.9, 0.45, 0.2) * (0.3 + 0.5 * key), 0.5); }
    // fine lines where the printer's layers would be, only when you are close enough to see them
    float line = in.p.y / m.cut.y, w = fwidth(line); if (w < 0.5) { c *= 1.0 - 0.16 * smoothstep(0.5 - w, 0.5, abs(fract(line) - 0.5)) * (1.0 - w * 2.0); }
    float a = m.cut.z; if (e.depth.x > 0.5) { VOut v; v.pos = in.pos; v.uv = float2(0); v.z = in.z; a *= inFront(v, e, real); if (a < 0.01) { discard_fragment(); } }
    return float4(c * a, a);
}
