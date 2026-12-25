import SwiftUI
import LocalAuthentication

enum DeviceCommand { case on(Bool), level(Double), warmth(Double), target(Double) }

@MainActor protocol HomeBackend: AnyObject {
    var title: String { get }
    var state: String { get }
    var isReady: Bool { get }
    var devices: [Device] { get }
    var scenes: [HomeScene] { get }
    var cameras: [HomeCamera] { get }
    var changed: (() -> Void)? { get set }
    func start()
    func stop()
    func send(_ c: DeviceCommand, to id: String) async throws
    func run(_ scene: String) async throws
}

/// One list of devices for every source: Apple Home, Home Assistant (Xiaomi) and the samples.
@MainActor @Observable final class HomeStore {
    var devices: [Device] = []
    var scenes: [HomeScene] = []
    var cameras: [HomeCamera] = []
    var status: [String: String] = [:]
    var ready: Set<String> = []
    var message: String?
    private var backends: [String: any HomeBackend] = [:]
    private var held: [String: Date] = [:]
    private var sending: [String: Task<Void, Never>] = [:]

    var lightsOn: Int { devices.filter { $0.kind == .light && $0.isOn }.count }
    var rooms: [String] { var seen = Set<String>(); return devices.map(\.room).filter { seen.insert($0).inserted } }
    var summary: String {
        var p: [String] = []
        if devices.contains(where: { $0.kind == .light }) { p.append(lightsOn == 0 ? "Lights off" : "\(lightsOn) light\(lightsOn == 1 ? "" : "s") on") }
        let open = devices.filter { ($0.kind == .lock && !$0.isOn) || ($0.secure && $0.kind == .cover && $0.isOn) }
        if let f = open.first { p.append("\(f.name) \(f.kind == .lock ? "unlocked" : "open")") } else if devices.contains(where: { $0.kind == .lock }) { p.append("Locked") }
        return p.isEmpty ? "No devices yet" : p.joined(separator: ", ")
    }
    func backend(_ k: String) -> (any HomeBackend)? { backends[k] }

    func configure(_ p: Prefs) {
        set("apple", on: p.s.useHomeKit) { HomeKitBackend() }
        let token = Keychain.token ?? ""
        backends["ha"]?.stop(); backends["ha"] = nil
        set("ha", on: !p.s.haURL.isEmpty && !token.isEmpty) { HomeAssistantBackend(address: p.s.haURL, token: token) }
        set("demo", on: p.s.demo) { DemoBackend() }
        merge()
    }
    private func set(_ k: String, on: Bool, make: () -> any HomeBackend) {
        if on, backends[k] == nil {
            let b = make(); backends[k] = b
            b.changed = { [weak self] in self?.merge() }
            b.start()
        } else if !on { backends[k]?.stop(); backends[k] = nil; status[k] = nil; ready.remove(k) }
    }
    private func merge() {
        var all: [Device] = [], sc: [HomeScene] = [], cm: [HomeCamera] = []
        let now = Date()
        for k in ["apple", "ha", "demo"] {
            guard let b = backends[k] else { continue }
            status[k] = b.state
            if b.isReady { ready.insert(k) } else { ready.remove(k) }
            for var d in b.devices {
                // Keep what the finger just did until the device has had time to answer.
                if let h = held[k + "|" + d.id], h > now, let mine = devices.first(where: { $0.id == k + "|" + d.id }) {
                    d.isOn = mine.isOn; d.level = mine.level; d.warmth = mine.warmth; d.target = mine.target
                }
                all.append(Device(id: k + "|" + d.id, name: d.name, room: d.room, kind: d.kind, isOn: d.isOn, level: d.level, warmth: d.warmth, target: d.target, current: d.current, secure: d.secure, reachable: d.reachable, maker: d.maker))
            }
            sc += b.scenes.map { HomeScene(id: k + "|" + $0.id, name: $0.name) }
            cm += b.cameras.map { HomeCamera(id: k + "|" + $0.id, name: $0.name) }
        }
        let rank = Dictionary(uniqueKeysWithValues: rooms.enumerated().map { ($1, $0) })
        all.sort { a, b in
            let x = rank[a.room] ?? 999, y = rank[b.room] ?? 999
            return x != y ? x < y : (a.room != b.room ? a.room < b.room : false)
        }
        if all != devices { devices = all }
        if sc != scenes { scenes = sc }
        if cm != cameras { cameras = cm }
    }
    private func split(_ id: String) -> (String, String) {
        let i = id.firstIndex(of: "|") ?? id.startIndex
        return (String(id[..<i]), String(id[id.index(after: i)...]))
    }

    /// Changes the screen first, then the device. Fast slider moves are folded into one command.
    func send(_ c: DeviceCommand, to id: String) {
        guard let i = devices.firstIndex(where: { $0.id == id }) else { return }
        switch c {
        case .on(let v):
            devices[i].isOn = v
            if v, let l = devices[i].level, l <= 0 { devices[i].level = 1 }
        case .level(let v): devices[i].isOn = v > 0.004; if v > 0.004 { devices[i].level = v }
        case .warmth(let v): devices[i].warmth = v
        case .target(let v): devices[i].target = v
        }
        held[id] = Date().addingTimeInterval(3)
        let (k, raw) = split(id), name = devices[i].name
        let wait: Int = if case .on = c { 0 } else { 160 }
        sending[id]?.cancel()
        sending[id] = Task { [weak self] in
            if wait > 0 { try? await Task.sleep(for: .milliseconds(wait)) }
            if Task.isCancelled { return }
            do { try await self?.backends[k]?.send(c, to: raw) } catch {
                self?.held[id] = nil; self?.message = "\(name) didn’t respond"; self?.merge()
            }
            try? await Task.sleep(for: .seconds(3.2))
            if !Task.isCancelled { self?.merge() }
        }
    }
    func run(_ s: HomeScene) {
        let (k, raw) = split(s.id)
        Task { do { try await backends[k]?.run(raw) } catch { message = "\(s.name) couldn’t run" } }
    }
    /// One degree up or down, as shown on screen.
    func nudge(_ d: Device, _ n: Double) {
        guard let t = d.target else { return }
        if !d.isOn { send(.on(true), to: d.id) }
        send(.target(min(32, max(7, Temp.celsius(Double(Temp.shown(t)) + n)))), to: d.id)
    }
    func allLights(_ on: Bool) { for d in devices where d.kind == .light && d.isOn != on { send(.on(on), to: d.id) } }

    /// Taps on a tile. Doors open only after Face ID or the passcode.
    func toggle(_ d: Device, guest: Bool) {
        let opening = (d.kind == .lock && d.isOn) || (d.secure && !d.isOn)
        guard opening else { Touch.shared.play(d.isOn && d.kind != .lock ? .off : .on); send(.on(!d.isOn), to: d.id); return }
        Touch.shared.play(.tap)
        if guest { message = "Guests can’t open \(d.name)"; return }
        Task {
            let c = LAContext()
            do {
                if try await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Open \(d.name)") { Touch.shared.play(.hold); send(.on(!d.isOn), to: d.id) }
            } catch {
                if (error as? LAError)?.code == .passcodeNotSet { message = "Set a passcode on this device to open doors" }
            }
        }
    }
}

@MainActor final class DemoBackend: HomeBackend {
    let title = "Samples"; var state = "Sample devices"; var isReady = true
    var changed: (() -> Void)?
    var cameras: [HomeCamera] = []
    var scenes = ["Good Morning", "Arrive Home", "Movie Time", "Good Night"].map { HomeScene(id: $0, name: $0) }
    var devices = [
        Device(id: "1", name: "Ceiling Light", room: "Living Room", kind: .light, isOn: true, level: 0.7, warmth: 0.3),
        Device(id: "2", name: "Thermostat", room: "Living Room", kind: .thermostat, isOn: true, target: 20.6, current: 20),
        Device(id: "3", name: "Curtains", room: "Living Room", kind: .cover, isOn: false, level: 0),
        Device(id: "4", name: "Counter Lights", room: "Kitchen", kind: .light, isOn: true, level: 0.9, warmth: 0.6),
        Device(id: "5", name: "Kettle", room: "Kitchen", kind: .outlet, isOn: false),
        Device(id: "6", name: "Bedside Lamp", room: "Bedroom", kind: .light, isOn: false, level: 0.4, warmth: 0.1),
        Device(id: "7", name: "Air Purifier", room: "Bedroom", kind: .purifier, isOn: true, level: 0.5),
        Device(id: "8", name: "Front Door", room: "Entry", kind: .lock, isOn: true),
        Device(id: "9", name: "Porch Light", room: "Entry", kind: .light, isOn: false, level: 1),
    ]
    func start() { changed?() }
    func stop() {}
    func send(_ c: DeviceCommand, to id: String) async throws {
        guard let i = devices.firstIndex(where: { $0.id == id }) else { return }
        switch c {
        case .on(let v): devices[i].isOn = v; if devices[i].kind == .cover { devices[i].level = v ? 1 : 0 }
        case .level(let v): devices[i].isOn = v > 0; if v > 0 { devices[i].level = v }
        case .warmth(let v): devices[i].warmth = v
        case .target(let v): devices[i].target = v
        }
        changed?()
    }
    func run(_ s: String) async throws {
        for i in devices.indices {
            switch devices[i].kind {
            case .light: devices[i].isOn = s == "Arrive Home" || s == "Good Morning" || (s == "Movie Time" && i == 0); if s == "Movie Time" { devices[i].level = 0.15 } else if devices[i].isOn { devices[i].level = 0.85 }
            case .lock: if s == "Good Night" { devices[i].isOn = true }
            case .cover: devices[i].isOn = s == "Good Morning"; devices[i].level = devices[i].isOn ? 1 : 0
            default: break
            }
        }
        changed?()
    }
}
