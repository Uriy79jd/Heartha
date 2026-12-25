import SwiftUI
import Security

struct Person: Codable, Identifiable, Equatable { var id = UUID(); var name: String; var hue: Double }

enum FaceKind: String, Codable, CaseIterable, Identifiable {
    case weather, calendar, clock, home, widgets, photos, cameras
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var icon: String { switch self { case .weather: "cloud.sun"; case .calendar: "calendar"; case .clock: "clock"; case .home: "house"; case .widgets: "rectangle.split.2x1"; case .photos: "photo"; case .cameras: "web.camera" } }
}
enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    case weather, event, lights, climate, reminders, note, song, timer, clock
    var id: String { rawValue }
    var name: String { switch self { case .event: "Next event"; case .note: "Latest note"; case .song: "Music"; default: rawValue.capitalized } }
}
enum ClockLook: String, Codable, CaseIterable { case plain, serif, wide, hands; var name: String { rawValue.capitalized } }
enum Appearance: String, Codable, CaseIterable { case auto, light, dark; var name: String { rawValue.capitalized } }

@MainActor @Observable final class Settings {
    struct Saved: Codable {
        var ready = false
        var homeName = ""
        var people: [Person] = []
        var here: UUID?
        var faces: [FaceKind] = [.weather, .calendar, .clock, .home, .widgets, .photos]
        var widgets: [WidgetKind] = [.weather, .event, .lights]
        var clock = ClockLook.plain
        var wall = Wall.dunes
        /// The App Library, in order: apps and widgets side by side.
        var shelf: [Slot] = Slot.first
        /// Apps kept in the rail, and widgets kept beside the clock.
        var pins: [AppKind] = [.home, .music, .notes, .ask]
        var beside: [WidgetKind] = [.weather, .event, .lights]
        var appearance = Appearance.auto
        var sound = true
        var haptics = true
        var stayAwake = true
        var hidden: Set<String> = []
        var appleHome = false
        var appleMusic = false
        var assistant = ""
        var samples = false
        var city = ""
        var latitude: Double?
        var longitude: Double?
        var cityChosen = false
        var photos: [String] = []
        var timers: [Countdown] = []
    }
    var saved: Saved { didSet { write() } }
    var keep = true
    private static let slot = "hearth.settings"

    init() {
        // Lay what was stored over the defaults, so a new setting in an update never resets the rest.
        var value = Saved()
        if let old = UserDefaults.standard.data(forKey: Self.slot).flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }),
           var all = (try? JSONEncoder().encode(value)).flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) {
            all.merge(old) { $1 }
            if let d = try? JSONSerialization.data(withJSONObject: all), let v = try? JSONDecoder().decode(Saved.self, from: d) { value = v }
        }
        if !value.faces.contains(.clock) { value.faces.insert(.clock, at: 0) }
        saved = value
    }
    private func write() { if keep, let d = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(d, forKey: Self.slot) } }
    var person: Person? { saved.people.first { $0.id == saved.here } }
    var guest: Bool { person == nil }
    var homeName: String { saved.homeName.isEmpty ? "Home" : saved.homeName }
    static let hues = [0.58, 0.06, 0.42, 0.9, 0.14, 0.75]
    func add(_ name: String) {
        let n = String(name.trimmingCharacters(in: .whitespaces).prefix(20)); guard !n.isEmpty, saved.people.count < 6 else { return }
        let p = Person(name: n, hue: Self.hues[saved.people.count % Self.hues.count]); saved.people.append(p); if saved.here == nil { saved.here = p.id }
    }
    func remove(_ p: Person) { saved.people.removeAll { $0.id == p.id }; if saved.here == p.id { saved.here = saved.people.first?.id } }
}

/// The Home Assistant token lives in the keychain, never in settings.
enum Vault {
    private static var item: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "hearth", kSecAttrAccount as String: "assistant"] }
    static func read() -> String? {
        var q = item; q[kSecReturnData as String] = true; var found: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &found) == errSecSuccess, let d = found as? Data else { return nil }
        return String(decoding: d, as: UTF8.self)
    }
    static func write(_ token: String?) {
        SecItemDelete(item as CFDictionary); guard let token else { return }
        var q = item; q[kSecValueData as String] = Data(token.utf8); q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// What the signing profile really allows. Sideloading tools often drop permissions.
enum Profile {
    private static let rights: [String: Any]? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let raw = try? Data(contentsOf: url),
              let head = raw.range(of: Data("<?xml".utf8)), let tail = raw.range(of: Data("</plist>".utf8)), head.lowerBound < tail.upperBound,
              let plist = try? PropertyListSerialization.propertyList(from: raw.subdata(in: head.lowerBound..<tail.upperBound), format: nil) as? [String: Any] else { return nil }
        return plist["Entitlements"] as? [String: Any]
    }()
    /// nil when there is no profile to read, as in the simulator.
    static var homeKit: Bool? { rights.map { $0["com.apple.developer.homekit"] != nil } }
    /// Whether the signature inside the app itself still carries HomeKit.
    static let signedHomeKit: Bool = {
        guard let u = Bundle.main.executableURL, let d = try? Data(contentsOf: u, options: .mappedIfSafe) else { return true }
        return d.range(of: Data(["<key>com.apple", "developer.homekit</key>"].joined(separator: ".").utf8)) != nil
    }()
    static var groups: [String] { rights?["com.apple.security.application-groups"] as? [String] ?? [] }
}
