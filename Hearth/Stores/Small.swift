import PencilKit
import SwiftUI
import UserNotifications

struct Countdown: Codable, Identifiable, Equatable {
    var id = UUID(); var name: String; var length: Double; var end: Date; var held: Double?
    func left(_ now: Date = .now) -> Double { held ?? max(0, end.timeIntervalSince(now)) }
}
@MainActor @Observable final class Countdowns {
    var ringing: Countdown?
    @ObservationIgnored private var settings: Settings?
    var all: [Countdown] { settings?.saved.timers ?? [] }
    var first: Countdown? { all.min { $0.left() < $1.left() } }
    func begin(_ s: Settings) {
        settings = s; s.saved.timers.removeAll { $0.held == nil && $0.end < .now.addingTimeInterval(-600) }
        Task { while !Task.isCancelled { if ringing == nil, let done = all.first(where: { $0.held == nil && $0.end <= .now }) { s.saved.timers.removeAll { $0.id == done.id }; ringing = done; Bell.ring(forever: true); Feel.play(.hold) }; try? await Task.sleep(for: .milliseconds(300)) } }
    }
    func quiet() { ringing = nil; Bell.stop() }
    func start(_ minutes: Double, _ name: String? = nil) {
        let c = Countdown(name: name ?? "\(Int(minutes.rounded())) minutes", length: minutes * 60, end: .now.addingTimeInterval(minutes * 60)); settings?.saved.timers.append(c); remind(c)
    }
    func hold(_ c: Countdown) {
        guard let i = settings?.saved.timers.firstIndex(where: { $0.id == c.id }) else { return }
        var x = c; if let h = c.held { x.end = .now.addingTimeInterval(h); x.held = nil; remind(x) } else { x.held = c.left(); forget(c) }
        settings?.saved.timers[i] = x
    }
    func stop(_ c: Countdown) { settings?.saved.timers.removeAll { $0.id == c.id }; forget(c) }
    private func forget(_ c: Countdown) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [c.id.uuidString]) }
    private func remind(_ c: Countdown) {
        Task {
            let center = UNUserNotificationCenter.current(); guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            let n = UNMutableNotificationContent(); n.title = c.name; n.body = "Time’s up"; n.sound = .default
            try? await center.add(UNNotificationRequest(identifier: c.id.uuidString, content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, c.left()), repeats: false)))
        }
    }
}

@MainActor @Observable final class Pictures {
    private(set) var current: UIImage?
    /// The photo used as wallpaper.
    private(set) var wall: UIImage?
    private static let wallFile = URL.documentsDirectory.appending(path: "wallpaper.jpg")
    func paint(_ raw: Data) async {
        guard let d = await Self.shrink(raw), let i = UIImage(data: d) else { return }
        try? d.write(to: Self.wallFile, options: .atomic); wall = i; settings?.saved.wall = .photo
    }
    nonisolated private static func shrink(_ raw: Data) async -> Data? {
        await Task.detached { () -> Data? in
            guard let i = UIImage(data: raw), max(i.size.width, i.size.height) > 0 else { return nil }
            let k = min(1, 2400 / max(i.size.width, i.size.height)); return i.preparingThumbnail(of: CGSize(width: i.size.width * k, height: i.size.height * k))?.jpegData(compressionQuality: 0.85)
        }.value
    }
    @ObservationIgnored private var settings: Settings?
    @ObservationIgnored private var spot = 0
    private static let folder: URL = { let u = URL.documentsDirectory.appending(path: "pictures"); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }()
    var count: Int { settings?.saved.photos.count ?? 0 }
    func begin(_ s: Settings) { settings = s; wall = UIImage(contentsOfFile: Self.wallFile.path); show() }
    func add(_ raw: Data) async {
        let small = await Self.shrink(raw)
        let name = UUID().uuidString + ".jpg"
        guard let small, (try? small.write(to: Self.folder.appending(path: name))) != nil else { return }
        settings?.saved.photos.append(name); if current == nil { show() }
    }
    func next() { spot += 1; show() }
    private func show() { guard let p = settings?.saved.photos, !p.isEmpty else { current = nil; return }; spot %= p.count; current = UIImage(contentsOfFile: Self.folder.appending(path: p[spot]).path) }
    func clear() { settings?.saved.photos.forEach { try? FileManager.default.removeItem(at: Self.folder.appending(path: $0)) }; settings?.saved.photos = []; current = nil }
}

struct Note: Codable, Identifiable, Equatable {
    struct Line: Codable, Identifiable, Equatable { var id = UUID(); var text = ""; var done = false }
    var id = UUID()
    var title = ""
    var text = ""
    var lines: [Line] = []
    var ink: Data?
    var pinned = false
    var changed = Date.now
    var heading: String { [title, text.components(separatedBy: "\n")[0], lines.first?.text ?? ""].first { !$0.isEmpty } ?? (ink == nil ? "New note" : "Drawing") }
    var summary: String { !lines.isEmpty ? "\(lines.filter(\.done).count) of \(lines.count) done" : text.isEmpty ? (ink == nil ? "Empty" : "Drawing") : text.replacingOccurrences(of: "\n", with: " ") }
}
@MainActor @Observable final class Notebook {
    var notes: [Note] = [] { didSet { if notes != oldValue { store() } } }
    @ObservationIgnored var keep = true
    @ObservationIgnored private var writing: Task<Void, Never>?
    private static let file = URL.documentsDirectory.appending(path: "notebook.json")
    init() { if let d = try? Data(contentsOf: Self.file), let n = try? JSONDecoder().decode([Note].self, from: d) { notes = n } }
    var ordered: [Note] { notes.sorted { $0.pinned == $1.pinned ? $0.changed > $1.changed : $0.pinned } }
    private func store() {
        guard keep else { return }; let copy = notes; writing?.cancel()
        writing = Task { try? await Task.sleep(for: .milliseconds(300)); if !Task.isCancelled { try? JSONEncoder().encode(copy).write(to: Self.file, options: .atomic) } }
    }
    func edit(_ id: UUID, _ change: (inout Note) -> Void) { guard let i = notes.firstIndex(where: { $0.id == id }) else { return }; var n = notes[i]; change(&n); if n != notes[i] { n.changed = .now; notes[i] = n } }
}
