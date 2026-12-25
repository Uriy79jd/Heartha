import LocalAuthentication
import SwiftUI

struct Device: Identifiable, Equatable {
    enum Kind { case light, plug, fan, purifier, lock, climate, cover, door, vacuum }
    var id: String
    var name: String
    var room: String
    var kind: Kind
    /// Locks: locked. Covers and doors: open. Everything else: running.
    var on: Bool
    var level: Double?
    var warmth: Double?
    var goal: Double?
    var inside: Double?
    var answering = true
    var maker: String?

    var lit: Bool { kind == .lock ? !on : on }
    var icon: String {
        switch kind {
        case .light: on ? "lightbulb.fill" : "lightbulb"
        case .plug: "powerplug"
        case .fan: "fan"
        case .purifier: "air.purifier"
        case .lock: on ? "lock.fill" : "lock.open.fill"
        case .climate: "thermometer.medium"
        case .cover: on ? "curtains.open" : "curtains.closed"
        case .door: on ? "door.garage.open" : "door.garage.closed"
        case .vacuum: "robotic.vacuum"
        }
    }
    var tint: Color {
        switch kind { case .light: Color(light: 0xFFD257, dark: 0xD99A00); case .lock, .door: .red; case .climate: .orange; case .fan, .purifier: Color(light: 0x6FD0E8, dark: 0x1687A8); case .cover: .indigo; default: .green }
    }
    var state: String {
        guard answering else { return "No response" }
        switch kind {
        case .lock: return on ? "Locked" : "Unlocked"
        case .cover, .door: return on ? "Open" : "Closed"
        case .climate: return on ? inside.map { "\(Degrees.text($0)) now" } ?? "On" : "Off"
        case .vacuum: return on ? "Cleaning" : "Docked"
        default: if on, let level { return "\(max(1, Int((level * 100).rounded())))%" }; return on ? "On" : "Off"
        }
    }
    var verb: String {
        switch kind { case .lock: on ? "Unlock" : "Lock"; case .cover, .door: on ? "Close" : "Open"; case .vacuum: on ? "Send to dock" : "Start cleaning"; default: on ? "Turn off" : "Turn on" }
    }
}
struct Mood: Identifiable, Equatable {
    var id: String; var name: String
    var icon: String {
        let n = name.lowercased()
        let table: [(String, String)] = [("night", "moon"), ("sleep", "moon"), ("bed", "moon"), ("morning", "sun.horizon"), ("wake", "sun.horizon"), ("movie", "film"), ("film", "film"), ("leave", "figure.walk"), ("away", "figure.walk"), ("dinner", "fork.knife"), ("home", "house"), ("arrive", "house")]
        return table.first { n.contains($0.0) }?.1 ?? "sparkles"
    }
}
struct Lens: Identifiable, Equatable { var id: String; var name: String }

enum Order { case on(Bool), level(Double), warmth(Double), goal(Double) }

/// Anything that can supply devices: Apple Home, Home Assistant, or the samples.
@MainActor protocol Source: AnyObject {
    var devices: [Device] { get }
    var moods: [Mood] { get }
    var lenses: [Lens] { get }
    var note: String { get }
    var update: () -> Void { get set }
    func begin()
    func end()
    func perform(_ order: Order, on id: String) async throws
    func start(mood id: String) async throws
}

@MainActor @Observable final class House {
    enum Link: String, CaseIterable { case apple, assistant, samples }
    private(set) var devices: [Device] = []
    private(set) var moods: [Mood] = []
    private(set) var lenses: [Lens] = []
    private(set) var notes: [Link: String] = [:]
    var notice: String?
    @ObservationIgnored private var sources: [Link: any Source] = [:]
    /// Devices a finger just changed. Reports are ignored until the real thing has had time to answer.
    @ObservationIgnored private var touched: [String: Date] = [:]
    @ObservationIgnored private var pending: [String: Task<Void, Never>] = [:]

    var climate: Device? { devices.first { $0.kind == .climate } }
    var lights: [Device] { devices.filter { $0.kind == .light } }
    var lightsOn: Int { lights.filter(\.on).count }
    var rooms: [String] { devices.reduce(into: []) { if !$0.contains($1.room) { $0.append($1.room) } } }
    var summary: String {
        if devices.isEmpty { return "Nothing connected yet" }
        let open = devices.first { ($0.kind == .lock && !$0.on) || ($0.kind == .door && $0.on) }
        if let open { return "\(open.name) is \(open.state.lowercased())" }
        return lightsOn == 0 ? "Everything is off" : "\(lightsOn) light\(lightsOn == 1 ? "" : "s") on"
    }

    func source(_ l: Link) -> (any Source)? { sources[l] }
    func connect(_ s: Settings) {
        link(.apple, s.saved.appleHome) { AppleHome() }
        sources[.assistant]?.end(); sources[.assistant] = nil
        let token = Vault.read() ?? ""
        link(.assistant, !s.saved.assistant.isEmpty && !token.isEmpty) { HomeAssistant(s.saved.assistant, token) }
        link(.samples, s.saved.samples) { SampleHouse() }
        gather()
    }
    private func link(_ l: Link, _ want: Bool, _ make: () -> any Source) {
        if want, sources[l] == nil { let s = make(); sources[l] = s; s.update = { [weak self] in self?.gather() }; s.begin() }
        if !want { sources[l]?.end(); sources[l] = nil; notes[l] = nil }
    }
    private func gather() {
        var d: [Device] = [], m: [Mood] = [], c: [Lens] = []
        for l in Link.allCases {
            guard let s = sources[l] else { continue }
            notes[l] = s.note
            let tag = l.rawValue + "/"
            d += s.devices.map { item in
                var x = item; x.id = tag + item.id
                if let t = touched[x.id], t > .now, let mine = devices.first(where: { $0.id == x.id }) { x.on = mine.on; x.level = mine.level; x.warmth = mine.warmth; x.goal = mine.goal }
                return x
            }
            m += s.moods.map { Mood(id: tag + $0.id, name: $0.name) }; c += s.lenses.map { Lens(id: tag + $0.id, name: $0.name) }
        }
        if d != devices { devices = d }; if m != moods { moods = m }; if c != lenses { lenses = c }
    }
    static func split(_ id: String) -> (Link, String)? {
        guard let i = id.firstIndex(of: "/"), let l = Link(rawValue: String(id[..<i])) else { return nil }
        return (l, String(id[id.index(after: i)...]))
    }

    /// The screen changes at once. The device is told a moment later, with fast drags folded into one order.
    func send(_ order: Order, to id: String) {
        guard let i = devices.firstIndex(where: { $0.id == id }), let (link, raw) = Self.split(id) else { return }
        var quick = false
        switch order {
        case .on(let v): devices[i].on = v; quick = true; if devices[i].kind == .cover { devices[i].level = v ? 1 : 0 } else if v, devices[i].level == 0 { devices[i].level = 1 }
        case .level(let v): devices[i].on = v > 0.005; if v > 0.005 { devices[i].level = v }
        case .warmth(let v): devices[i].warmth = v
        case .goal(let v): devices[i].goal = v
        }
        touched[id] = .now.addingTimeInterval(3)
        let name = devices[i].name, delay = quick ? 0 : 150
        pending[id]?.cancel()
        pending[id] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(delay)); if Task.isCancelled { return }
            do { try await self?.sources[link]?.perform(order, on: raw) } catch { self?.touched[id] = nil; self?.notice = "\(name) didn’t respond"; self?.gather() }
            try? await Task.sleep(for: .seconds(3.2)); if !Task.isCancelled { self?.gather() }
        }
    }
    func start(_ m: Mood) {
        guard let (link, raw) = Self.split(m.id) else { return }
        Task { do { try await sources[link]?.start(mood: raw); notice = m.name } catch { notice = "\(m.name) couldn’t start" } }
    }
    func nudge(_ d: Device, by n: Double) {
        guard let g = d.goal else { return }
        if !d.on { send(.on(true), to: d.id) }
        send(.goal(min(32, max(7, Degrees.celsius(Double(Degrees.local(g)) + n)))), to: d.id)
    }
    func lightsOff() { lights.filter(\.on).forEach { send(.on(false), to: $0.id) } }

    /// Opening a door always asks for Face ID or the passcode. Guests can only close and lock.
    func press(_ d: Device, guest: Bool) {
        let opens = (d.kind == .lock && d.on) || (d.kind == .door && !d.on)
        guard opens else { Feel.play(d.lit && d.kind != .lock ? .off : .on); send(.on(!d.on), to: d.id); return }
        Feel.play(.tap)
        if guest { notice = "Guests can’t open \(d.name)"; return }
        Task {
            let check = LAContext()
            do { if try await check.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Open \(d.name)") { Feel.play(.hold); send(.on(!d.on), to: d.id) } }
            catch { if (error as? LAError)?.code == .passcodeNotSet { notice = "Set a passcode on this device first" } }
        }
    }
}

@MainActor final class SampleHouse: Source {
    var update: () -> Void = {}
    let note = "Sample devices"
    let lenses: [Lens] = []
    let moods = ["Good Morning", "Movie Time", "Good Night"].map { Mood(id: $0, name: $0) }
    var devices = [
        Device(id: "climate", name: "Thermostat", room: "Hallway", kind: .climate, on: true, goal: 20.6, inside: 20),
        Device(id: "ceiling", name: "Ceiling Light", room: "Living Room", kind: .light, on: true, level: 0.7, warmth: 0.3),
        Device(id: "counter", name: "Counter", room: "Kitchen", kind: .light, on: true, level: 0.9, warmth: 0.6),
        Device(id: "bedside", name: "Bedside Lamp", room: "Bedroom", kind: .light, on: false, level: 0.4, warmth: 0.1),
        Device(id: "front", name: "Front Door", room: "Entry", kind: .lock, on: true),
        Device(id: "curtains", name: "Curtains", room: "Living Room", kind: .cover, on: false, level: 0),
        Device(id: "air", name: "Air Purifier", room: "Bedroom", kind: .purifier, on: true, level: 0.5),
        Device(id: "kettle", name: "Kettle", room: "Kitchen", kind: .plug, on: false),
    ]
    func begin() { update() }
    func end() {}
    func perform(_ order: Order, on id: String) async throws {
        guard let i = devices.firstIndex(where: { $0.id == id }) else { return }
        switch order { case .on(let v): devices[i].on = v; if devices[i].kind == .cover { devices[i].level = v ? 1 : 0 }; case .level(let v): devices[i].on = v > 0; if v > 0 { devices[i].level = v }; case .warmth(let v): devices[i].warmth = v; case .goal(let v): devices[i].goal = v }
        update()
    }
    func start(mood: String) async throws {
        for i in devices.indices {
            if devices[i].kind == .light { devices[i].on = mood == "Good Morning" || (mood == "Movie Time" && devices[i].id == "ceiling"); if devices[i].on { devices[i].level = mood == "Movie Time" ? 0.12 : 0.85 } }
            if devices[i].kind == .cover { devices[i].on = mood == "Good Morning"; devices[i].level = devices[i].on ? 1 : 0 }
            if devices[i].kind == .lock, mood == "Good Night" { devices[i].on = true }
        }
        update()
    }
}
