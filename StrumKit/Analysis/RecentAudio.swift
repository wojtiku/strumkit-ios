#if DEBUG
import Foundation

/// The last few seconds of what the microphone delivered, so that a reading that looked
/// wrong can be played again to the bench. Development builds only, in memory only, and
/// written out only when asked.
struct RecentAudio {
    static let seconds = 15.0

    private var samples: [Float] = []
    private(set) var sampleRate = 0.0

    var isEmpty: Bool { samples.isEmpty }

    mutating func append(_ new: [Float], sampleRate: Double) {
        if sampleRate != self.sampleRate {
            samples = []
            self.sampleRate = sampleRate
        }
        samples.append(contentsOf: new)
        let keep = Int(sampleRate * Self.seconds)
        // Trimmed a good stretch at a time, so that this is not a copy on every buffer.
        if samples.count > keep * 5 / 4 { samples.removeFirst(samples.count - keep) }
    }

    /// The audio as a mono 32-bit float WAV: exactly the samples the engine was given.
    func wav() -> Data {
        let kept = samples.suffix(Int(sampleRate * Self.seconds))
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(kept.count * 4), rate = UInt32(sampleRate)
        data.append(contentsOf: "RIFF".utf8); put(36 + bytes); data.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16)); put(UInt16(3)); put(UInt16(1)); put(rate); put(rate * 4); put(UInt16(4)); put(UInt16(32))
        data.append(contentsOf: "data".utf8); put(bytes)
        for sample in kept { put(sample.bitPattern) }
        return data
    }
}
#endif
