import Foundation

/// A live link to Home Assistant, where Xiaomi's own integration puts Xiaomi Home devices.
@MainActor final class HomeAssistant: Source {
    private(set) var devices: [Device] = []
    private(set) var moods: [Mood] = []
    private(set) var lenses: [Lens] = []
    private(set) var note = "Connecting to Home Assistant"
    var update: () -> Void = {}
    typealias Object = [String: Any]
    private let server: URL?
    private let token: String
    private var wire: URLSessionWebSocketTask?
    private var life: Task<Void, Never>?
    private var count = 0
    private var asked: [Int: CheckedContinuation<Any?, any Error>] = [:]
    private var entities: [String: Object] = [:]
    private var rooms: [String: String] = [:]
    private var makers: [String: String] = [:]
    private var skip: Set<String> = []
    private var imperial = false
    private var waiting = false
    private enum Trouble: Error { case address, refused, closed, failed }

    init(_ address: String, _ token: String) { server = Self.parse(address); self.token = token }
    static func parse(_ text: String) -> URL? {
        let t = text.trimmingCharacters(in: CharacterSet(charactersIn: "/ \n\t")); guard !t.isEmpty else { return nil }
        guard var c = URLComponents(string: t.contains("://") ? t : "http://" + t), c.host?.isEmpty == false else { return nil }
        if c.scheme == "http", c.port == nil { c.port = 8123 }
        return c.url
    }
    func begin() {
        life = Task { [weak self] in
            var pause = 1
            while !Task.isCancelled {
                do { try await self?.live(); pause = 1 }
                catch Trouble.refused { self?.say("Home Assistant refused the token"); return }
                catch Trouble.address { self?.say("That address doesn’t look right"); return }
                catch { if Task.isCancelled { return }; self?.say("Can’t reach Home Assistant. Trying again") }
                try? await Task.sleep(for: .seconds(pause)); pause = min(30, pause * 2)
            }
        }
    }
    func end() { life?.cancel(); wire?.cancel(with: .goingAway, reason: nil); release() }
    private func say(_ s: String) { note = s; update() }
    private func release() { let all = asked; asked = [:]; all.values.forEach { $0.resume(throwing: Trouble.closed) } }

    private func live() async throws {
        guard let server, var c = URLComponents(url: server, resolvingAgainstBaseURL: false) else { throw Trouble.address }
        c.scheme = c.scheme == "https" ? "wss" : "ws"; c.path += "/api/websocket"
        guard let url = c.url else { throw Trouble.address }
        let w = URLSession.shared.webSocketTask(with: url); w.maximumMessageSize = 1 << 25; wire = w; count = 0; w.resume()
        defer { w.cancel(with: .goingAway, reason: nil); release() }
        while true {
            let m = try await receive(w)
            switch m["type"] as? String {
            case "auth_required": try await w.send(.string(Self.text(["type": "auth", "access_token": token])))
            case "auth_invalid": throw Trouble.refused
            case "auth_ok":
                let setup = Task { try await self.fill() }; defer { setup.cancel() }
                while true { handle(try await receive(w)) }
            default: break
            }
        }
    }
    private func receive(_ w: URLSessionWebSocketTask) async throws -> Object {
        let raw: Data
        switch try await w.receive() { case .string(let s): raw = Data(s.utf8); case .data(let d): raw = d; @unknown default: raw = Data() }
        return try JSONSerialization.jsonObject(with: raw) as? Object ?? [:]
    }
    private static func text(_ o: Object) throws -> String { String(decoding: try JSONSerialization.data(withJSONObject: o), as: UTF8.self) }
    private func handle(_ m: Object) {
        if m["type"] as? String == "result", let id = m["id"] as? Int, let k = asked.removeValue(forKey: id) {
            if m["success"] as? Bool == true { k.resume(returning: m["result"]) } else { k.resume(throwing: Trouble.failed) }
        } else if let data = (m["event"] as? Object)?["data"] as? Object, let id = data["entity_id"] as? String {
            entities[id] = data["new_state"] as? Object
            guard !waiting else { return }; waiting = true
            Task { try? await Task.sleep(for: .milliseconds(100)); waiting = false; read() }
        }
    }
    private func ask(_ type: String, _ more: Object = [:]) async throws -> Any? {
        guard let wire else { throw Trouble.closed }
        count += 1; let id = count
        let message = try Self.text(more.merging(["id": id, "type": type]) { $1 })
        return try await withCheckedThrowingContinuation { k in
            asked[id] = k
            Task { do { try await wire.send(.string(message)) } catch { asked.removeValue(forKey: id)?.resume(throwing: error) } }
        }
    }
    private func list(_ type: String) async -> [Object] { (try? await ask(type)) as? [Object] ?? [] }
    private func fill() async throws {
        let units = ((try? await ask("get_config")) as? Object)?["unit_system"] as? Object
        imperial = (units?["temperature"] as? String)?.hasSuffix("F") ?? false
        let areas = await list("config/area_registry/list"), hardware = await list("config/device_registry/list"), registry = await list("config/entity_registry/list")
        let areaName = Dictionary(areas.map { ($0["area_id"] as? String ?? "", $0["name"] as? String ?? "") }) { a, _ in a }
        let unit = Dictionary(hardware.map { ($0["id"] as? String ?? "", $0) }) { a, _ in a }
        for e in registry {
            guard let id = e["entity_id"] as? String else { continue }
            let h = unit[e["device_id"] as? String ?? ""]
            if let area = e["area_id"] as? String ?? h?["area_id"] as? String { rooms[id] = areaName[area] }
            makers[id] = (e["platform"] as? String ?? "").hasPrefix("xiaomi") ? "Xiaomi" : h?["manufacturer"] as? String
            if e["hidden_by"] is String || e["entity_category"] is String { skip.insert(id) }
        }
        let all = await list("get_states")
        entities = Dictionary(all.map { ($0["entity_id"] as? String ?? "", $0) }) { a, _ in a }
        _ = try await ask("subscribe_events", ["event_type": "state_changed"])
        read()
    }

    private func read() {
        var found: [Device] = [], scenes: [Mood] = [], eyes: [Lens] = []
        for (id, e) in entities where !id.isEmpty && !skip.contains(id) {
            let state = e["state"] as? String ?? "", a = e["attributes"] as? Object ?? [:], domain = String(id.prefix { $0 != "." })
            func n(_ key: String) -> Double? { (a[key] as? NSNumber)?.doubleValue }
            func celsius(_ key: String) -> Double? { n(key).map { imperial ? ($0 - 32) * 5 / 9 : $0 } }
            let name = a["friendly_name"] as? String ?? id
            var d = Device(id: id, name: name, room: rooms[id] ?? "Home", kind: .plug, on: state == "on")
            d.maker = makers[id]; d.answering = state != "unavailable" && state != "unknown"
            switch domain {
            case "scene": scenes.append(Mood(id: id, name: name)); continue
            case "camera": eyes.append(Lens(id: id, name: name)); continue
            case "switch": break
            case "light":
                d.kind = .light; let modes = a["supported_color_modes"] as? [String] ?? []
                if !modes.isEmpty, modes != ["onoff"] { d.level = n("brightness").map { $0 / 255 } ?? 1 }
                if modes.contains("color_temp") { let lo = n("min_color_temp_kelvin") ?? 2700, hi = n("max_color_temp_kelvin") ?? 6500; d.warmth = ((n("color_temp_kelvin") ?? lo) - lo) / max(1, hi - lo) }
            case "fan": d.kind = name.lowercased().contains("purif") ? .purifier : .fan; d.level = n("percentage").map { $0 / 100 }
            case "lock": d.kind = .lock; d.on = state == "locked"
            case "climate": d.kind = .climate; d.on = d.answering && state != "off"; d.goal = celsius("temperature"); d.inside = celsius("current_temperature")
            case "cover":
                d.kind = ["garage", "door", "gate"].contains(a["device_class"] as? String ?? "") ? .door : .cover
                d.on = state == "open" || state == "opening"; if d.kind == .cover { d.level = n("current_position").map { $0 / 100 } }
            case "vacuum": d.kind = .vacuum; d.on = state == "cleaning"
            default: continue
            }
            found.append(d)
        }
        devices = found.sorted { ($0.room, $0.name) < ($1.room, $1.name) }; moods = scenes.sorted { $0.name < $1.name }; lenses = eyes.sorted { $0.name < $1.name }
        let mine = found.filter { $0.maker?.localizedCaseInsensitiveContains("xiaomi") == true }.count
        say("\(found.count) devices" + (mine > 0 ? ", \(mine) from Xiaomi" : ""))
    }

    private func call(_ service: String, _ id: String, _ data: Object = [:]) async throws {
        _ = try await ask("call_service", ["domain": String(id.prefix { $0 != "." }), "service": service, "service_data": data, "target": ["entity_id": id]])
    }
    func perform(_ order: Order, on id: String) async throws {
        let domain = String(id.prefix { $0 != "." }), a = entities[id]?["attributes"] as? Object ?? [:]
        switch order {
        case .on(let v):
            switch domain {
            case "lock": try await call(v ? "lock" : "unlock", id)
            case "cover": try await call(v ? "open_cover" : "close_cover", id)
            case "vacuum": try await call(v ? "start" : "return_to_base", id)
            case "climate":
                let can = a["hvac_modes"] as? [String] ?? []
                try await call("set_hvac_mode", id, ["hvac_mode": v ? ["heat", "auto", "heat_cool", "cool"].first(where: can.contains) ?? "heat" : "off"])
            default: try await call(v ? "turn_on" : "turn_off", id)
            }
        case .level(let v):
            let p = Int((v * 100).rounded())
            if domain == "cover" { try await call("set_cover_position", id, ["position": p]) }
            else if domain == "fan" { try await call("set_percentage", id, ["percentage": p]) }
            else if v < 0.005 { try await call("turn_off", id) }
            else { try await call("turn_on", id, ["brightness_pct": max(1, p)]) }
        case .warmth(let v):
            let lo = (a["min_color_temp_kelvin"] as? NSNumber)?.doubleValue ?? 2700, hi = (a["max_color_temp_kelvin"] as? NSNumber)?.doubleValue ?? 6500
            try await call("turn_on", id, ["color_temp_kelvin": Int(lo + v * (hi - lo))])
        case .goal(let v): try await call("set_temperature", id, ["temperature": imperial ? (v * 9 / 5 + 32).rounded() : (v * 2).rounded() / 2])
        }
    }
    func start(mood id: String) async throws { try await call("turn_on", id) }
    func picture(_ id: String) async -> Data? {
        guard let server else { return nil }
        var r = URLRequest(url: server.appending(path: "api/camera_proxy/\(id)")); r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        guard let (data, answer) = try? await URLSession.shared.data(for: r), (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}
