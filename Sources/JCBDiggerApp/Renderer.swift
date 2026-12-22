import Foundation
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
    var res = SIMD4<Float>(1024, 700, 0, 0)
}

struct CompositeUniforms {
    var flash = SIMD4<Float>(1, 0.92, 0.5, 0)
    var shake = SIMD4<Float>(0, 0, 1.18, 0.22) // xy: uv shake, z: bloom threshold, w: bloom strength
}

final class FrameData {
    var playfieldRGBA = [UInt8](repeating: 0, count: Mode2Framebuffer.width * Mode2Framebuffer.height * 4)
    var showPlayfield = false
    var ocean: OceanUniforms?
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
        world.removeAll(keepingCapacity: true)
        worldAdditive.removeAll(keepingCapacity: true)
        hud.removeAll(keepingCapacity: true)
        overlay.removeAll(keepingCapacity: true)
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
    float4 res;    // xy: viewport size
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

fragment float4 ocean_backdrop_frag(FSOut in [[stage_in]], constant OceanU& u [[buffer(0)]]) {
    float t = u.params.x;
    float2 worldPos = in.uv * u.res.xy + float2(u.params.y, -u.params.z);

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
    private let nearestSampler: MTLSamplerState
    private let linearSampler: MTLSamplerState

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
              let hs = spPSO(format: hdrFormat, additive: false),
              let ha = spPSO(format: hdrFormat, additive: true),
              let pf = fsPSO("bloom_prefilter_frag", format: hdrFormat),
              let dn = fsPSO("bloom_down_frag", format: hdrFormat),
              let up = fsPSO("bloom_up_frag", format: hdrFormat),
              let cp = fsPSO("composite_frag", format: outputFormat),
              let pl = fsPSO("playfield_frag", format: outputFormat),
              let os = spPSO(format: outputFormat, additive: false) else {
            return nil
        }

        self.oceanPSO = op
        self.hdrSpritePSO = hs
        self.hdrAdditivePSO = ha
        self.prefilterPSO = pf
        self.downPSO = dn
        self.upPSO = up
        self.compositePSO = cp
        self.playfieldPSO = pl
        self.outputSpritePSO = os

        let nDesc = MTLSamplerDescriptor()
        nDesc.minFilter = .nearest; nDesc.magFilter = .nearest
        nDesc.sAddressMode = .clampToEdge; nDesc.tAddressMode = .clampToEdge
        let lDesc = MTLSamplerDescriptor()
        lDesc.minFilter = .linear; lDesc.magFilter = .linear
        lDesc.sAddressMode = .clampToEdge; lDesc.tAddressMode = .clampToEdge
        self.nearestSampler = device.makeSamplerState(descriptor: nDesc)!
        self.linearSampler = device.makeSamplerState(descriptor: lDesc)!

        for _ in 0..<3 {
            guard let buf = device.makeBuffer(length: maxInstances * MemoryLayout<SpriteInstance>.stride, options: .storageModeShared) else { return nil }
            buffers.append(buf)
        }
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

        func encode(_ enc: MTLRenderCommandEncoder, pso: MTLRenderPipelineState, items: [SpriteInstance], xform: SIMD4<Float>, viewport: MTLViewport, sampler: MTLSamplerState) {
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
            enc.setFragmentTexture(atlas.texture, index: 0)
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
                encode(enc, pso: outputSpritePSO, items: frame.overlay, xform: frame.overlayXform, viewport: fullVP, sampler: linearSampler)
                enc.endEncoding()
            }
        }
    }
}
