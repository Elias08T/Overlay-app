import AVFoundation
import Metal
import QuartzCore

/// Videos your iPhone films in Spatial mode hold a picture for each eye. This plays both.
extension Stage {
    func trySpatial(_ i: AVPlayerItem) {
        eyes2 = nil; rightTex = nil
        #if canImport(AVFAudio)
        Task { @MainActor [weak self] in
            guard let t = try? await i.asset.loadTracks(withMediaCharacteristic: .containsStereoMultiviewVideo), !t.isEmpty, let self, self.player.currentItem === i, #available(iOS 18.0, *) else { return }
            let s = AVVideoOutputSpecification(tagCollections: [.stereoscopicForVideoOutput()])
            s.defaultOutputSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true]
            let o = AVPlayerVideoOutput(specification: s); self.player.videoOutput = o; self.eyes2 = o; self.film3D = 0; self.redraw("filmbar")
        }
        #endif
    }
    /// true when this video has both eyes and the newest pair is ready to draw
    func pullSpatial() -> Bool {
        #if canImport(AVFAudio)
        guard #available(iOS 18.0, *), let o = eyes2 as? AVPlayerVideoOutput else { return false }
        guard let g = o.taggedBuffers(forHostTime: CMClockGetTime(CMClockGetHostTimeClock())) else { return rightTex != nil }
        func eye(_ v: CMStereoViewComponents) -> CVPixelBuffer? {
            for b in g.taggedBufferGroup where b.tags.contains(.stereoView(v)) { if case let .pixelBuffer(p) = b.buffer { return p } }; return nil
        }
        guard let l = eye(.leftEye), let r = eye(.rightEye), let a = gfx.texture(from: l), let b = gfx.texture(from: r) else { return rightTex != nil }
        playerTex = a; rightTex = b; by["film"]?.mediaAspect = Float(CVPixelBufferGetWidth(l)) / Float(CVPixelBufferGetHeight(l)); return true
        #else
        return false
        #endif
    }
}
