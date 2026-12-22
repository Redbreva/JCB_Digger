import CoreGraphics
import Foundation
import JCBDiggerCore
import Metal
import simd

enum DisplayMode: Int, CaseIterable {
    case modern = 0
    case micro = 1

    var title: String {
        switch self {
        case .modern: return "HI-RES"
        case .micro: return "BBC"
        }
    }
}

struct OceanUniforms {
    var params = SIMD4<Float>(0, 0, 0, 0) // x: time, y: camX px, z: camY px, w: stage mood
    var res = SIMD4<Float>(1024, 700, 0, 0) // z: 1 when an island is on screen
}

struct CompositeUniforms {
    var flash = SIMD4<Float>(1, 0.92, 0.5, 0)
    var shake = SIMD4<Float>(0, 0, 1.18, 0.22) // xy: uv shake, z: bloom threshold, w: bloom strength
}

/// One layer of the title scene: a whole-picture artwork (or the sprite atlas when `art` is nil).
struct PictureLayer {
    var art: TitleArt?
    var additive = false
    var items: [SpriteInstance]
}

enum TitleArt: String, CaseIterable {
    case sky = "title_sky"
    case scene = "title_scene"
    case logo = "title_logo"

    var fileType: String { self == .sky ? "jpg" : "png" }
}

final class FrameData {
    /// Drawn under the overlay, clipped to the 4:3 picture, when there is no playfield.
    var titleLayers: [PictureLayer] = []
    var playfieldRGBA = [UInt8](repeating: 0, count: Mode2Framebuffer.width * Mode2Framebuffer.height * 4)
    var showPlayfield = false
    var ocean: OceanUniforms?
    /// Which map cells are sea; nil on screens without an island.
    var seaCells: [Bool]?
    /// Two bytes per map cell: how much gravel and how much pond is there (255 = all of it).
    var bedCells = [UInt8](repeating: 0, count: JCBDiggerGame.mapWidth * JCBDiggerGame.mapHeight * 2)
    var world: [SpriteInstance] = []
    var worldAdditive: [SpriteInstance] = []
    var hud: [SpriteInstance] = []
    var overlay: [SpriteInstance] = []
    var worldXform = SIMD4<Float>(0, 0, 1.0 / 1024.0, 1.0 / 700.0)
    var hudXform = SIMD4<Float>(0, 0, 1.0 / 1024.0, 1.0 / 768.0)
    var overlayXform = SIMD4<Float>(0, 0, 1.0 / 1024.0, 1.0 / 832.0)
    var picturePx = SIMD4<Float>(0, 0, 1024, 768)
    var playfieldPx = SIMD4<Float>(0, 0, 1024, 700)
    var composite = CompositeUniforms()

    func reset() {
        showPlayfield = false
        ocean = nil
        seaCells = nil
        world.removeAll(keepingCapacity: true)
        worldAdditive.removeAll(keepingCapacity: true)
        hud.removeAll(keepingCapacity: true)
        overlay.removeAll(keepingCapacity: true)
        titleLayers.removeAll(keepingCapacity: true)
        composite = CompositeUniforms()
    }
}

final class Renderer {
    static let metalSource = #"""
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

// ---------------------------------------------------------------- Sunlit Animated Coastal Ocean Shader

struct OceanU {
    float4 params; // x: time, y: camX, z: camY, w: stage mood
    float4 res;    // xy: viewport size, z: 1 when an island is on screen
};

float hash21(float2 p) {
    p = fract(p * float2(127.1, 311.7));
    p += dot(p, p + 34.5);
    return fract(p.x * p.y);
}

float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + float2(1, 0)), u.x),
               mix(hash21(i + float2(0, 1)), hash21(i + float2(1, 1)), u.x), u.y);
}

// ---------------------------------------------------------------- Island: breaking surf, thin sandy shore, textured grass

constexpr sampler coastSamp(filter::linear, address::clamp_to_edge);
constexpr sampler carpetSamp(filter::linear, mip_filter::linear, address::repeat);

constant float2 worldSize = float2(4096.0, 2800.0); // whole map in points, y down from its top edge
constant float coastRange = 160.0;

/// Points inland (+) or out to sea (-) from the natural waterline. Picture only: the rules use the tile map.
float coast_distance(texture2d<float> coast, float2 wp) {
    return coast.sample(coastSamp, wp / worldSize).r * coastRange;
}

/// Bubbly net of foam, 0...1, high on the strands.
float foam_lace(float2 p, float t) {
    float2 warp = float2(vnoise(p * 0.045 + t * 0.10), vnoise(p * 0.045 + 19.0 - t * 0.08)) * 2.2;
    float a = 1.0 - abs(vnoise(p * 0.095 + warp) * 2.0 - 1.0);
    float b = 1.0 - abs(vnoise(p * 0.21 - warp * 1.3 + 7.0) * 2.0 - 1.0);
    return clamp(a * 0.62 + b * 0.38, 0.0, 1.0);
}

/// Gravel (x) and pond (y): rough distance inside (+) or outside (-) the bed, from the live map cells.
/// Each cell is blurred into its neighbours, so beds join up, round off, and shrink away as they are cleared.
float2 bed_distance(constant uchar2* cells, float2 wp) {
    const float2 size = float2(204.8, 87.5);
    const float spread = 15.0;
    wp += (float2(vnoise(wp * 0.021 + 5.0), vnoise(wp * 0.024 + 71.0)) - 0.5) * float2(56.0, 40.0);
    wp += (float2(vnoise(wp * 0.07 + 31.0), vnoise(wp * 0.07 + 13.0)) - 0.5) * 11.0;
    float2 c0 = floor(wp / size);
    float2 f = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            float2 c = c0 + float2(i, j);
            if (c.x < 0.0 || c.y < 0.0 || c.x > 19.0 || c.y > 31.0) { continue; }
            float2 a = 1.0 / (1.0 + exp(-(wp - c * size) / spread)), b = 1.0 / (1.0 + exp(-(wp - (c + 1.0) * size) / spread));
            float2 w = a - b;
            f += float2(cells[int(c.y) * 20 + int(c.x)]) / 255.0 * w.x * w.y;
        }
    }
    f = clamp(f, 0.0005, 0.9995);
    return spread * log(f / (1.0 - f));
}

/// Rounded pebbles lit from the top left. Returns colour, and cover in w.
float4 pebbles(float2 wp, float size, float amount) {
    float2 g = wp / size, base = floor(g);
    float4 best = float4(0.0);
    float top = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            float2 c = base + float2(i, j);
            float r1 = hash21(c + size), r2 = hash21(c + 17.3 + size), r3 = hash21(c + 41.9 + size);
            if (r3 > amount) { continue; }
            float2 q = g - (c + 0.2 + 0.6 * float2(r1, r2));
            float ang = r3 * 37.0;
            q = float2(q.x * cos(ang) - q.y * sin(ang), q.x * sin(ang) + q.y * cos(ang)) * float2(1.0, 1.0 + 0.5 * r1);
            float rad = 0.28 + 0.24 * r2;
            float h = 1.0 - dot(q, q) / (rad * rad);
            if (h <= 0.0 || h * rad < top) { continue; }
            top = h * rad;
            float2 dir = (g - (c + 0.2 + 0.6 * float2(r1, r2))) / rad;
            float lit = 0.62 + 0.38 * sqrt(h) - 0.30 * dot(dir, float2(0.55, 0.80));
            float3 tone = mix(float3(0.23, 0.215, 0.20), float3(0.40, 0.33, 0.24), r1);
            best = float4(tone * (0.68 + 0.55 * r2) * lit, smoothstep(0.0, 0.22, h));
        }
    }
    return best;
}

float3 gravel_colour(float2 wp, float d) {
    float3 col = mix(float3(0.215, 0.150, 0.088), float3(0.335, 0.250, 0.155), vnoise(wp * 0.035) * 0.6 + vnoise(wp * 0.16) * 0.4);
    col *= 0.84 + 0.30 * hash21(floor(wp * 1.5));
    float thick = smoothstep(-6.0, 16.0, d);
    for (int k = 0; k < 2; k++) {
        float size = k == 0 ? 7.5 : 14.0;
        float amount = (k == 0 ? 0.85 : 0.60) * thick;
        col *= 1.0 - 0.45 * pebbles(wp - float2(1.0, 1.6), size, amount).w; // shadow
        float4 p = pebbles(wp, size, amount);
        col = mix(col, p.rgb, p.w);
    }
    return col;
}

float3 pond_colour(float2 wp, float d, float t) {
    float3 mud = float3(0.115, 0.078, 0.042) * (0.75 + 0.5 * vnoise(wp * 0.11));
    float depth = smoothstep(0.0, 30.0, d);
    float3 water = mix(float3(0.085, 0.150, 0.090), float3(0.012, 0.110, 0.125), depth);
    water *= 0.82 + 0.36 * vnoise(wp * 0.016 + 8.0);
    // Still water: slow soft sky reflections and small ripples
    float sky = vnoise(float2(wp.x * 0.010 + t * 0.05, wp.y * 0.034) + 1.4 * vnoise(wp * 0.02 - t * 0.04));
    water += float3(0.035, 0.100, 0.125) * smoothstep(0.25, 0.95, sky) * depth;
    // Short horizontal glints that drift and fade, rather than closed loops
    float glint = vnoise(float2(wp.x * 0.050 - t * 0.16, wp.y * 0.30)) * vnoise(float2(wp.x * 0.021 + t * 0.10, wp.y * 0.055 - t * 0.05) + 23.0);
    water += float3(0.10, 0.18, 0.19) * smoothstep(0.42, 0.72, glint) * depth;
    // An occasional ring spreads where something surfaces
    float2 cell = floor(wp / 150.0);
    float beat = t * 0.16 + hash21(cell + 3.1) * 9.0;
    float2 c = (cell + 0.3 + 0.4 * float2(hash21(cell + floor(beat)), hash21(cell + floor(beat) + 7.7))) * 150.0;
    float age = fract(beat), r = length((wp - c) * float2(1.0, 1.45));
    float ring = exp(-pow((r - age * 42.0) / 1.7, 2.0)) + 0.6 * exp(-pow((r - age * 42.0 + 8.0) / 1.5, 2.0));
    water += float3(0.16, 0.26, 0.27) * ring * (1.0 - age) * smoothstep(0.0, 0.08, age) * depth;
    // Thin bright line where water meets the bank
    water += float3(0.05, 0.065, 0.05) * exp(-pow((d - 2.5) / 1.3, 2.0));
    return mix(mud, water, smoothstep(-1.0, 1.6, d));
}

float3 grass_colour(texture2d<float> carpet, float2 wp) {
    // Two placings of the carpet, blended in patches, hide the repeat
    float3 a = carpet.sample(carpetSamp, wp / 512.0).rgb;
    float3 b = carpet.sample(carpetSamp, wp / 512.0 + float2(0.37, 0.61)).rgb;
    float3 g = mix(a, b, smoothstep(0.42, 0.58, vnoise(wp * 0.011 + 3.0)));
    float broad = vnoise(wp * 0.0052 + 11.0) * 0.65 + vnoise(wp * 0.017) * 0.35;
    g = mix(float3(0.090, 0.185, 0.050), g, 0.68); // calm the blades so the digger and Meanies stand out
    g *= mix(float3(0.76, 0.84, 0.86), float3(1.12, 1.06, 1.02), smoothstep(0.22, 0.78, broad));
    // Occasional daisies
    float2 cell = floor(wp / 74.0);
    float r = hash21(cell + 5.3);
    if (r > 0.80) {
        float2 c = (cell + 0.2 + 0.6 * float2(hash21(cell + 1.7), hash21(cell + 9.1))) * 74.0;
        float2 q = wp - c;
        float l = length(q);
        float petal = 3.1 + 0.9 * cos(atan2(q.y, q.x) * 7.0 + r * 40.0);
        g *= 1.0 - 0.35 * (1.0 - smoothstep(2.0, 6.0, length(q - float2(1.0, 1.8))));
        g = mix(g, float3(0.72, 0.72, 0.64), 1.0 - smoothstep(petal - 0.7, petal + 0.5, l));
        g = mix(g, float3(0.70, 0.40, 0.04), 1.0 - smoothstep(0.9, 1.7, l));
    }
    return g;
}

/// Grass with the gravel beds and ponds let into it; blades straggle over their edges.
float3 ground_colour(texture2d<float> carpet, constant uchar2* cells, float2 wp, float coast, float t) {
    float3 g = grass_colour(carpet, wp);
    float2 d = min(bed_distance(cells, wp), float2(coast - 27.0)); // always a strip of turf before the beach
    if (max(d.x, d.y) < -16.0) { return g; }
    float blade = min((dot(g, float3(0.3, 0.6, 0.1)) - 0.12) * 60.0, 7.0); // capped so daisies don't float on ponds
    float bed = max(d.x, d.y + 5.0);                               // ponds have a muddy rim
    float e = bed - blade;
    float3 col = d.x > d.y ? gravel_colour(wp, d.x) : pond_colour(wp, d.y, t);
    col *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 7.0, e));           // shade under the turf's lip
    return mix(g, col, smoothstep(-1.3, 1.3, e));
}

/// Lays the shore and island over the open-sea colour.
float3 island(float3 sea, float2 wp, float t, texture2d<float> coast, texture2d<float> carpet, constant uchar2* cells) {
    float d = coast_distance(coast, wp);
    if (d < -coastRange * 0.98) { return sea; }
    d += (vnoise(wp * 0.075) - 0.5) * 5.0;

    // Each wave runs a few points up the sand and drains back, out of step along the shore
    float swash = 0.5 + 0.5 * sin(t * 1.15 + vnoise(wp * 0.0065) * 11.0);
    float reach = mix(-5.0, 6.0, swash);
    float w = reach - d; // > 0: under water

    float3 col;
    float turf = 21.0 + (vnoise(wp * 0.031 + 40.0) - 0.5) * 13.0;
    if (w < 1.5) {
        float grain = hash21(floor(wp * 1.6)) * 0.5 + vnoise(wp * 0.5) * 0.5;
        float3 sand = float3(0.50, 0.355, 0.175) * (0.80 + 0.36 * grain) * (0.90 + 0.2 * vnoise(wp * 0.05));
        float wet = 1.0 - smoothstep(4.0, 12.0, d);
        sand *= mix(float3(1.0), float3(0.50, 0.47, 0.47), wet);
        // Thin film of foam left behind as the water drains
        float left = (1.0 - smoothstep(3.0, 7.0, d)) * (1.0 - swash) * smoothstep(0.62, 0.86, foam_lace(wp, 0.0));
        sand = mix(sand, float3(0.62, 0.66, 0.66), left * 0.7);
        col = sand;
        if (d > turf - 14.0) {
            float3 g = ground_colour(carpet, cells, wp, d, t);
            float blade = dot(g, float3(0.3, 0.6, 0.1));
            float e = d - turf + (blade - 0.12) * 46.0;
            col *= 1.0 - 0.42 * smoothstep(-8.0, 0.0, e);
            g *= mix(float3(1.20, 1.04, 0.90), float3(1.0), smoothstep(0.0, 26.0, d - turf)); // sun-dried fringe
            col = mix(col, g, smoothstep(-1.2, 1.4, e));
        }
    } else {
        col = sea;
    }

    if (w > -1.5) {
        float ww = max(w, 0.0);
        float3 water = mix(sea, sea * 0.55 + float3(0.045, 0.30, 0.31), exp(-ww / 46.0) * 0.85);
        water = mix(water, float3(0.27, 0.32, 0.22), exp(-ww / 9.0) * 0.72); // sand showing through

        float lace = foam_lace(wp, t);
        // Breakers rolling in: sharp front towards the beach, lacy wash trailing behind
        float along = vnoise(wp * 0.0085 + 60.0);
        float wave = d / 50.0 - t * 0.21 + along * 1.7;
        float q = fract(wave);
        float set = vnoise(wp * 0.012 + floor(wave) * 5.17);
        float near = 1.0 - smoothstep(34.0, 118.0, ww);
        float body = near * smoothstep(0.30, 0.60, set);
        float front = 1.0 - smoothstep(0.965, 1.0, q);
        float tail = smoothstep(0.50, 0.98, q) * front;
        water *= 1.0 - 0.20 * body * smoothstep(0.16, 0.0, q);           // shaded face ahead of the crest
        water += float3(0.02, 0.10, 0.10) * body * smoothstep(0.55, 0.95, q) * front;
        float amount = body * (0.62 * tail + 0.55 * smoothstep(0.86, 0.95, q) * front);
        // Broken water piling up at the edge
        amount = max(amount, 0.98 * exp(-ww / 6.5));
        amount = max(amount, 0.50 * exp(-ww / 24.0) * smoothstep(0.25, 0.7, along + 0.25 * swash));
        float foam = smoothstep(1.02 - amount, 1.30 - amount, lace);
        water = mix(water, float3(0.74, 0.80, 0.82) * (0.86 + 0.18 * lace), foam);
        col = mix(col, water, smoothstep(-1.5, 1.5, w));
    }
    return col;
}

fragment float4 ocean_backdrop_frag(FSOut in [[stage_in]], constant OceanU& u [[buffer(0)]], constant uchar2* cells [[buffer(1)]],
                                    texture2d<float> coast [[texture(0)]], texture2d<float> carpet [[texture(1)]]) {
    float t = u.params.x;
    float2 worldPos = in.uv * u.res.xy + float2(u.params.y, -u.params.z);
    float2 wp = worldPos + float2(0.0, worldSize.y - u.res.y);
    if (u.res.z > 0.5) {
        float inland = coast_distance(coast, wp);
        if (inland > 48.0) { return float4(ground_colour(carpet, cells, wp, inland, t), 1.0); }
    }

    // Rich sunlit coastal cerulean -> deep sapphire base with layered organic swells
    float3 deepCol = float3(0.015, 0.16, 0.44);
    float3 midCol = float3(0.03, 0.34, 0.66);
    float3 shallowCol = float3(0.06, 0.50, 0.78);

    float w1 = vnoise(worldPos * 0.010 + float2(t * 0.22, t * 0.09));
    float w2 = vnoise(worldPos * 0.021 - float2(t * 0.14, -t * 0.18));
    float w3 = vnoise(worldPos * 0.043 + float2(-t * 0.12, t * 0.24));
    float swell = w1 * 0.52 + w2 * 0.32 + w3 * 0.16;

    float3 col = mix(deepCol, midCol, smoothstep(0.22, 0.62, swell));
    col = mix(col, shallowCol, smoothstep(0.58, 0.90, swell));

    // Organic caustic web ridges (noise-warped so zero polka-dot grid!)
    float nWarp = vnoise(worldPos * 0.018 + float2(t * 0.15, -t * 0.11));
    float ridge1 = 1.0 - abs(vnoise(worldPos * 0.032 + float2(nWarp * 1.4 + t * 0.16, -t * 0.08)) * 2.0 - 1.0);
    float ridge2 = 1.0 - abs(vnoise(worldPos * 0.036 - float2(t * 0.10, nWarp * 1.3 + t * 0.14)) * 2.0 - 1.0);
    float caustic = pow(max(0.0, ridge1 * ridge2), 2.8);
    col += float3(0.22, 0.48, 0.62) * caustic * 0.55;

    // Gentle elongated wave crests catching sunlight
    float crest = smoothstep(0.76, 0.92, vnoise(float2(worldPos.x * 0.012 + t * 0.18, worldPos.y * 0.055 + w1 * 1.6)));
    col += float3(0.28, 0.46, 0.54) * crest * 0.22;

    // Subtle warm sunlit vignette top-left
    float sun = max(0.0, 1.0 - length(in.uv - float2(0.14, 0.10)) * 0.85);
    col += float3(0.03, 0.06, 0.07) * sun * 0.5;
    if (u.res.z > 0.5) { col = island(col, wp, t, coast, carpet, cells); }
    return float4(col, 1.0);
}

// ---------------------------------------------------------------- Authentic BBC MODE 2 Layer

fragment float4 playfield_frag(FSOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler samp [[sampler(0)]]) {
    return tex.sample(samp, in.uv);
}

// ---------------------------------------------------------------- Instanced Sprites

struct SpriteInst {
    float4 posSize;
    float4 uv;
    float4 color;
    float4 extra;
};

struct SpriteOut {
    float4 pos [[position]];
    float2 uv;
    float4 col;
};

vertex SpriteOut sprite_vert(uint vid [[vertex_id]], uint iid [[instance_id]],
                             const device SpriteInst* inst [[buffer(0)]],
                             constant float4& xform [[buffer(1)]]) {
    const float2 corner[6] = {
        {-0.5, -0.5}, {0.5, -0.5}, {0.5, 0.5},
        {-0.5, -0.5}, {0.5, 0.5}, {-0.5, 0.5}
    };
    const float2 tc[6] = {
        {0, 0}, {1, 0}, {1, 1},
        {0, 0}, {1, 1}, {0, 1}
    };
    SpriteInst s = inst[iid];
    float2 local = corner[vid] * s.posSize.zw;
    float ang = s.extra.x;
    float c = cos(ang), sn = sin(ang);
    float2 rot = float2(local.x * c - local.y * sn, local.x * sn + local.y * c);
    float2 p = s.posSize.xy + rot;
    float2 ndc = (p - xform.xy) * xform.zw * 2.0 - 1.0;

    SpriteOut o;
    o.pos = float4(ndc, 0, 1);
    o.uv = float2(mix(s.uv.x, s.uv.z, tc[vid].x), mix(s.uv.y, s.uv.w, tc[vid].y));
    o.col = s.color;
    return o;
}

fragment float4 sprite_frag(SpriteOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler samp [[sampler(0)]]) {
    return tex.sample(samp, in.uv) * in.col;
}


// ---------------------------------------------------------------- HDR 4-Level Bloom + ACES Composite

struct CompositeU {
    float4 flash;
    float4 shake; // xy uv shake, z bloom threshold, w bloom intensity
};

fragment float4 bloom_prefilter_frag(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]], sampler samp [[sampler(0)]], constant CompositeU& u [[buffer(0)]]) {
    float3 c = src.sample(samp, in.uv).rgb;
    float l = max(c.r, max(c.g, c.b));
    float thr = max(0.6, u.shake.z);
    float soft = clamp((l - thr + 0.35) / 0.7, 0.0, 1.0);
    float contrib = max(l - thr, soft * soft * 0.25) / max(l, 1e-4);
    return float4(c * contrib, 1.0);
}

fragment float4 bloom_down_frag(FSOut in [[stage_in]], texture2d<float> src [[texture(0)]], sampler samp [[sampler(0)]]) {
    float2 tx = 1.0 / float2(src.get_width(), src.get_height());
    float3 c = src.sample(samp, in.uv + tx * float2(-1, -1)).rgb * 0.25
             + src.sample(samp, in.uv + tx * float2( 1, -1)).rgb * 0.25
             + src.sample(samp, in.uv + tx * float2(-1,  1)).rgb * 0.25
             + src.sample(samp, in.uv + tx * float2( 1,  1)).rgb * 0.25;
    return float4(c, 1.0);
}

fragment float4 bloom_up_frag(FSOut in [[stage_in]], texture2d<float> base [[texture(0)]], texture2d<float> blur [[texture(1)]], sampler samp [[sampler(0)]]) {
    float2 tx = 1.0 / float2(blur.get_width(), blur.get_height());
    float3 b = blur.sample(samp, in.uv).rgb * 0.25
             + blur.sample(samp, in.uv + tx * float2(-1.2, 0)).rgb * 0.125
             + blur.sample(samp, in.uv + tx * float2( 1.2, 0)).rgb * 0.125
             + blur.sample(samp, in.uv + tx * float2(0, -1.2)).rgb * 0.125
             + blur.sample(samp, in.uv + tx * float2(0,  1.2)).rgb * 0.125
             + blur.sample(samp, in.uv + tx * float2(-1, -1)).rgb * 0.0625
             + blur.sample(samp, in.uv + tx * float2( 1, -1)).rgb * 0.0625
             + blur.sample(samp, in.uv + tx * float2(-1,  1)).rgb * 0.0625
             + blur.sample(samp, in.uv + tx * float2( 1,  1)).rgb * 0.0625;
    return float4(base.sample(samp, in.uv).rgb + b * 0.65, 1.0);
}

float3 aces_tonemap(float3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

fragment float4 composite_frag(FSOut in [[stage_in]],
                               texture2d<float> scene [[texture(0)]],
                               texture2d<float> bloom [[texture(1)]],
                               sampler samp [[sampler(0)]],
                               constant CompositeU& u [[buffer(0)]]) {
    float2 uv = clamp(in.uv + u.shake.xy, 0.0, 1.0);
    float3 hdr = scene.sample(samp, uv).rgb;
    float3 b = bloom.sample(samp, uv).rgb * u.shake.w;
    float3 col = hdr + b;
    col = mix(col, col + u.flash.rgb * u.flash.a, step(0.001, u.flash.a));
    return float4(aces_tonemap(col), 1.0);
}
"""#

    let device: MTLDevice
    let queue: MTLCommandQueue
    let atlas: Atlas
    let outputFormat: MTLPixelFormat = .bgra8Unorm_srgb
    let hdrFormat: MTLPixelFormat = .rgba16Float

    private let playfieldTex: MTLTexture
    private let oceanPSO: MTLRenderPipelineState
    private let hdrSpritePSO: MTLRenderPipelineState
    private let hdrAdditivePSO: MTLRenderPipelineState
    private let prefilterPSO: MTLRenderPipelineState
    private let downPSO: MTLRenderPipelineState
    private let upPSO: MTLRenderPipelineState
    private let compositePSO: MTLRenderPipelineState
    private let playfieldPSO: MTLRenderPipelineState
    private let outputSpritePSO: MTLRenderPipelineState
    private let outputAdditivePSO: MTLRenderPipelineState
    private let artSampler: MTLSamplerState
    private var titleArt: [TitleArt: MTLTexture] = [:]
    private let nearestSampler: MTLSamplerState
    private let linearSampler: MTLSamplerState

    private let grassCarpet: MTLTexture
    private var coasts: [[Bool]: (field: CoastlineField, texture: MTLTexture)] = [:]

    private var sceneTex: MTLTexture?
    private var bloomTex: [MTLTexture] = []
    private var sceneSize = (w: 0, h: 0)

    private let maxInstances = 24_000
    private var buffers: [MTLBuffer] = []
    private var bufferIdx = 0
    private let frameSemaphore = DispatchSemaphore(value: 3)

    init?(device: MTLDevice) {
        self.device = device
        guard let queue = device.makeCommandQueue(),
              let atlas = Atlas(device: device),
              let lib = try? device.makeLibrary(source: Self.metalSource, options: nil) else {
            return nil
        }
        self.queue = queue
        self.atlas = atlas

        let pDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm_srgb,
            width: Mode2Framebuffer.width,
            height: Mode2Framebuffer.height,
            mipmapped: false
        )
        pDesc.usage = [.shaderRead]
        guard let pTex = device.makeTexture(descriptor: pDesc) else { return nil }
        self.playfieldTex = pTex

        func fsPSO(_ frag: String, format: MTLPixelFormat) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: "fullscreenVertex")
            d.fragmentFunction = lib.makeFunction(name: frag)
            d.colorAttachments[0].pixelFormat = format
            return try? device.makeRenderPipelineState(descriptor: d)
        }

        func spPSO(format: MTLPixelFormat, additive: Bool) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: "sprite_vert")
            d.fragmentFunction = lib.makeFunction(name: "sprite_frag")
            let att = d.colorAttachments[0]!
            att.pixelFormat = format
            att.isBlendingEnabled = true
            att.rgbBlendOperation = .add
            att.alphaBlendOperation = .add
            att.sourceRGBBlendFactor = .one
            att.destinationRGBBlendFactor = additive ? .one : .oneMinusSourceAlpha
            att.sourceAlphaBlendFactor = .one
            att.destinationAlphaBlendFactor = additive ? .one : .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: d)
        }

        guard let op = fsPSO("ocean_backdrop_frag", format: hdrFormat),
              let carpet = Self.makeGrassCarpet(device: device, queue: queue),
              let hs = spPSO(format: hdrFormat, additive: false),
              let ha = spPSO(format: hdrFormat, additive: true),
              let pf = fsPSO("bloom_prefilter_frag", format: hdrFormat),
              let dn = fsPSO("bloom_down_frag", format: hdrFormat),
              let up = fsPSO("bloom_up_frag", format: hdrFormat),
              let cp = fsPSO("composite_frag", format: outputFormat),
              let pl = fsPSO("playfield_frag", format: outputFormat),
              let os = spPSO(format: outputFormat, additive: false),
              let oa = spPSO(format: outputFormat, additive: true) else {
            return nil
        }

        self.oceanPSO = op
        self.grassCarpet = carpet
        self.hdrSpritePSO = hs
        self.hdrAdditivePSO = ha
        self.prefilterPSO = pf
        self.downPSO = dn
        self.upPSO = up
        self.compositePSO = cp
        self.playfieldPSO = pl
        self.outputSpritePSO = os
        self.outputAdditivePSO = oa

        let nDesc = MTLSamplerDescriptor()
        nDesc.minFilter = .nearest; nDesc.magFilter = .nearest
        nDesc.sAddressMode = .clampToEdge; nDesc.tAddressMode = .clampToEdge
        let lDesc = MTLSamplerDescriptor()
        lDesc.minFilter = .linear; lDesc.magFilter = .linear
        lDesc.sAddressMode = .clampToEdge; lDesc.tAddressMode = .clampToEdge
        self.nearestSampler = device.makeSamplerState(descriptor: nDesc)!
        self.linearSampler = device.makeSamplerState(descriptor: lDesc)!
        lDesc.mipFilter = .linear
        self.artSampler = device.makeSamplerState(descriptor: lDesc)!

        for _ in 0..<3 {
            guard let buf = device.makeBuffer(length: maxInstances * MemoryLayout<SpriteInstance>.stride, options: .storageModeShared) else { return nil }
            buffers.append(buf)
        }

        // Trace both islands now so changing island never stutters
        for island in JCBDiggerAssets.islands { _ = coast(for: island.cells.map { $0 == 3 }) }
    }

    private static func makeGrassCarpet(device: MTLDevice, queue: MTLCommandQueue) -> MTLTexture? {
        let n = HiResArtwork.carpetSize
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: n, height: n, mipmapped: true)
        d.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: d), let cb = queue.makeCommandBuffer(), let blit = cb.makeBlitCommandEncoder() else { return nil }
        tex.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, withBytes: HiResArtwork.grassCarpet, bytesPerRow: n * 4)
        blit.generateMipmaps(for: tex)
        blit.endEncoding()
        cb.commit()
        return tex
    }

    /// The title artwork, loaded the first time it is needed.
    private func texture(for art: TitleArt) -> MTLTexture? {
        if let t = titleArt[art] { return t }
        let img = HiResSprites.loadSheet(art.rawValue, art.fileType)
        let w = img.width, h = img.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: w, height: h, mipmapped: true)
        d.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: d), let cb = queue.makeCommandBuffer(), let blit = cb.makeBlitCommandEncoder() else { return nil }
        tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: px, bytesPerRow: w * 4)
        blit.generateMipmaps(for: tex)
        blit.endEncoding()
        cb.commit()
        titleArt[art] = tex
        return tex
    }

    func coast(for sea: [Bool]) -> (field: CoastlineField, texture: MTLTexture)? {
        if let c = coasts[sea] { return c }
        let w = CoastlineField.width, h = CoastlineField.height
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r16Snorm, width: w, height: h, mipmapped: false)
        d.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: d) else { return nil }
        let field = CoastlineField(sea: sea)
        let texels = field.distance.map { Int16(($0 / CoastlineField.range * 32767).rounded()) }
        tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: texels, bytesPerRow: w * 2)
        coasts[sea] = (field, tex)
        return (field, tex)
    }

    private func ensureHDRTargets(width: Int, height: Int) {
        let w = max(64, width), h = max(64, height)
        if sceneSize.w == w && sceneSize.h == h && sceneTex != nil && bloomTex.count == 4 { return }
        sceneSize = (w, h)
        func mk(_ tw: Int, _ th: Int) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: hdrFormat, width: max(1, tw), height: max(1, th), mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            return device.makeTexture(descriptor: d)!
        }
        sceneTex = mk(w, h)
        bloomTex = [mk(w / 2, h / 2), mk(w / 4, h / 4), mk(w / 8, h / 8), mk(w / 16, h / 16)]
    }

    func render(frame: FrameData, to target: MTLTexture, commandBuffer cb: MTLCommandBuffer, useSemaphore: Bool = true) {
        if useSemaphore {
            frameSemaphore.wait()
            cb.addCompletedHandler { [weak self] _ in self?.frameSemaphore.signal() }
        }

        let buf = buffers[bufferIdx]
        bufferIdx = (bufferIdx + 1) % buffers.count
        let ptr = buf.contents().bindMemory(to: SpriteInstance.self, capacity: maxInstances)
        var cursor = 0

        func encode(_ enc: MTLRenderCommandEncoder, pso: MTLRenderPipelineState, items: [SpriteInstance], xform: SIMD4<Float>, viewport: MTLViewport, sampler: MTLSamplerState, texture: MTLTexture? = nil) {
            guard !items.isEmpty else { return }
            let count = min(items.count, maxInstances - cursor)
            guard count > 0 else { return }
            items.withUnsafeBufferPointer { src in
                ptr.advanced(by: cursor).update(from: src.baseAddress!, count: count)
            }
            var xf = xform
            enc.setViewport(viewport)
            enc.setRenderPipelineState(pso)
            enc.setVertexBuffer(buf, offset: cursor * MemoryLayout<SpriteInstance>.stride, index: 0)
            enc.setVertexBytes(&xf, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
            enc.setFragmentTexture(texture ?? atlas.texture, index: 0)
            enc.setFragmentSamplerState(sampler, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: count)
            cursor += count
        }

        let fullVP = MTLViewport(originX: 0, originY: 0, width: Double(target.width), height: Double(target.height), znear: 0, zfar: 1)
        let pfVP = MTLViewport(
            originX: Double(frame.playfieldPx.x),
            originY: Double(frame.playfieldPx.y),
            width: Double(max(1, frame.playfieldPx.z)),
            height: Double(max(1, frame.playfieldPx.w)),
            znear: 0, zfar: 1
        )

        if var oceanU = frame.ocean {
            let coastTex = frame.seaCells.flatMap { coast(for: $0)?.texture }
            oceanU.res.z = coastTex == nil ? 0 : 1
            // ---------------- 2027 Hi-Res HDR + Sunlit Ocean + 4-Level Bloom + ACES ----------------
            ensureHDRTargets(width: Int(pfVP.width.rounded()), height: Int(pfVP.height.rounded()))
            guard let scene = sceneTex, bloomTex.count == 4 else { return }
            let sceneVP = MTLViewport(originX: 0, originY: 0, width: Double(scene.width), height: Double(scene.height), znear: 0, zfar: 1)

            let sRP = MTLRenderPassDescriptor()
            sRP.colorAttachments[0].texture = scene
            sRP.colorAttachments[0].loadAction = .clear
            sRP.colorAttachments[0].storeAction = .store
            sRP.colorAttachments[0].clearColor = MTLClearColor(red: 0.015, green: 0.145, blue: 0.42, alpha: 1)
            if let enc = cb.makeRenderCommandEncoder(descriptor: sRP) {
                enc.setViewport(sceneVP)
                enc.setRenderPipelineState(oceanPSO)
                enc.setFragmentBytes(&oceanU, length: MemoryLayout<OceanUniforms>.stride, index: 0)
                enc.setFragmentBytes(frame.bedCells, length: frame.bedCells.count, index: 1)
                enc.setFragmentTexture(coastTex ?? grassCarpet, index: 0) // not sampled when there is no island
                enc.setFragmentTexture(grassCarpet, index: 1)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)


                encode(enc, pso: hdrSpritePSO, items: frame.world, xform: frame.worldXform, viewport: sceneVP, sampler: linearSampler)
                encode(enc, pso: hdrAdditivePSO, items: frame.worldAdditive, xform: frame.worldXform, viewport: sceneVP, sampler: linearSampler)
                enc.endEncoding()
            }

            func fsPass(src: MTLTexture, blur: MTLTexture? = nil, dst: MTLTexture, pso: MTLRenderPipelineState, uniforms: inout CompositeUniforms?) {
                let rp = MTLRenderPassDescriptor()
                rp.colorAttachments[0].texture = dst
                rp.colorAttachments[0].loadAction = .dontCare
                rp.colorAttachments[0].storeAction = .store
                guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
                enc.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(dst.width), height: Double(dst.height), znear: 0, zfar: 1))
                enc.setRenderPipelineState(pso)
                enc.setFragmentTexture(src, index: 0)
                if let b = blur { enc.setFragmentTexture(b, index: 1) }
                enc.setFragmentSamplerState(linearSampler, index: 0)
                if var u = uniforms { enc.setFragmentBytes(&u, length: MemoryLayout<CompositeUniforms>.stride, index: 0) }
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                enc.endEncoding()
            }

            var compOpt: CompositeUniforms? = frame.composite
            var noU: CompositeUniforms? = nil
            fsPass(src: scene, dst: bloomTex[0], pso: prefilterPSO, uniforms: &compOpt)
            fsPass(src: bloomTex[0], dst: bloomTex[1], pso: downPSO, uniforms: &noU)
            fsPass(src: bloomTex[1], dst: bloomTex[2], pso: downPSO, uniforms: &noU)
            fsPass(src: bloomTex[2], dst: bloomTex[3], pso: downPSO, uniforms: &noU)
            fsPass(src: bloomTex[2], blur: bloomTex[3], dst: bloomTex[2], pso: upPSO, uniforms: &noU)
            fsPass(src: bloomTex[1], blur: bloomTex[2], dst: bloomTex[1], pso: upPSO, uniforms: &noU)
            fsPass(src: bloomTex[0], blur: bloomTex[1], dst: bloomTex[0], pso: upPSO, uniforms: &noU)

            let outRP = MTLRenderPassDescriptor()
            outRP.colorAttachments[0].texture = target
            outRP.colorAttachments[0].loadAction = .clear
            outRP.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            outRP.colorAttachments[0].storeAction = .store
            if let enc = cb.makeRenderCommandEncoder(descriptor: outRP) {
                enc.setViewport(pfVP)
                enc.setRenderPipelineState(compositePSO)
                enc.setFragmentTexture(scene, index: 0)
                enc.setFragmentTexture(bloomTex[0], index: 1)
                enc.setFragmentSamplerState(linearSampler, index: 0)
                var comp = frame.composite
                enc.setFragmentBytes(&comp, length: MemoryLayout<CompositeUniforms>.stride, index: 0)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

                encode(enc, pso: outputSpritePSO, items: frame.overlay, xform: frame.overlayXform, viewport: fullVP, sampler: linearSampler)
                enc.endEncoding()
            }
        } else {
            // ---------------- Authentic 1984 BBC Micro MODE 2 ----------------
            if frame.showPlayfield {
                playfieldTex.replace(
                    region: MTLRegionMake2D(0, 0, Mode2Framebuffer.width, Mode2Framebuffer.height),
                    mipmapLevel: 0,
                    withBytes: frame.playfieldRGBA,
                    bytesPerRow: Mode2Framebuffer.width * 4
                )
            }
            let outRP = MTLRenderPassDescriptor()
            outRP.colorAttachments[0].texture = target
            outRP.colorAttachments[0].loadAction = .clear
            outRP.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            outRP.colorAttachments[0].storeAction = .store
            if let enc = cb.makeRenderCommandEncoder(descriptor: outRP) {
                if frame.showPlayfield {
                    enc.setViewport(pfVP)
                    enc.setRenderPipelineState(playfieldPSO)
                    enc.setFragmentTexture(playfieldTex, index: 0)
                    enc.setFragmentSamplerState(nearestSampler, index: 0)
                    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                }
                if !frame.titleLayers.isEmpty {
                    let x = max(0, min(target.width - 1, Int(frame.picturePx.x))), y = max(0, min(target.height - 1, Int(frame.picturePx.y)))
                    enc.setScissorRect(MTLScissorRect(x: x, y: y, width: max(1, min(target.width - x, Int(frame.picturePx.z))),
                                                      height: max(1, min(target.height - y, Int(frame.picturePx.w)))))
                    for layer in frame.titleLayers {
                        encode(enc, pso: layer.additive ? outputAdditivePSO : outputSpritePSO, items: layer.items, xform: frame.overlayXform,
                               viewport: fullVP, sampler: layer.art == nil ? linearSampler : artSampler, texture: layer.art.flatMap { texture(for: $0) })
                    }
                    enc.setScissorRect(MTLScissorRect(x: 0, y: 0, width: target.width, height: target.height))
                }
                encode(enc, pso: outputSpritePSO, items: frame.overlay, xform: frame.overlayXform, viewport: fullVP, sampler: linearSampler)
                enc.endEncoding()
            }
        }
    }
}
