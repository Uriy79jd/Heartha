import AVFoundation
import CoreHaptics
import UIKit

/// The feel of the app: a short, deep click with a matching tap. Only controls call this, never swipes.
@MainActor final class Touch {
    static let shared = Touch()
    enum Kind: CaseIterable { case tap, on, off, tick, hold }
    var clicks = true, haptics = true
    /// Last time anyone touched a control. The ambient view waits for this to go quiet.
    var last = Date()
    private let engine = AVAudioEngine()
    private var nodes: [AVAudioPlayerNode] = []
    private var buffers: [Kind: AVAudioPCMBuffer] = [:]
    private var next = 0
    private var feel: CHHapticEngine?
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    private init() {
        for k in Kind.allCases { buffers[k] = Self.render(k, format) }
        for _ in 0..<5 {
            let n = AVAudioPlayerNode(); engine.attach(n); engine.connect(n, to: engine.mainMixerNode, format: format); nodes.append(n)
        }
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            feel = try? CHHapticEngine()
            feel?.isAutoShutdownEnabled = true
            feel?.playsHapticsOnly = true
        }
    }

    func play(_ k: Kind) {
        last = Date()
        if haptics { buzz(k) }
        if clicks { sound(k) }
    }

    private func sound(_ k: Kind) {
        if !engine.isRunning {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
            try? AVAudioSession.sharedInstance().setActive(true)
            do { try engine.start() } catch { return }
        }
        guard let b = buffers[k] else { return }
        let n = nodes[next]; next = (next + 1) % nodes.count
        n.stop(); n.scheduleBuffer(b, at: nil); n.play()
    }

    private func buzz(_ k: Kind) {
        guard let feel else { return }
        func hit(_ t: Double, _ i: Float, _ s: Float) -> CHHapticEvent {
            CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: i), .init(parameterID: .hapticSharpness, value: s)], relativeTime: t)
        }
        let e: [CHHapticEvent] = switch k {
        case .tap: [hit(0, 0.85, 0.32)]
        case .on: [hit(0, 0.7, 0.25), hit(0.055, 1, 0.5)]
        case .off: [hit(0, 0.9, 0.45), hit(0.055, 0.65, 0.12)]
        case .tick: [hit(0, 0.38, 0.6)]
        case .hold: [hit(0, 1, 0.08), CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: 0.5), .init(parameterID: .hapticSharpness, value: 0.05)], relativeTime: 0.01, duration: 0.07)]
        }
        do {
            try feel.start()
            try feel.makePlayer(with: CHHapticPattern(events: e, parameters: [])).start(atTime: 0)
        } catch {}
    }

    /// Body thump plus a filtered contact noise, drawn sample by sample.
    private static func render(_ k: Kind, _ f: AVAudioFormat) -> AVAudioPCMBuffer? {
        let hits: [(at: Double, hz: Double, len: Double, amp: Double, bright: Double)] = switch k {
        case .tap: [(0, 210, 0.05, 0.6, 0.35)]
        case .on: [(0, 190, 0.05, 0.6, 0.3), (0.055, 280, 0.045, 0.5, 0.5)]
        case .off: [(0, 260, 0.04, 0.5, 0.45), (0.055, 160, 0.07, 0.65, 0.2)]
        case .tick: [(0, 480, 0.012, 0.16, 0.6)]
        case .hold: [(0, 120, 0.11, 0.8, 0.2)]
        }
        let sr = f.sampleRate, n = AVAudioFrameCount(0.18 * sr)
        guard let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: n), let d = b.floatChannelData?[0] else { return nil }
        b.frameLength = n
        for i in 0..<Int(n) { d[i] = 0 }
        for h in hits {
            var phase = 0.0, low = 0.0
            let start = Int(h.at * sr)
            for i in 0..<Int(h.len * 1.6 * sr) where start + i < Int(n) {
                let t = Double(i) / sr, p = t / h.len
                phase += 2 * .pi * (h.hz * (1.9 * exp(-p * 7) + 0.75)) / sr
                let body = sin(phase) * exp(-p * 4.2) * min(1, t / 0.0008)
                low += (Double.random(in: -1...1) - low) * h.bright
                let edge = low * exp(-t / 0.0022) * 0.7
                d[start + i] += Float((body + edge) * h.amp)
            }
        }
        return b
    }
}

/// Timer and intercom chime.
@MainActor final class Chime {
    static let shared = Chime()
    private var player: AVAudioPlayer?
    func play(loop: Bool = false) {
        let sr = 22_050.0, n = Int(sr * 1.8)
        var pcm = [Int16](repeating: 0, count: n)
        for (j, hz) in [659.3, 830.6, 987.8].enumerated() {
            let s = Int(Double(j) * 0.17 * sr)
            for i in s..<n { let t = Double(i - s) / sr
                let v = (sin(2 * .pi * hz * t) + 0.3 * sin(4 * .pi * hz * t)) * exp(-t * 3.6) * min(1, t / 0.004) * 0.24
                pcm[i] = Int16(max(-32000, min(32000, Double(pcm[i]) + v * 32000))) }
        }
        var w = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { w.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { w.append(contentsOf: $0) } }
        w.append(Data("RIFF".utf8)); u32(UInt32(36 + n * 2)); w.append(Data("WAVEfmt ".utf8)); u32(16); u16(1); u16(1); u32(UInt32(sr)); u32(UInt32(sr) * 2); u16(2); u16(16)
        w.append(Data("data".utf8)); u32(UInt32(n * 2)); pcm.withUnsafeBytes { w.append(contentsOf: $0) }
        player = try? AVAudioPlayer(data: w); player?.numberOfLoops = loop ? -1 : 0; player?.play()
    }
    func stop() { player?.stop() }
}
