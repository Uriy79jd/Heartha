import Foundation

/// Talks to Home Assistant over its live connection. Xiaomi's own integration puts Xiaomi Home devices there.
@MainActor final class HomeAssistantBackend: HomeBackend {
    let title = "Home Assistant"
    var state = "Connecting"
    var isReady = false
    var changed: (() -> Void)?
    var devices: [Device] = []
    var scenes: [HomeScene] = []
    var cameras: [HomeCamera] = []
    let base: URL?
    let token: String
    private var socket: URLSessionWebSocketTask?
    private var loop: Task<Void, Never>?
    private var nextID = 1
    private var waiting: [Int: CheckedContinuation<Any?, any Error>] = [:]
    private var states: [String: [String: Any]] = [:]
    private var rooms: [String: String] = [:]
    private var makers: [String: String] = [:]
    private var hidden = Set<String>()
    private var usesF = false
    private var redraw: Task<Void, Never>?

    enum Fail: Error { case address, auth, closed, refused(String) }

    init(address: String, token: String) {
        base = Self.url(address); self.token = token
    }
    static func url(_ s: String) -> URL? {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasSuffix("/") { t.removeLast() }
        if t.isEmpty { return nil }
        if !t.contains("://") { t = "http://" + t }
        guard var c = URLComponents(string: t), c.host != nil else { return nil }
        if c.port == nil, c.scheme == "http" { c.port = 8123 }
        return c.url
    }

    func start() {
        guard base != nil else { state = "That address doesn’t look right"; changed?(); return }
        loop = Task { [weak self] in
            var pause = 1.0
            while !Task.isCancelled {
                do { try await self?.session(); pause = 1 } catch Fail.auth {
                    self?.note("The token was refused", false); return
                } catch { if self == nil || Task.isCancelled { return }; self?.note("Can’t reach Home Assistant, trying again", false) }
                try? await Task.sleep(for: .seconds(pause)); pause = min(30, pause * 2)
            }
        }
    }
    func stop() { loop?.cancel(); socket?.cancel(with: .goingAway, reason: nil); fail(Fail.closed) }
    private func note(_ s: String, _ ok: Bool) { state = s; isReady = ok; changed?() }
    private func fail(_ e: any Error) { let w = waiting; waiting = [:]; w.values.forEach { $0.resume(throwing: e) } }

    private func session() async throws {
        guard let base, var c = URLComponents(url: base, resolvingAgainstBaseURL: false) else { throw Fail.address }
        c.scheme = c.scheme == "https" ? "wss" : "ws"; c.path += "/api/websocket"
        guard let u = c.url else { throw Fail.address }
        let s = URLSession.shared.webSocketTask(with: u)
        s.maximumMessageSize = 32 * 1024 * 1024
        socket = s; s.resume()
        defer { s.cancel(with: .goingAway, reason: nil); fail(Fail.closed) }
        nextID = 1
        while true {
            let m = try await read(s)
            let t = m["type"] as? String
            if t == "auth_required" { try await write(["type": "auth", "access_token": token]) }
            if t == "auth_invalid" { throw Fail.auth }
            if t == "auth_ok" { break }
        }
        let boot = Task { [weak self] in try await self?.load() }
        defer { boot.cancel() }
        while !Task.isCancelled {
            let m = try await read(s)
            if let id = m["id"] as? Int, m["type"] as? String == "result", let w = waiting.removeValue(forKey: id) {
                if m["success"] as? Bool == true { w.resume(returning: m["result"]) }
                else { w.resume(throwing: Fail.refused((m["error"] as? [String: Any])?["message"] as? String ?? "")) }
            } else if m["type"] as? String == "event", let e = m["event"] as? [String: Any], let d = e["data"] as? [String: Any], let id = d["entity_id"] as? String {
                states[id] = d["new_state"] as? [String: Any]
                soon()
            }
        }
    }
    private func read(_ s: URLSessionWebSocketTask) async throws -> [String: Any] {
        let data: Data = switch try await s.receive() { case .string(let t): Data(t.utf8); case .data(let d): d; @unknown default: Data() }
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
    private func write(_ o: [String: Any]) async throws {
        guard let socket else { throw Fail.closed }
        let d = try JSONSerialization.data(withJSONObject: o)
        try await socket.send(.string(String(decoding: d, as: UTF8.self)))
    }
    private func ask(_ o: [String: Any]) async throws -> Any? {
        let id = nextID; nextID += 1
        var m = o; m["id"] = id
        let text = String(decoding: try JSONSerialization.data(withJSONObject: m), as: UTF8.self)
        guard let socket else { throw Fail.closed }
        return try await withCheckedThrowingContinuation { k in
            waiting[id] = k
            Task { [weak self] in
                do { try await socket.send(.string(text)) } catch { self?.waiting.removeValue(forKey: id)?.resume(throwing: error) }
            }
        }
    }
    private func load() async throws {
        let cfg = try? await ask(["type": "get_config"]) as? [String: Any]
        usesF = ((cfg?["unit_system"] as? [String: Any])?["temperature"] as? String)?.contains("F") ?? false
        let areas = (try? await ask(["type": "config/area_registry/list"])) as? [[String: Any]] ?? []
        let devs = (try? await ask(["type": "config/device_registry/list"])) as? [[String: Any]] ?? []
        let ents = (try? await ask(["type": "config/entity_registry/list"])) as? [[String: Any]] ?? []
        var areaName: [String: String] = [:], devArea: [String: String] = [:], devMaker: [String: String] = [:]
        for a in areas { if let i = a["area_id"] as? String { areaName[i] = a["name"] as? String } }
        for d in devs { if let i = d["id"] as? String { devArea[i] = d["area_id"] as? String; devMaker[i] = d["manufacturer"] as? String } }
        for e in ents {
            guard let i = e["entity_id"] as? String else { continue }
            let dev = e["device_id"] as? String ?? ""
            if let a = e["area_id"] as? String ?? devArea[dev] { rooms[i] = areaName[a] }
            makers[i] = (e["platform"] as? String ?? "").hasPrefix("xiaomi") ? "Xiaomi" : devMaker[dev]
            if e["hidden_by"] is String || e["entity_category"] is String { hidden.insert(i) }
        }
        let all = try await ask(["type": "get_states"]) as? [[String: Any]] ?? []
        states = Dictionary(all.compactMap { s in (s["entity_id"] as? String).map { ($0, s) } }, uniquingKeysWith: { $1 })
        _ = try await ask(["type": "subscribe_events", "event_type": "state_changed"])
        rebuild()
    }
    private func soon() {
        guard redraw == nil else { return }
        redraw = Task { [weak self] in try? await Task.sleep(for: .milliseconds(120)); self?.redraw = nil; self?.rebuild() }
    }
    private func rebuild() {
        var out: [Device] = [], sc: [HomeScene] = [], cm: [HomeCamera] = []
        for (id, s) in states.sorted(by: { $0.key < $1.key }) where !hidden.contains(id) {
            let dom = String(id.prefix { $0 != "." }), v = s["state"] as? String ?? "", a = s["attributes"] as? [String: Any] ?? [:]
            func n(_ k: String) -> Double? { (a[k] as? NSNumber)?.doubleValue }
            let name = a["friendly_name"] as? String ?? id
            let modes = a["supported_color_modes"] as? [String] ?? []
            func c(_ t: Double?) -> Double? { t.map { usesF ? ($0 - 32) * 5 / 9 : $0 } }
            var d = Device(id: id, name: name, room: rooms[id] ?? "Home", kind: .outlet, isOn: v == "on")
            d.reachable = v != "unavailable" && v != "unknown"; d.maker = makers[id]
            switch dom {
            case "scene": sc.append(.init(id: id, name: name)); continue
            case "camera": cm.append(.init(id: id, name: name)); continue
            case "light":
                d.kind = .light
                if !modes.isEmpty, modes != ["onoff"] { d.level = n("brightness").map { $0 / 255 } ?? 1 }
                if modes.contains("color_temp") {
                    let lo = n("min_color_temp_kelvin") ?? 2700, hi = n("max_color_temp_kelvin") ?? 6500
                    d.warmth = hi > lo ? ((n("color_temp_kelvin") ?? lo) - lo) / (hi - lo) : nil
                }
            case "switch": d.kind = .outlet
            case "fan": d.kind = (makers[id] == "Xiaomi" && name.lowercased().contains("purif")) ? .purifier : .fan; d.level = n("percentage").map { $0 / 100 }
            case "lock": d.kind = .lock; d.isOn = v == "locked"
            case "climate": d.kind = .thermostat; d.isOn = v != "off" && d.reachable; d.target = c(n("temperature")); d.current = c(n("current_temperature"))
            case "cover":
                d.kind = .cover; d.isOn = v == "open" || v == "opening"; d.level = n("current_position").map { $0 / 100 }
                d.secure = ["garage", "door", "gate"].contains(a["device_class"] as? String ?? "")
            case "vacuum": d.kind = .vacuum; d.isOn = v == "cleaning"
            default: continue
            }
            out.append(d)
        }
        devices = out; scenes = sc; cameras = cm
        let x = out.filter { $0.maker?.localizedCaseInsensitiveContains("xiaomi") ?? false }.count
        note("\(out.count) device\(out.count == 1 ? "" : "s")" + (x > 0 ? ", \(x) from Xiaomi" : ""), true)
    }
    private func call(_ dom: String, _ svc: String, _ id: String, _ data: [String: Any] = [:]) async throws {
        _ = try await ask(["type": "call_service", "domain": dom, "service": svc, "service_data": data, "target": ["entity_id": id]])
    }
    func send(_ c: DeviceCommand, to id: String) async throws {
        let dom = String(id.prefix { $0 != "." }), a = states[id]?["attributes"] as? [String: Any] ?? [:]
        switch c {
        case .on(let v):
            switch dom {
            case "lock": try await call(dom, v ? "lock" : "unlock", id)
            case "cover": try await call(dom, v ? "open_cover" : "close_cover", id)
            case "vacuum": try await call(dom, v ? "start" : "return_to_base", id)
            case "climate":
                let modes = a["hvac_modes"] as? [String] ?? []
                let m = v ? (["heat", "auto", "heat_cool", "cool"].first { modes.contains($0) } ?? "heat") : "off"
                try await call(dom, "set_hvac_mode", id, ["hvac_mode": m])
            default: try await call(dom, v ? "turn_on" : "turn_off", id)
            }
        case .level(let v):
            switch dom {
            case "cover": try await call(dom, "set_cover_position", id, ["position": Int((v * 100).rounded())])
            case "fan": try await call(dom, "set_percentage", id, ["percentage": Int((v * 100).rounded())])
            default:
                if v <= 0.004 { try await call(dom, "turn_off", id) } else { try await call(dom, "turn_on", id, ["brightness_pct": max(1, Int((v * 100).rounded()))]) }
            }
        case .warmth(let v):
            let lo = (a["min_color_temp_kelvin"] as? NSNumber)?.doubleValue ?? 2700, hi = (a["max_color_temp_kelvin"] as? NSNumber)?.doubleValue ?? 6500
            try await call(dom, "turn_on", id, ["color_temp_kelvin": Int(lo + v * (hi - lo))])
        case .target(let v): try await call(dom, "set_temperature", id, ["temperature": usesF ? (v * 9 / 5 + 32).rounded() : (v * 2).rounded() / 2])
        }
    }
    func run(_ scene: String) async throws { try await call("scene", "turn_on", scene) }

    func snapshot(_ id: String) async -> Data? {
        guard let base else { return nil }
        var r = URLRequest(url: base.appending(path: "api/camera_proxy/\(id)")); r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (d, x) = try? await URLSession.shared.data(for: r), (x as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return d
    }
}
