import UIKit
import Vision
import simd

/// Write a sum on the board, finish with an equals sign, and the answer appears beside it.
extension Stage {
    /// two short flat lines, one over the other
    private func isEquals(_ a: Stroke, _ b: Stroke, _ w: Float, _ h: Float) -> Bool {
        func box(_ s: Stroke) -> (V2, V2) { var lo = s.points[0], hi = lo; for p in s.points { lo = pointwiseMin(lo, p); hi = pointwiseMax(hi, p) }; return (lo * V2(w, h), hi * V2(w, h)) }
        let p = box(a), q = box(b), pw = p.1.x - p.0.x, qw = q.1.x - q.0.x, gap = abs((p.0.y + p.1.y) - (q.0.y + q.1.y)) / 2
        return pw > 0.012 && qw > 0.012 && p.1.y - p.0.y < pw * 0.45 && q.1.y - q.0.y < qw * 0.45 && abs((p.0.x + p.1.x) - (q.0.x + q.1.x)) / 2 < max(pw, qw) * 0.6 && gap > 0.004 && gap < max(pw, qw) * 1.3 && max(pw, qw) < min(pw, qw) * 2.5
    }
    /// called a moment after you stop writing
    func checkSum(_ now: Double) {
        guard let b = by["board"], b.open, !inkDown, now - inkAt > 0.9, sumAt != strokes.count, !reading else { return }
        sumAt = strokes.count; let mine = strokes.filter { $0.text == nil }; guard mine.count > 2 else { return }
        // only what came after the last answer
        let from = (strokes.lastIndex { $0.text != nil }).map { $0 + 1 } ?? 0, part = Array(strokes[from...]); guard part.count > 2 else { return }
        let ends = isEquals(part[part.count - 1], part[part.count - 2], b.w, b.h)
        let anyEquals = ends || (1..<part.count).contains { isEquals(part[$0], part[$0 - 1], b.w, b.h) }
        if anyEquals { read(part, ends, b, asked: false) }
    }
    func solveNow() {
        guard let b = by["board"] else { return }
        let from = (strokes.lastIndex { $0.text != nil }).map { $0 + 1 } ?? 0, part = Array(strokes[from...])
        guard part.count > 1 else { banner("function", "Write a sum first", ""); return }
        read(part, part.count > 2 && isEquals(part[part.count - 1], part[part.count - 2], b.w, b.h), b, asked: true)
    }
    private func read(_ part: [Stroke], _ ends: Bool, _ b: Panel, asked: Bool) {
        // the equals sign is found by its shape, so only the sum itself has to be read
        let sum = ends ? Array(part.dropLast(2)) : part, all = part.flatMap { $0.points }
        var lo = all[0], hi = lo; for q in all { lo = pointwiseMin(lo, q); hi = pointwiseMax(hi, q) }
        let W: CGFloat = 1400, H = W * CGFloat(b.h / b.w), f = UIGraphicsImageRendererFormat(); f.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: f).image { _ in
            UIColor.white.setFill(); UIBezierPath(rect: CGRect(x: 0, y: 0, width: W, height: H)).fill()
            for s in sum {
                guard let a = s.points.first else { continue }; let p = UIBezierPath(); p.move(to: CGPoint(x: CGFloat(a.x) * W, y: CGFloat(a.y) * H)); for q in s.points.dropFirst() { p.addLine(to: CGPoint(x: CGFloat(q.x) * W, y: CGFloat(q.y) * H)) }
                p.lineWidth = 9; p.lineCapStyle = .round; p.lineJoinStyle = .round; UIColor.black.setStroke(); p.stroke()
            }
        }
        guard let cg = img.cgImage else { return }; reading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate; r.usesLanguageCorrection = false
            try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([r])
            let rows = (r.results ?? []).sorted { $0.boundingBox.minX < $1.boundingBox.minX }.map { $0.topCandidates(6).map { $0.string } }
            var found: (read: String, answer: String)?
            // one reading for each piece, the surest first
            for k in 0..<6 where found == nil && !rows.isEmpty { let t = rows.map { $0[min(k, $0.count - 1)] }.joined(); found = Solver.solve(ends || !t.contains("=") ? t.replacingOccurrences(of: "=", with: "") + "=" : t) }
            let got = found
            DispatchQueue.main.async {
                self.reading = false
                guard let got else { if asked || ends { self.banner("function", "I couldn't read that one", "Write it bigger, with space between the numbers.") }; return }
                let tall = max(0.09, min(0.3, hi.y - lo.y)), size = Float(b.h * b.pxPerMetre) * tall * 0.95, wide = Float(got.answer.count) * size * 0.56 / (b.w * b.pxPerMetre)
                // beside the sum, or under it when there's no room
                let right = hi.x + 0.02 + wide < 0.98, at = right ? V2(hi.x + 0.02, (lo.y + hi.y) / 2) : V2(max(0.02, min(lo.x, 0.98 - wide)), min(0.93, hi.y + tall * 0.75))
                self.strokes.append(Stroke(color: self.set.accentColor, width: size, points: [at, at + V2(wide, 0)], text: got.answer)); self.sumAt = self.strokes.count
                self.redraw("board"); self.tick(.big); self.banner("function", got.read + (got.read.contains("=") ? "" : " = " + got.answer), "This is how I read it.")
            }
        }
    }
}
