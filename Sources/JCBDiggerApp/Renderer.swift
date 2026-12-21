import Foundation
import Metal
import simd

final class FrameData {
    var playfieldRGBA = [UInt8](repeating: 0, count: Mode2Framebuffer.width * Mode2Framebuffer.height * 4)
    var showPlayfield = false
    var overlay: [SpriteInstance] = []
    var overlayXform = SIMD4<Float>(0, 0, 1.0 / 1024.0, 1.0 / 832.0)
    var picturePx = SIMD4<Float>(0, 0, 1024, 768)
    var playfieldPx = SIMD4<Float>(0, 0, 1024, 700)

    func reset() {
        showPlayfield = false
        overlay.removeAll(keepingCapacity: true)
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

fragment float4 playfield_frag(FSOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler samp [[sampler(0)]]) {
    return tex.sample(samp, in.uv);
}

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
"""#

    let device: MTLDevice
    let queue: MTLCommandQueue
    let atlas: Atlas
    let outputFormat: MTLPixelFormat = .bgra8Unorm_srgb

    private let playfieldTex: MTLTexture
    private let playfieldPSO: MTLRenderPipelineState
    private let spritePSO: MTLRenderPipelineState
    private let nearestSampler: MTLSamplerState
    private let linearSampler: MTLSamplerState

    private let maxInstances = 16_000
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

        let pfDesc = MTLRenderPipelineDescriptor()
        pfDesc.vertexFunction = lib.makeFunction(name: "fullscreenVertex")
        pfDesc.fragmentFunction = lib.makeFunction(name: "playfield_frag")
        pfDesc.colorAttachments[0].pixelFormat = outputFormat

        let spDesc = MTLRenderPipelineDescriptor()
        spDesc.vertexFunction = lib.makeFunction(name: "sprite_vert")
        spDesc.fragmentFunction = lib.makeFunction(name: "sprite_frag")
        let att = spDesc.colorAttachments[0]!
        att.pixelFormat = outputFormat
        att.isBlendingEnabled = true
        att.rgbBlendOperation = .add
        att.alphaBlendOperation = .add
        att.sourceRGBBlendFactor = .one
        att.destinationRGBBlendFactor = .oneMinusSourceAlpha
        att.sourceAlphaBlendFactor = .one
        att.destinationAlphaBlendFactor = .oneMinusSourceAlpha

        guard let pfPSO = try? device.makeRenderPipelineState(descriptor: pfDesc),
              let spPSO = try? device.makeRenderPipelineState(descriptor: spDesc) else {
            return nil
        }
        self.playfieldPSO = pfPSO
        self.spritePSO = spPSO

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

    func render(frame: FrameData, to target: MTLTexture, commandBuffer cb: MTLCommandBuffer, useSemaphore: Bool = true) {
        if useSemaphore {
            frameSemaphore.wait()
            cb.addCompletedHandler { [weak self] _ in self?.frameSemaphore.signal() }
        }

        if frame.showPlayfield {
            playfieldTex.replace(
                region: MTLRegionMake2D(0, 0, Mode2Framebuffer.width, Mode2Framebuffer.height),
                mipmapLevel: 0,
                withBytes: frame.playfieldRGBA,
                bytesPerRow: Mode2Framebuffer.width * 4
            )
        }

        let buf = buffers[bufferIdx]
        bufferIdx = (bufferIdx + 1) % buffers.count
        let ptr = buf.contents().bindMemory(to: SpriteInstance.self, capacity: maxInstances)

        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        rp.colorAttachments[0].storeAction = .store

        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }

        if frame.showPlayfield {
            let vp = MTLViewport(
                originX: Double(frame.playfieldPx.x),
                originY: Double(frame.playfieldPx.y),
                width: Double(max(1, frame.playfieldPx.z)),
                height: Double(max(1, frame.playfieldPx.w)),
                znear: 0, zfar: 1
            )
            enc.setViewport(vp)
            enc.setRenderPipelineState(playfieldPSO)
            enc.setFragmentTexture(playfieldTex, index: 0)
            enc.setFragmentSamplerState(nearestSampler, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }

        if !frame.overlay.isEmpty {
            let count = min(frame.overlay.count, maxInstances)
            frame.overlay.withUnsafeBufferPointer { src in
                ptr.update(from: src.baseAddress!, count: count)
            }
            var xf = frame.overlayXform
            let fullVP = MTLViewport(originX: 0, originY: 0, width: Double(target.width), height: Double(target.height), znear: 0, zfar: 1)
            enc.setViewport(fullVP)
            enc.setRenderPipelineState(spritePSO)
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&xf, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
            enc.setFragmentTexture(atlas.texture, index: 0)
            enc.setFragmentSamplerState(linearSampler, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: count)
        }

        enc.endEncoding()
    }
}
