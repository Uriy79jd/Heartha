import AVFoundation
import CoreHaptics

/// Sound and touch as one thing. Controls call it; swipes never do.
@MainActor enum Feel {
    enum Touch: Int, CaseIterable { case tap, on, off, tick, hold }
    static var sound = true
    static var haptics = true
    static var lastTouch = Date()
    private static let player = ClickPlayer()
    private static let motor = Motor()

    static func play(_ t: Touch) {
        lastTouch = Date()
        if haptics { motor.play(t) }
        if sound { player.play(t) }
    }

    /// One strike: a low body that drops in pitch, with a very short contact edge in front.
    private struct Strike { let start: Double; let pitch: Double; let length: Double; let level: Double }
    private static func strikes(_ t: Touch) -> [Strike] {
        switch t {
        case .tap: [Strike(start: 0, pitch: 165, length: 0.042, level: 0.7)]
        case .on: [Strike(start: 0, pitch: 150, length: 0.04, level: 0.6), Strike(start: 0.062, pitch: 215, length: 0.036, level: 0.62)]
        case .off: [Strike(start: 0, pitch: 205, length: 0.036, level: 0.58), Strike(start: 0.062, pitch: 128, length: 0.055, level: 0.72)]
        case .tick: [Strike(start: 0, pitch: 360, length: 0.01, level: 0.2)]
        case .hold: [Strike(start: 0, pitch: 92, length: 0.1, level: 0.9)]
        }
    }

    @MainActor private final class ClickPlayer {
        private let engine = AVAudioEngine()
        private let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        private var voices: [AVAudioPlayerNode] = []
        private var clips: [Int: AVAudioPCMBuffer] = [:]
        private var turn = 0
        init() {
            for _ in 0..<4 { let v = AVAudioPlayerNode(); engine.attach(v); engine.connect(v, to: engine.mainMixerNode, format: format); voices.append(v) }
            for t in Touch.allCases { clips[t.rawValue] = draw(Feel.strikes(t)) }
        }
        func play(_ t: Touch) {
            if !engine.isRunning {
                let s = AVAudioSession.sharedInstance()
                try? s.setCategory(.ambient, options: .mixWithOthers); try? s.setActive(true)
                guard (try? engine.start()) != nil else { return }
            }
            guard let clip = clips[t.rawValue] else { return }
            let v = voices[turn % voices.count]; turn += 1
            v.stop(); v.scheduleBuffer(clip, at: nil); v.play()
        }
        private func draw(_ strikes: [Strike]) -> AVAudioPCMBuffer? {
            let rate = format.sampleRate, count = Int(rate * 0.2)
            guard let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)), let out = b.floatChannelData?[0] else { return nil }
            b.frameLength = AVAudioFrameCount(count)
            for i in 0..<count { out[i] = 0 }
            for s in strikes {
                var angle = 0.0, noise = 0.0
                let first = Int(s.start * rate), length = Int(s.length * 2 * rate)
                for i in 0..<length where first + i < count {
                    let t = Double(i) / rate, x = t / s.length
                    let pitch = s.pitch * (0.7 + 2.1 * exp(-x * 8))
                    angle += 2 * Double.pi * pitch / rate
                    let body = sin(angle) * exp(-x * 4) * min(1, t * 1400)
                    noise += (Double.random(in: -1...1) - noise) * 0.3
                    let edge = noise * exp(-t * 520) * 0.55
                    out[first + i] += Float((body + edge) * s.level)
                }
            }
            return b
        }
    }

    @MainActor private final class Motor {
        private var engine: CHHapticEngine?
        init() {
            guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
            engine = try? CHHapticEngine(); engine?.playsHapticsOnly = true; engine?.isAutoShutdownEnabled = true
        }
        private func beat(_ at: Double, _ strength: Float, _ edge: Float) -> CHHapticEvent {
            CHHapticEvent(eventType: .hapticTransient, parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: strength), CHHapticEventParameter(parameterID: .hapticSharpness, value: edge)], relativeTime: at)
        }
        func play(_ t: Touch) {
            guard let engine else { return }
            let events: [CHHapticEvent] = switch t {
            case .tap: [beat(0, 0.8, 0.25)]
            case .on: [beat(0, 0.6, 0.2), beat(0.062, 1, 0.42)]
            case .off: [beat(0, 0.85, 0.4), beat(0.062, 0.6, 0.1)]
            case .tick: [beat(0, 0.34, 0.5)]
            case .hold: [beat(0, 1, 0.05), beat(0.03, 0.5, 0.02)]
            }
            do { try engine.start(); try engine.makePlayer(with: CHHapticPattern(events: events, parameters: [])).start(atTime: 0) } catch {}
        }
    }
}

/// The bell for timers.
@MainActor enum Bell {
    private static var player: AVAudioPlayer?
    static func ring(forever: Bool = false) {
        let rate = 24_000, total = rate * 2
        var wave = [Double](repeating: 0, count: total)
        for (n, pitch) in [523.25, 659.25, 783.99].enumerated() {
            let begin = n * rate / 5
            for i in begin..<total { let t = Double(i - begin) / Double(rate); wave[i] += (sin(2 * .pi * pitch * t) + 0.22 * sin(6 * .pi * pitch * t)) * exp(-t * 3.2) * min(1, t * 200) * 0.22 }
        }
        var file = Data("RIFF".utf8)
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { file.append(contentsOf: $0) } }
        put(UInt32(36 + total * 2)); file.append(Data("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        file.append(Data("data".utf8)); put(UInt32(total * 2))
        for v in wave { put(Int16(max(-1, min(1, v)) * 32_000)) }
        player = try? AVAudioPlayer(data: file); player?.numberOfLoops = forever ? -1 : 0; player?.play()
    }
    static func stop() { player?.stop(); player = nil }
}
