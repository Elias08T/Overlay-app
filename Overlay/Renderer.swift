import MetalKit
import MetalPerformanceShaders
import simd

struct EyeU { var vp = V4(0, 0, 1, 1), tanv = V4(1, 1, 1, 0), grade = V4(1, 0, 1, 0.5), cam = V4(0.5, 0.5, 0.5, 0.5), misc = V4(1, 0, 0, 0), pano = V4(6.28, 3.14, 1, 0), depth = V4(0, 0.85, 0.14, 0), mem = V4(0, 0, 0, 2.5), night = V4(0, 0, -1.4, 0), who = V4(0, 0, 0, 0), place = V4(0, 0, 0, -1), placeInfo = V4(2.6, 3, 0, 0), see = V4(1, 0.6, 0.5, 0), lens = V4(0, 0, 0, 0), lampInfo = V4(0, 0, 1, 0), lamp0 = V4(0, 0, 0, 0), lamp1 = V4(0, 0, 0, 0), lamp2 = V4(0, 0, 0, 0), lamp3 = V4(0, 0, 0, 0), glow0 = V4(0, 0, 0, 0), glow1 = V4(0, 0, 0, 0), glow2 = V4(0, 0, 0, 0), glow3 = V4(0, 0, 0, 0), world = V4(0, 9, 0, 0), head = matrix_identity_float4x4, turn = matrix_identity_float4x4 }
struct QuadU { var mvp = matrix_identity_float4x4, size = V4(1, 1, 0, 0), look = V4(1, 0, 0, 0.5), tint = V4(1, 1, 1, 0.5), hover = V4(0, 0, 0, 0), uv = V4(1, 0.5, 0.5, 1), extra = V4(1, 0, 0, 0), color = V4(1, 1, 1, 0), hoverFix = V4(0.6, 0, 0, 0), hit = V4(0, 0, 0, 0), hitColor = V4(1, 1, 1, 0), eye = V4(0, 0, 1, 0), more = V4(0, 0, 0, 0.1), bend = V4(0, 0, 0, 1) }
struct WarpU { var mid = V4(0, 0, 0, 0), lens = V4(0, 0, 0, 0), area = V4(0, 0, 0, 0) }
struct MemU { var unhead = matrix_identity_float4x4, cam = V4(0, 0, 0, 0), mem = V4(0, 0, 0, 2.5), more = V4(1, 0, 1, 0) }
struct MeshU { var mvp = matrix_identity_float4x4, turn = matrix_identity_float4x4, color = V4(1, 1, 1, 1), cut = V4(9, 0.0002, 1, 0) }
struct Standing { var solid: Solid, model: M4, turn: M4, color: V4, cut: V4 }
struct Quad { var u: QuadU; var model: M4; var tex: MTLTexture?, right: MTLTexture? = nil }

final class Renderer {
    let device: MTLDevice, queue: MTLCommandQueue
    private let rgb: MTLRenderPipelineState, back: MTLRenderPipelineState, quad: MTLRenderPipelineState, learn: MTLRenderPipelineState, mesh: MTLRenderPipelineState, warp: MTLRenderPipelineState, calm: MTLRenderPipelineState, flat: MTLDepthStencilState, deep: MTLDepthStencilState
    var standing: Standing?
    private var memory: MTLTexture?, memAt = V3(0, 0, 0), memFar: Float = 2.5, memNew = true, memTurn = 0
    private var cache: CVMetalTextureCache?
    private var room: MTLTexture?, small: MTLTexture?, blurred: MTLTexture?
    private let gauss: MPSImageGaussianBlur
    private let blank: MTLTexture, noDepth: MTLTexture
    private var real: MTLTexture?
    private var lastTime = -1.0
    private var scene: MTLTexture?, sceneDeep: MTLTexture?
    /// real maps for the planets, their ring and the stars
    /// the place you watch in: which one, how much of it shows, which way the screen is, how high the floor is
    /// blend each camera picture with the ones before it, so grain averages away
    var steady = true
    private var raw: MTLTexture?, past: [MTLTexture] = [], pastAt = 0, pastHead: M4?, pastLens = V4(0, 0, 0, 0)
    /// fewer extras, when the phone is hot
    var light = false
    /// how long the graphics chip takes for one picture, in seconds
    private(set) var cost = 0.0
    /// how grainy the camera is, and how far your head has turned since its last picture
    var grain: Float = 0.03, turn = matrix_identity_float4x4
    var place = V4(0, 0, 0, -1), placeInfo = V4(2.6, 3, 0, 0), placeTex: MTLTexture?
    var planet: MTLTexture?, ring: MTLTexture?, sky: MTLTexture?
    var photo: MTLTexture?, photoMix: Float = 0, photoInfo = V4(6.28, 3.14, 1, 0), night: Float = 0, nightReach: Float = 0, floorY: Float = -1.4, pictureOn: Float = 0, roomLevel: Float = 1
    /// set this to get one picture of what you see, windows and all
    var wantView: ((CGImage?) -> Void)?
    /// a plain grid with nothing corrected, to photograph through each lens
    var testGrid = false, world = V4(0, 9, 0, 0)
    /// shown together with a live page
    var inStep = false
    /// lights you placed: where and how strong, their color, and how far the real room is turned down
    var lamps = [V4](repeating: V4(0, 0, 0, 0), count: 4), lampColors = [V4](repeating: V4(1, 1, 1, 0), count: 4), lampCount = 0, dimmer: Float = 1

    @MainActor init?(view: MTKView) {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(), let lib = d.makeDefaultLibrary() else { return nil }
        device = d; queue = q
        func pipe(_ v: String, _ f: String, blend: Bool, depth: Bool = true, format: MTLPixelFormat = .bgra8Unorm) -> MTLRenderPipelineState? {
            let p = MTLRenderPipelineDescriptor()
            p.vertexFunction = lib.makeFunction(name: v); p.fragmentFunction = lib.makeFunction(name: f)
            let c = p.colorAttachments[0]!
            c.pixelFormat = format
            if depth { p.depthAttachmentPixelFormat = .depth32Float }
            if blend {
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try? d.makeRenderPipelineState(descriptor: p)
        }
        guard let a = pipe("fullV", "rgbF", blend: false, depth: false), let b = pipe("backV", "backF", blend: false), let c = pipe("quadV", "quadF", blend: true), let m = pipe("fullV", "memF", blend: true, depth: false), let k = pipe("meshV", "meshF", blend: true), let wp = pipe("fullV", "warpF", blend: true), let st = pipe("fullV", "steadyF", blend: false, depth: false, format: .rgba16Float) else { return nil }
        rgb = a; back = b; quad = c; learn = m; mesh = k; warp = wp; calm = st
        let no = MTLDepthStencilDescriptor(); no.depthCompareFunction = .always; no.isDepthWriteEnabled = false
        let yes = MTLDepthStencilDescriptor(); yes.depthCompareFunction = .less; yes.isDepthWriteEnabled = true
        guard let f0 = d.makeDepthStencilState(descriptor: no), let f1 = d.makeDepthStencilState(descriptor: yes) else { return nil }
        flat = f0; deep = f1
        gauss = MPSImageGaussianBlur(device: d, sigma: 7); gauss.edgeMode = .clamp
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false)
        guard let e = d.makeTexture(descriptor: t) else { return nil }
        var z: UInt32 = 0xff000000; e.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &z, bytesPerRow: 4)
        blank = e
        let dd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r32Float, width: 1, height: 1, mipmapped: false)
        guard let nd = d.makeTexture(descriptor: dd) else { return nil }
        var far: Float = 100; nd.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &far, bytesPerRow: 4); noDepth = nd
        CVMetalTextureCacheCreate(nil, nil, d, nil, &cache)
        view.device = d; view.colorPixelFormat = .bgra8Unorm; view.depthStencilPixelFormat = .depth32Float; view.framebufferOnly = true
    }

    /// A picture as a texture, with its colors the right way round and smaller copies for when it's far away.
    func texture(of c: CGImage, straight: Bool = false) -> MTLTexture? {
        let w = c.width, h = c.height
        guard let x = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let m = x.data else { return nil }
        x.draw(c, in: CGRect(x: 0, y: 0, width: w, height: h))
        if straight { let p = m.assumingMemoryBound(to: UInt8.self); for i in 0..<(w * h) { let a = Int(p[i * 4 + 3]); if a > 0, a < 255 { for k in 0..<3 { p[i * 4 + k] = UInt8(min(255, Int(p[i * 4 + k]) * 255 / a)) } } } }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: true); d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: m, bytesPerRow: w * 4)
        if let b = queue.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() { e.generateMipmaps(for: t); e.endEncoding(); b.commit() }
        return t
    }
    private func target(_ w: Int, _ h: Int, _ usage: MTLTextureUsage, mips: Bool = false, format: MTLPixelFormat = .bgra8Unorm) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: mips)
        d.usage = usage; d.storageMode = .private
        return device.makeTexture(descriptor: d)
    }
    private func plane(_ p: CVPixelBuffer, _ i: Int, _ f: MTLPixelFormat) -> CVMetalTexture? {
        guard let cache else { return nil }
        var t: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, p, nil, f, CVPixelBufferGetWidthOfPlane(p, i), CVPixelBufferGetHeightOfPlane(p, i), i, &t)
        return t
    }
    /// a video picture as a texture. Keep the wrapper alive while it is in use.
    func texture(from p: CVPixelBuffer) -> (MTLTexture, CVMetalTexture)? {
        guard let cache else { return nil }
        var t: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, p, nil, .bgra8Unorm, CVPixelBufferGetWidth(p), CVPixelBufferGetHeight(p), 0, &t)
        guard let t, let x = CVMetalTextureGetTexture(t) else { return nil }
        return (x, t)
    }

    private func picture(_ s: Shot, _ cb: MTLCommandBuffer, _ flipped: Bool) {
        let kind = CVPixelBufferGetPixelFormatType(s.pixels), deep = [kCVPixelFormatType_420YpCbCr10BiPlanarFullRange, kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange].contains(kind)
        guard s.time != lastTime, let ty = plane(s.pixels, 0, deep ? .r16Unorm : .r8Unorm), let tc = plane(s.pixels, 1, deep ? .rg16Unorm : .rg8Unorm), let y = CVMetalTextureGetTexture(ty), let c = CVMetalTextureGetTexture(tc) else { return }
        lastTime = s.time
        if raw == nil || raw!.width != y.width || raw!.height != y.height {
            raw = target(y.width, y.height, [.renderTarget, .shaderRead], mips: true); pastHead = nil; past = []
            small = target(320, max(8, 320 * y.height / y.width), [.renderTarget, .shaderRead])
            blurred = target(320, max(8, 320 * y.height / y.width), [.shaderWrite, .shaderRead])
        }
        for t in [raw, small] {
            guard let t else { continue }
            let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = t; p.colorAttachments[0].loadAction = .dontCare; p.colorAttachments[0].storeAction = .store
            guard let e = cb.makeRenderCommandEncoder(descriptor: p) else { continue }
            e.setRenderPipelineState(rgb); e.setFragmentTexture(y, index: 0); e.setFragmentTexture(c, index: 1)
            var full = V4([kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange].contains(kind) ? 0 : 1, deep ? 1 : 0, 0, 0); e.setFragmentBytes(&full, length: MemoryLayout<V4>.stride, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
        }
        // plain: exactly what the camera saw. Otherwise each picture is lined up with the last one by how your head turned, then blended in
        if !steady { room = raw; pastHead = nil; past = [] }
        else if past.isEmpty { past = (0..<2).compactMap { _ in target(y.width, y.height, [.renderTarget, .shaderRead], mips: true, format: .rgba16Float) } }
        if steady, past.count == 2, let raw {
            let old = past[pastAt]; pastAt = 1 - pastAt; let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = past[pastAt]; p.colorAttachments[0].loadAction = .dontCare; p.colorAttachments[0].storeAction = .store
            if let e = cb.makeRenderCommandEncoder(descriptor: p) {
                let same = steady && !light && pastHead != nil && abs(pastLens.x - s.lens.x) + abs(pastLens.z - s.lens.z) < 0.02
                var u = MemU(); u.unhead = same ? pastHead!.inverse * s.head : matrix_identity_float4x4; u.cam = s.lens; u.more = V4(flipped ? -1 : 1, same ? 0 : 1, grain, 0)
                e.setRenderPipelineState(calm); e.setFragmentBytes(&u, length: MemoryLayout<MemU>.stride, index: 0); e.setFragmentTexture(raw, index: 0); e.setFragmentTexture(old, index: 1)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
            }
            room = past[pastAt]; pastHead = s.head; pastLens = s.lens
        }
        if let r = room, let e = cb.makeBlitCommandEncoder() { e.generateMipmaps(for: r); e.endEncoding() }   // softer copies, so glass blurs smoothly
        if let a = small, let b = blurred { gauss.encode(commandBuffer: cb, sourceTexture: a, destinationTexture: b) }
        let td = shot(depth: s)
        real = td.flatMap { CVMetalTextureGetTexture($0) }; keepDepth = td
        cb.addCompletedHandler { _ in _ = (ty, tc, td) }
    }

    /// how far the room is, from the middle of the depth picture
    private func reach(_ p: CVPixelBuffer) -> Float? {
        CVPixelBufferLockBaseAddress(p, .readOnly); defer { CVPixelBufferUnlockBaseAddress(p, .readOnly) }
        guard let a = CVPixelBufferGetBaseAddress(p) else { return nil }
        let w = CVPixelBufferGetWidth(p), h = CVPixelBufferGetHeight(p), row = CVPixelBufferGetBytesPerRow(p); var all: [Float] = []
        for y in stride(from: h / 8, to: h, by: h / 6) { for x in stride(from: w / 10, to: w, by: w / 8) { let d = a.advanced(by: y * row + x * 4).assumingMemoryBound(to: Float.self).pointee; if d.isFinite, d > 0.9 { all.append(d) } } }
        guard all.count > 6 else { return nil }; all.sort(); return all[all.count / 2]
    }
    /// keeps a picture of the whole room as you look around, to fill in past the edge of the camera
    private func remember(_ s: Shot, _ flipped: Bool, _ cb: MTLCommandBuffer) {
        guard let room else { return }
        if memory == nil { memory = target(2048, 1024, [.renderTarget, .shaderRead]); memNew = true }
        let at = s.head.position
        if simd_length(at - memAt) > max(0.9, memFar * 0.4) { memNew = true }
        memTurn += 1; if !memNew, memTurn % 2 != 0 { return }
        if memTurn % 12 == 0 || memNew, let d = s.depth, let r = reach(d) { if memNew { memFar = r } else { memFar += (r - memFar) * 0.08 } }
        if memNew { memAt = at }
        let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = memory; p.colorAttachments[0].loadAction = memNew ? .clear : .load; p.colorAttachments[0].storeAction = .store; p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        guard let e = cb.makeRenderCommandEncoder(descriptor: p) else { return }
        var m = MemU(); m.unhead = s.head.inverse; m.cam = s.lens; m.mem = V4(memAt.x, memAt.y, memAt.z, memFar); m.more = V4(flipped ? -1 : 1, real != nil ? 1 : 0, memNew ? 1 : 0.45, 0); memNew = false
        e.setRenderPipelineState(learn); e.setFragmentBytes(&m, length: MemoryLayout<MemU>.stride, index: 0)
        e.setFragmentTexture(room, index: 0); e.setFragmentTexture(real ?? noDepth, index: 4)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
    }
    private var keepDepth: CVMetalTexture?
    private func shot(depth s: Shot) -> CVMetalTexture? {
        guard let p = s.depth, let cache else { return nil }
        var t: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, p, nil, .r32Float, CVPixelBufferGetWidth(p), CVPixelBufferGetHeight(p), 0, &t)
        return t
    }

    /// Draws the room and the windows, once for each eye.
    @MainActor func draw(_ view: MTKView, shot: Shot, eye: V3, quads: [Quad], s: Settings, split: Bool, flipped: Bool, keep: [Any]) {
        guard let cb = queue.makeCommandBuffer() else { return }
        let fresh = shot.time != lastTime; picture(shot, cb, flipped)
        if s.fill, fresh { remember(shot, flipped, cb) }
        pictureOn += (roomLevel - pictureOn) * 0.06
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable, let room, let blurred else { cb.commit(); return }
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1)
        let W = Float(view.drawableSize.width), H = Float(view.drawableSize.height), px = Float(view.contentScaleFactor)
        if split {
            // The room goes straight to the screen in one step, already bent to cancel out the lenses, so it's never resampled twice. Windows are drawn a little finer than the screen first, then bent the same way
            let k1 = testGrid ? 0 : s.lensFix * 0.034, k2 = testGrid ? 0 : s.lensFix * 0.03, th = Renderer.halfView(s, true), r = th * max(1, W / 2 / H), g = min(1.35, 1 + k1 * r * r + k2 * r * r * r * r), fine: Float = light ? 1 : 1.2, sw = Int(W * g * fine) / 2 * 2, sh = Int(H * g * fine)
            if scene == nil || scene!.width != sw || scene!.height != sh {
                scene = target(sw, sh, [.renderTarget, .shaderRead])
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: sw, height: sh, mipmapped: false); d.usage = .renderTarget; d.storageMode = .private; sceneDeep = device.makeTexture(descriptor: d)
            }
            let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = scene; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .store; p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
            p.depthAttachment.texture = sceneDeep; p.depthAttachment.loadAction = .clear; p.depthAttachment.storeAction = .dontCare; p.depthAttachment.clearDepth = 1
            guard let scene, let e = cb.makeRenderCommandEncoder(descriptor: p) else { cb.commit(); return }
            if !testGrid { eyes(e, Float(sw), Float(sh), px * g * fine, true, shot, quads, s, flipped, room, blurred, g, .windows) }; e.endEncoding()
            guard let f = cb.makeRenderCommandEncoder(descriptor: pass) else { cb.commit(); return }
            eyes(f, W, H, px, true, shot, [], s, flipped, room, blurred, 1, .room)
            f.setRenderPipelineState(warp); f.setDepthStencilState(flat); f.setFragmentTexture(scene, index: 0); f.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(W), height: Double(H), znear: 0, zfar: 1))
            for k in [Float(-1), 1] {
                let shift = Renderer.shift(s, k, px), x = k > 0 ? W / 2 : 0, sx = k > 0 ? Float(sw) / 2 : 0
                var u = WarpU(); u.mid = V4(x + shift + W / 4, H / 2, sx + shift * g * fine + Float(sw) / 4, Float(sh) / 2); u.lens = V4(k1, k2, th / (H / 2), testGrid ? 0 : s.fringe * 0.0035); u.area = V4(sx, sx + Float(sw) / 2, fine, s.soft * 0.12 * fine)
                f.setScissorRect(MTLScissorRect(x: Int(x), y: 0, width: Int(W / 2), height: Int(H)))
                f.setFragmentBytes(&u, length: MemoryLayout<WarpU>.stride, index: 0); f.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            }
            f.endEncoding()
        } else {
            guard let e = cb.makeRenderCommandEncoder(descriptor: pass) else { cb.commit(); return }
            eyes(e, W, H, px, split, shot, quads, s, flipped, room, blurred); e.endEncoding()
        }
        if let want = wantView { wantView = nil; picture(of: shot, quads, s, flipped, room, blurred, cb, want) }
        cb.addCompletedHandler { [weak self] b in _ = keep.count; let t = b.gpuEndTime - b.gpuStartTime; DispatchQueue.main.async { if let self, t > 0 { self.cost += (t - self.cost) * 0.05 } } }
        // a live page is moved by the phone's own screen. Showing this picture in the very same moment keeps the two from drifting apart
        if let l = view.layer as? CAMetalLayer, l.presentsWithTransaction != inStep { l.presentsWithTransaction = inStep }
        if inStep { cb.commit(); cb.waitUntilScheduled(); drawable.present() } else { cb.present(drawable); cb.commit() }
    }

    static func halfView(_ s: Settings, _ split: Bool) -> Float { tanf((split ? 78 : 62) * .pi / 360) / (s.roomSize / 10) }
    static func shift(_ s: Settings, _ k: Float, _ px: Float) -> Float { -k * (14 - (s.eyeGap - 3) * 4) * px }
    private enum What { case all, room, windows }
    private func eyes(_ e: MTLRenderCommandEncoder, _ W: Float, _ H: Float, _ px: Float, _ split: Bool, _ shot: Shot, _ quads: [Quad], _ s: Settings, _ flipped: Bool, _ room: MTLTexture, _ blurred: MTLTexture, _ grow: Float = 1, _ what: What = .all) {
        let head = shot.head * turn
        for k in (split ? [Float(-1), 1] : [0]) {
            let w = split ? W / 2 : W, x = k > 0 ? w : 0, shift = split ? Renderer.shift(s, k, px) : 0
            let th = Renderer.halfView(s, split) * grow, tw = th * w / H, ip = k * 0.032
            var u = EyeU()
            u.vp = V4(x + shift, 0, w, H)
            u.tanv = V4(tw, th, 1, ip / 2.2)
            u.grade = V4(s.bright / 10, (s.warm - 5) / 5, s.color / 10, s.sharp * 0.11)
            u.cam = shot.lens
            u.misc = V4(flipped ? -1 : 1, photoMix, split ? s.edgeFade * 0.2 : 0, pictureOn)
            u.pano = photoInfo; u.world = world
            u.head = head; u.turn = turn; u.who.w = grain; u.who.x = k > 0 ? 1 : 0; u.who.z = sky != nil ? 1 : 0; u.place = place; u.placeInfo = placeInfo; u.see = V4(s.contrast / 10, s.grain / 10, s.crisp / 10, light ? 1 : 0)
            u.lens = what == .room ? V4(testGrid ? 0 : s.lensFix * 0.034, testGrid ? 0 : s.lensFix * 0.03, th / (H / 2), testGrid ? 0 : s.fringe * 0.0035) : V4(0, 0, 0, 0); u.who.y = testGrid && what == .room ? 1 : 0
            u.lampInfo = V4(Float(lampCount), real != nil && !shot.wide ? 1 : 0, dimmer, 0); u.lamp0 = lamps[0]; u.lamp1 = lamps[1]; u.lamp2 = lamps[2]; u.lamp3 = lamps[3]; u.glow0 = lampColors[0]; u.glow1 = lampColors[1]; u.glow2 = lampColors[2]; u.glow3 = lampColors[3]
            let solid = real != nil && s.solid && photoMix < 0.5 && !shot.wide
            u.depth.x = solid ? 1 : 0; u.night = V4(real != nil && !shot.wide && photoMix < 0.5 ? night : 0, nightReach, floorY, 0); u.depth.w = s.fill && memory != nil ? 1 : 0; u.mem = V4(memAt.x, memAt.y, memAt.z, memFar)
            e.setScissorRect(MTLScissorRect(x: Int(x), y: 0, width: max(1, min(Int(w), Int(W) - Int(x))), height: Int(H)))
            e.setViewport(MTLViewport(originX: Double(x + shift), originY: 0, width: Double(w), height: Double(H), znear: 0, zfar: 1))
            e.setDepthStencilState(flat); e.setRenderPipelineState(back)
            e.setFragmentBytes(&u, length: MemoryLayout<EyeU>.stride, index: 0)
            e.setVertexBytes(&u, length: MemoryLayout<EyeU>.stride, index: 0); e.setVertexTexture(placeTex ?? blank, index: 3)
            e.setFragmentTexture(room, index: 0); e.setFragmentTexture(blurred, index: 1); e.setFragmentTexture(photo ?? blank, index: 2); e.setFragmentTexture(real ?? noDepth, index: 4); e.setFragmentTexture(memory ?? blank, index: 5)
            e.setFragmentTexture(planet ?? blank, index: 6); e.setFragmentTexture(ring ?? blank, index: 7); e.setFragmentTexture(sky ?? blank, index: 8)
            if what != .windows { e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }; if what == .room { continue }
            // depth is not needed: windows are drawn far to near
            let proj = M4(V4(1 / tw, 0, 0, 0), V4(0, 1 / th, 0, 0), V4(0, 0, 0, -1), V4(0, 0, 0.05, 0))
            let near = M4(V4(1 / tw, 0, 0, 0), V4(0, 1 / th, 0, 0), V4(0, 0, -1.0017, -1), V4(0, 0, -0.050083, 0))   // 5 cm to 30 m
            let seen = proj * (head * M4(at: V3(ip, 0, 0))).inverse
            e.setRenderPipelineState(quad)
            for q in quads {
                var v = q.u; v.mvp = seen * q.model
                if v.size.w == 5 || v.size.w == 8 { let p = q.model.inverse.move(head.move(V3(ip, 0, 0))); v.eye = V4(p.x, p.y, p.z, 0) }
                let slices = v.bend.x > 0.0001 || v.size.w < 2 && abs(v.more.x) > 0.0005 ? 36 : 1; v.bend.w = Float(slices)
                e.setVertexBytes(&v, length: MemoryLayout<QuadU>.stride, index: 1)
                e.setFragmentBytes(&v, length: MemoryLayout<QuadU>.stride, index: 1)
                e.setFragmentTexture((k > 0 ? q.right ?? q.tex : q.tex) ?? blank, index: 3); e.setVertexTexture(q.tex ?? blank, index: 3)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 2 * (slices + 1))
            }
            if let t = standing {
                var v = MeshU(); v.mvp = near * (head * M4(at: V3(ip, 0, 0))).inverse * t.model; v.turn = t.turn; v.color = t.color; v.cut = t.cut
                e.setDepthStencilState(deep); e.setRenderPipelineState(mesh); e.setFrontFacing(.counterClockwise)
                e.setVertexBuffer(t.solid.buffer, offset: 0, index: 0); e.setVertexBytes(&v, length: MemoryLayout<MeshU>.stride, index: 1); e.setFragmentBytes(&v, length: MemoryLayout<MeshU>.stride, index: 1)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: t.solid.count)
            }
        }
    }
    private func picture(of shot: Shot, _ quads: [Quad], _ s: Settings, _ flipped: Bool, _ room: MTLTexture, _ blurred: MTLTexture, _ cb: MTLCommandBuffer, _ done: @escaping (CGImage?) -> Void) {
        let w = 1280, h = 900, d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = .shared
        guard let t = device.makeTexture(descriptor: d) else { done(nil); return }
        let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = t; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .store
        let dd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: w, height: h, mipmapped: false); dd.usage = .renderTarget; dd.storageMode = .private
        p.depthAttachment.texture = device.makeTexture(descriptor: dd); p.depthAttachment.loadAction = .clear; p.depthAttachment.storeAction = .dontCare; p.depthAttachment.clearDepth = 1
        guard let e = cb.makeRenderCommandEncoder(descriptor: p) else { done(nil); return }
        eyes(e, Float(w), Float(h), 1, false, shot, quads, s, flipped, room, blurred); e.endEncoding()
        cb.addCompletedHandler { _ in
            let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            if let m = c?.data { t.getBytes(m, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0) }
            let i = c?.makeImage(); DispatchQueue.main.async { done(i) }
        }
    }
}
