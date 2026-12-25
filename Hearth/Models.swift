import SwiftUI
import Security

enum DeviceKind: String { case light, outlet, fan, lock, thermostat, cover, purifier, vacuum }

struct Device: Identifiable, Equatable {
    let id: String
    var name: String
    var room: String
    var kind: DeviceKind
    /// Locks: true means locked. Covers: true means open.
    var isOn: Bool
    /// 0...1, nil when the device has no level.
    var level: Double?
    /// Warm (0) to cool (1), nil when unsupported.
    var warmth: Double?
    /// Celsius.
    var target: Double?
    var current: Double?
    /// Garage doors and gates need Face ID, like locks.
    var secure = false
    var reachable = true
    var maker: String?

    var isActive: Bool { kind == .lock ? !isOn : isOn }

    var symbol: String {
        switch kind {
        case .light: isOn ? "lightbulb.fill" : "lightbulb"
        case .outlet: "powerplug.fill"
        case .fan: "fan.fill"
        case .lock: isOn ? "lock.fill" : "lock.open.fill"
        case .thermostat: "thermometer.medium"
        case .cover: secure ? (isOn ? "door.garage.open" : "door.garage.closed") : (isOn ? "curtains.open" : "curtains.closed")
        case .purifier: "air.purifier.fill"
        case .vacuum: "robotic.vacuum.fill"
        }
    }
    var tint: Color {
        switch kind {
        case .light: .yellow
        case .outlet: .green
        case .fan, .purifier: .cyan
        case .lock: isOn ? .teal : .red
        case .thermostat: .orange
        case .cover: .indigo
        case .vacuum: .mint
        }
    }
    var status: String {
        if !reachable { return "No response" }
        switch kind {
        case .lock: return isOn ? "Locked" : "Unlocked"
        case .cover: return isOn ? (level.map { $0 < 0.99 ? "\(Int($0 * 100))% open" : "Open" } ?? "Open") : "Closed"
        case .thermostat: return isOn ? (current.map { "\(Temp.text($0)) now" } ?? "On") : "Off"
        case .vacuum: return isOn ? "Cleaning" : "Docked"
        default:
            if let level, isOn { return "\(max(1, Int((level * 100).rounded())))%" }
            return isOn ? "On" : "Off"
        }
    }
}

struct HomeScene: Identifiable, Equatable {
    let id: String
    var name: String
    var symbol: String {
        let n = name.lowercased()
        if n.contains("night") || n.contains("sleep") || n.contains("bed") { return "moon.fill" }
        if n.contains("morning") || n.contains("wake") { return "sun.horizon.fill" }
        if n.contains("movie") || n.contains("tv") || n.contains("film") { return "film.fill" }
        if n.contains("arrive") || n.contains("home") { return "house.fill" }
        if n.contains("leave") || n.contains("away") { return "figure.walk.departure" }
        if n.contains("dinner") || n.contains("eat") { return "fork.knife" }
        return "sparkles"
    }
}

struct HomeCamera: Identifiable, Equatable { let id: String; var name: String }

enum Temp {
    static var isF: Bool { Locale.current.measurementSystem == .us }
    static func shown(_ c: Double) -> Int { Int((isF ? c * 9 / 5 + 32 : c).rounded()) }
    static func text(_ c: Double) -> String { "\(shown(c))°" }
    static func celsius(_ v: Double) -> Double { isF ? (v - 32) * 5 / 9 : v }
}

struct Person: Codable, Identifiable, Equatable { var id = UUID(); var name: String; var hue: Double
    var color: Color { Color(hue: hue, saturation: 0.55, brightness: 0.98) }
}

struct KitchenTimer: Codable, Identifiable, Equatable {
    var id = UUID(); var name: String; var total: Double; var end: Date; var pausedLeft: Double?
    func left(_ now: Date) -> Double { pausedLeft ?? max(0, end.timeIntervalSince(now)) }
}

enum Page: String, Codable, CaseIterable, Identifiable { case weather, today, clock, home, widgets, cameras, photos
    var id: String { rawValue }
    var title: String { self == .home ? "Controls" : rawValue.capitalized }
    var symbol: String { switch self { case .weather: "cloud.sun.fill"; case .today: "calendar"; case .clock: "clock.fill"; case .home: "house.fill"; case .widgets: "rectangle.3.group.fill"; case .cameras: "web.camera.fill"; case .photos: "photo.fill" } }
}
enum WidgetKind: String, Codable, CaseIterable, Identifiable { case clock, weather, lights, heating, next, reminders, notes, music, timer, scene, photo
    var id: String { rawValue }
    var title: String { switch self { case .next: "Next event"; case .scene: "Scene"; default: rawValue.capitalized } }
    var symbol: String { switch self { case .clock: "clock.fill"; case .weather: "cloud.sun.fill"; case .lights: "lightbulb.fill"; case .heating: "thermometer.medium"; case .next: "calendar"; case .reminders: "checklist"; case .notes: "note.text"; case .music: "music.note"; case .timer: "timer"; case .scene: "sparkles"; case .photo: "photo.fill" } }
}
enum ClockStyle: String, Codable, CaseIterable { case rounded, serif, wide, hands
    var title: String { switch self { case .rounded: "Rounded"; case .serif: "Serif"; case .wide: "Wide"; case .hands: "Hands" } }
}
enum Backdrop: String, Codable, CaseIterable { case sky, coral, forest, ocean, graphite
    var title: String { rawValue.capitalized }
}

@MainActor @Observable final class Prefs {
    struct Saved: Codable {
        var setUp = false, homeName = "Home", people: [Person] = [], current: UUID?
        var clock = ClockStyle.rounded, backdrop = Backdrop.sky, accentHue = 0.11
        var clicks = true, haptics = true, quiet = false, awake = true
        var useHomeKit = false, haURL = "", demo = false
        var hidden: Set<String> = [], order: [String] = []
        var city: String?, lat: Double?, lon: Double?
        var timers: [KitchenTimer] = [], photos: [String] = [], cityZone: String?
        var pages: [Page] = [.weather, .today, .clock, .home, .widgets, .photos]
        var widgets: [WidgetKind] = [.clock, .weather, .lights, .heating, .next]
    }
    var s: Saved { didSet { save() } }
    var saves = true
    init() {
        // Lay what was saved over the defaults, so an update that adds a setting keeps everything else.
        var v = Saved()
        if let d = UserDefaults.standard.data(forKey: "prefs"), let old = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
           let base = try? JSONEncoder().encode(Saved()), var all = try? JSONSerialization.jsonObject(with: base) as? [String: Any] {
            all.merge(old) { $1 }
            if let m = try? JSONSerialization.data(withJSONObject: all), let r = try? JSONDecoder().decode(Saved.self, from: m) { v = r }
        }
        if !v.pages.contains(.clock) { v.pages.insert(.clock, at: 0) }
        while v.widgets.count < 5 { v.widgets.append(.clock) }
        s = v
    }
    private func save() { if saves, let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: "prefs") } }
    var accent: Color { Color(hue: s.accentHue, saturation: 0.62, brightness: 1) }
    var person: Person? { s.people.first { $0.id == s.current } }
    var isGuest: Bool { person == nil }
}

enum Keychain {
    private static let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "hearth.ha", kSecAttrAccount as String: "token"]
    static var token: String? {
        get {
            var r = q; r[kSecReturnData as String] = true
            var out: CFTypeRef?
            guard SecItemCopyMatching(r as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
            return String(data: d, encoding: .utf8)
        }
        set {
            SecItemDelete(q as CFDictionary)
            guard let newValue, let d = newValue.data(using: .utf8) else { return }
            var a = q; a[kSecValueData as String] = d
            a[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(a as CFDictionary, nil)
        }
    }
}
