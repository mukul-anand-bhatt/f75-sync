import Accelerate
import Foundation

struct Levels {
    var bass: Float = 0, mid: Float = 0, treble: Float = 0
    var bands = [Float](repeating: 0, count: Analyzer.bandCount)
    var beat = false
    var silent = true
}

/// Turns the latest slice of audio into 0...1 levels, adjusting itself to the volume.
final class Analyzer {
    static let size = 2048, bandCount = 15
    private let fft = vDSP.FFT(log2n: 11, radix: .radix2, ofType: DSPSplitComplex.self)!
    private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
    private var peaks = [Float](repeating: 0, count: bandCount + 3)
    private var smooth = [Float](repeating: 0, count: bandCount + 3)
    private var bassAverage: Float = 0, lastBass: Float = 0, sinceBeat: Float = 1

    func process(_ samples: [Float], rate: Float, dt: Float, gain: Float) -> Levels {
        var out = Levels()
        sinceBeat += dt
        out.silent = vDSP.rootMeanSquare(samples) < 0.0005
        var raw = [Float](repeating: 0, count: Self.bandCount + 3)
        if !out.silent {
            let mags = spectrum(samples)
            func energy(_ lo: Float, _ hi: Float) -> Float {
                let hz = rate / Float(Self.size)
                let a = min(max(1, Int((lo / hz).rounded())), mags.count - 1)
                let b = min(max(a + 1, Int((hi / hz).rounded())), mags.count)
                return sqrt(vDSP.sum(mags[a..<b]))
            }
            for i in 0..<Self.bandCount {
                let edge = { (k: Int) in 45 * pow(Float(12000.0 / 45), Float(k) / Float(Self.bandCount)) }
                raw[i] = energy(edge(i), edge(i + 1))
            }
            raw[Self.bandCount] = energy(40, 160)
            raw[Self.bandCount + 1] = energy(160, 2000)
            raw[Self.bandCount + 2] = energy(2000, 12000)
        }
        // Quiet bands are measured against the loudest one, so hiss doesn't fill the board.
        for i in raw.indices { peaks[i] = max(raw[i], peaks[i] * exp(-dt / 6)) }
        let floor = max((peaks.max() ?? 0) * 0.08, 1e-6)
        for i in raw.indices {
            let level = min(1, raw[i] / max(peaks[i], floor) * gain)
            smooth[i] = max(level * level, smooth[i] * exp(-dt / 0.14))
        }
        let bass = raw[Self.bandCount]
        if !out.silent, sinceBeat > 0.22, bass > bassAverage * 1.35, bass > lastBass * 1.1, bass > floor {
            out.beat = true; sinceBeat = 0
        }
        bassAverage += (bass - bassAverage) * min(1, dt / 0.6)
        lastBass = bass
        out.bands = Array(smooth[0..<Self.bandCount])
        out.bass = smooth[Self.bandCount]; out.mid = smooth[Self.bandCount + 1]; out.treble = smooth[Self.bandCount + 2]
        return out
    }

    private func spectrum(_ samples: [Float]) -> [Float] {
        let x = vDSP.multiply(samples, window), half = Self.size / 2
        var re = [Float](repeating: 0, count: half), im = re, mags = re
        re.withUnsafeMutableBufferPointer { r in
            im.withUnsafeMutableBufferPointer { i in
                var s = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                x.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &s, 1, vDSP_Length(half)) }
                fft.forward(input: s, output: &s)
                vDSP.squareMagnitudes(s, result: &mags)
            }
        }
        return vDSP.multiply(1 / Float(half * half), mags)
    }
}
