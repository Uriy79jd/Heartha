import SwiftUI
import CoreLocation
import EventKit
import MediaPlayer
import UserNotifications

// MARK: Weather (Open-Meteo)

struct Forecast {
    struct Hour: Identifiable { let id: Date; let c: Double; let code: Int; let rain: Int; let day: Bool }
    struct Day: Identifiable { let id: Date; let code: Int; let lo: Double; let hi: Double; let rise: Date; let set: Date; let uv: Double }
    var c = 0.0, feels = 0.0, humidity = 0, wind = 0.0, code = 0, day = true, aqi: Int?
    var hours: [Hour] = [], days: [Day] = [], zone = TimeZone.current, made = Date()

    static func text(_ c: Int) -> String {
        switch c { case 0: "Clear"; case 1: "Mostly Clear"; case 2: "Partly Cloudy"; case 3: "Cloudy"; case 45, 48: "Fog"; case 51...57: "Drizzle"; case 61, 80: "Light Rain"; case 63, 81: "Rain"; case 65, 82: "Heavy Rain"; case 66, 67: "Freezing Rain"; case 71, 85: "Light Snow"; case 73, 77: "Snow"; case 75, 86: "Heavy Snow"; case 95...99: "Thunderstorms"; default: "Cloudy" }
    }
    static func symbol(_ c: Int, _ day: Bool) -> String {
        switch c { case 0: day ? "sun.max.fill" : "moon.stars.fill"; case 1, 2: day ? "cloud.sun.fill" : "cloud.moon.fill"; case 45, 48: "cloud.fog.fill"; case 51...57: "cloud.drizzle.fill"; case 61...65, 80...82: "cloud.rain.fill"; case 66, 67: "cloud.sleet.fill"; case 71...77, 85, 86: "cloud.snow.fill"; case 95...99: "cloud.bolt.rain.fill"; default: "cloud.fill" }
    }
    var snows: Bool { (71...77).contains(code) || code == 85 || code == 86 }
    var rains: Bool { (51...67).contains(code) || (80...82).contains(code) || code >= 95 }
    var windText: String { Temp.isF ? "\(Int((wind * 0.621).rounded())) mph" : "\(Int(wind.rounded())) km/h" }

    static var sample: Forecast {
        var f = Forecast(c: -1.5, feels: -6, humidity: 82, wind: 15, code: 71, day: true, aqi: 24)
        let now = Date(), cal = Calendar.current
        for i in 0..<24 {
            let c: Double = -1.5 - Double(i % 12) * 0.4
            f.hours.append(Hour(id: now.addingTimeInterval(Double(i) * 3600), c: c, code: i < 5 ? 71 : 3, rain: max(0, 60 - i * 8), day: i < 7))
        }
        let codes = [71, 73, 3, 0, 2], today = cal.startOfDay(for: now)
        for i in 0..<10 {
            let d = today.addingTimeInterval(Double(i) * 86400)
            let lo: Double = -6 - Double(i % 4), hi: Double = 1 + Double(i % 5)
            f.days.append(Day(id: d, code: codes[i % 5], lo: lo, hi: hi, rise: d.addingTimeInterval(28860), set: d.addingTimeInterval(61560), uv: 1))
        }
        return f
    }
}

@MainActor @Observable final class WeatherStore: NSObject, CLLocationManagerDelegate {
    var now: Forecast?
    var place = ""
    var problem: String?
    private let loc = CLLocationManager()
    @ObservationIgnored private weak var prefs: Prefs?
    private var busy = false

    func attach(_ p: Prefs) { prefs = p; loc.delegate = self; loc.desiredAccuracy = kCLLocationAccuracyThreeKilometers }
    /// Asks for location only when nothing else says where we are.
    func refresh(ask: Bool = false) {
        guard let p = prefs else { return }
        if let a = p.s.lat, let o = p.s.lon { place = p.s.city ?? ""; Task { await load(a, o) } }
        if p.s.cityZone == nil {
            switch loc.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: loc.requestLocation()
            case .notDetermined: if ask { loc.requestWhenInUseAuthorization() } else if now == nil { problem = "Choose a location for weather" }
            default: if now == nil, p.s.lat == nil { problem = "Choose a city in Settings to see the weather" }
            }
        }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in if self.loc.authorizationStatus == .authorizedWhenInUse || self.loc.authorizationStatus == .authorizedAlways { self.refresh() } }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let l = l.last else { return }
        Task { @MainActor in
            let n = try? await CLGeocoder().reverseGeocodeLocation(l).first?.locality
            guard let p = self.prefs, p.s.cityZone == nil else { return }
            p.s.lat = l.coordinate.latitude; p.s.lon = l.coordinate.longitude; if let n { p.s.city = n }
            self.place = p.s.city ?? "My Location"
            await self.load(l.coordinate.latitude, l.coordinate.longitude)
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError e: any Error) {
        Task { @MainActor in if self.now == nil, self.prefs?.s.lat == nil { self.problem = "Couldn’t find your location" } }
    }
    struct City: Decodable, Identifiable { let id: Int; let name: String; let latitude: Double; let longitude: Double; let admin1: String?; let country: String? }
    static func search(_ q: String) async -> [City] {
        struct R: Decodable { let results: [City]? }
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [.init(name: "name", value: q), .init(name: "count", value: "6")]
        guard let (d, _) = try? await URLSession.shared.data(from: c.url!) else { return [] }
        return (try? JSONDecoder().decode(R.self, from: d))?.results ?? []
    }
    func choose(_ c: City) {
        guard let p = prefs else { return }
        p.s.city = c.name; p.s.lat = c.latitude; p.s.lon = c.longitude; p.s.cityZone = "chosen"; now = nil; refresh()
    }
    func useLocation() { prefs?.s.cityZone = nil; refresh(ask: true) }

    private struct Reply: Decodable {
        struct Cur: Decodable { let temperature_2m, apparent_temperature, relative_humidity_2m, wind_speed_10m: Double; let weather_code, is_day: Int }
        struct Hr: Decodable { let time: [Double]; let temperature_2m: [Double?]; let weather_code: [Int?]; let precipitation_probability: [Int?]; let is_day: [Int?] }
        struct Dy: Decodable { let time: [Double]; let weather_code: [Int?]; let temperature_2m_max, temperature_2m_min, sunrise, sunset, uv_index_max: [Double?] }
        let utc_offset_seconds: Int; let current: Cur; let hourly: Hr; let daily: Dy
    }
    private func load(_ la: Double, _ lo: Double) async {
        if busy { return }; busy = true; defer { busy = false }
        let p = "latitude=\(la)&longitude=\(lo)"
        guard let u = URL(string: "https://api.open-meteo.com/v1/forecast?\(p)&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day&hourly=temperature_2m,weather_code,precipitation_probability,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max&timezone=auto&timeformat=unixtime&forecast_days=10") else { return }
        do {
            let r = try JSONDecoder().decode(Reply.self, from: try await URLSession.shared.data(from: u).0)
            var f = Forecast(c: r.current.temperature_2m, feels: r.current.apparent_temperature, humidity: Int(r.current.relative_humidity_2m), wind: r.current.wind_speed_10m, code: r.current.weather_code, day: r.current.is_day == 1)
            f.zone = TimeZone(secondsFromGMT: r.utc_offset_seconds) ?? .current
            let from = Date().addingTimeInterval(-3600)
            f.hours = r.hourly.time.indices.compactMap { i in
                let d = Date(timeIntervalSince1970: r.hourly.time[i])
                guard d > from, let c = r.hourly.temperature_2m[i] else { return nil }
                return .init(id: d, c: c, code: r.hourly.weather_code[i] ?? 3, rain: r.hourly.precipitation_probability[i] ?? 0, day: r.hourly.is_day[i] == 1)
            }.prefix(24).map { $0 }
            f.days = r.daily.time.indices.compactMap { i in
                guard let hi = r.daily.temperature_2m_max[i], let lo = r.daily.temperature_2m_min[i], let a = r.daily.sunrise[i], let b = r.daily.sunset[i] else { return nil }
                return .init(id: Date(timeIntervalSince1970: r.daily.time[i]), code: r.daily.weather_code[i] ?? 3, lo: lo, hi: hi, rise: Date(timeIntervalSince1970: a), set: Date(timeIntervalSince1970: b), uv: r.daily.uv_index_max[i] ?? 0)
            }
            now = f; problem = nil
            struct Air: Decodable { struct C: Decodable { let us_aqi: Double? }; let current: C }
            if let a = URL(string: "https://air-quality-api.open-meteo.com/v1/air-quality?\(p)&current=us_aqi"), let (d, _) = try? await URLSession.shared.data(from: a), let q = try? JSONDecoder().decode(Air.self, from: d) { now?.aqi = q.current.us_aqi.map { Int($0) } }
        } catch { if now == nil { problem = "Weather isn’t available right now" } }
    }
}

// MARK: Calendar and reminders

@MainActor @Observable final class DayStore {
    struct Event: Identifiable { let id: String; let title: String; let start: Date; let end: Date; let allDay: Bool; let color: Color; let place: String? }
    struct Todo: Identifiable { let id: String; let title: String; var done: Bool }
    /// Coming up in the next two days.
    var events: [Event] = []
    /// The weeks around the day on screen.
    var all: [Event] = []
    private var center = Date()
    var todos: [Todo] = []
    var calendarOK = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    var remindersOK = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    private let store = EKEventStore()
    private var items: [String: EKReminder] = [:]
    private var watch: Task<Void, Never>?

    func start() {
        if watch == nil { watch = Task { [weak self] in for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged).map({ _ in () }) { self?.refresh() } } }
        refresh()
    }
    #if DEBUG
    func sample() {
        calendarOK = true; remindersOK = true
        let a = Calendar.current.startOfDay(for: Date())
        func e(_ h: Double, _ l: Double, _ t: String, _ c: Color, _ p: String? = nil, _ all: Bool = false) -> Event { Event(id: t, title: t, start: a.addingTimeInterval(h * 3600), end: a.addingTimeInterval((h + l) * 3600), allDay: all, color: c, place: p) }
        all = [e(0, 24, "Winter break", .purple, nil, true), e(9.5, 1, "Shovel the front walk", .green), e(13, 1.5, "Lunch at the big table", .orange, "Dining room"), e(18.25, 2, "Film night", .blue, "Living room")]
        events = all; todos = ["Oat milk", "Birdseed", "Call the plumber"].map { Todo(id: $0, title: $0, done: false) }
    }
    #endif
    func connect() async {
        calendarOK = (try? await store.requestFullAccessToEvents()) ?? false
        remindersOK = (try? await store.requestFullAccessToReminders()) ?? false
        refresh()
    }
    func refresh() {
        if HearthApp.shot != nil { return }
        if calendarOK {
            let c = Calendar.current, a = c.startOfDay(for: Date()), b = c.date(byAdding: .day, value: 2, to: a)!
            events = Array(find(a, b).filter { $0.end > Date() }.prefix(12))
            all = find(c.date(byAdding: .day, value: -9, to: center)!, c.date(byAdding: .day, value: 9, to: center)!)
        }
        if remindersOK { loadReminders() }
    }
    func load(around d: Date) { center = d; if calendarOK { let c = Calendar.current; all = find(c.date(byAdding: .day, value: -9, to: d)!, c.date(byAdding: .day, value: 9, to: d)!) } }
    private func find(_ a: Date, _ b: Date) -> [Event] {
        store.events(matching: store.predicateForEvents(withStart: a, end: b, calendars: nil)).sorted { $0.startDate < $1.startDate }.map {
                Event(id: ($0.eventIdentifier ?? UUID().uuidString) + "\($0.startDate.timeIntervalSince1970)", title: $0.title ?? "Event", start: $0.startDate, end: $0.endDate, allDay: $0.isAllDay, color: Color(cgColor: $0.calendar.cgColor), place: $0.location)
        }
    }
    private func loadReminders() {
        do {
            store.fetchReminders(matching: store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)) { [weak self] r in
                let list = r ?? []
                Task { @MainActor in
                    self?.items = Dictionary(list.map { ($0.calendarItemIdentifier, $0) }, uniquingKeysWith: { $1 })
                    self?.todos = list.prefix(20).map { Todo(id: $0.calendarItemIdentifier, title: $0.title ?? "", done: false) }
                }
            }
        }
    }
    func toggle(_ t: Todo) {
        guard let r = items[t.id], let i = todos.firstIndex(where: { $0.id == t.id }) else { return }
        r.isCompleted.toggle(); todos[i].done = r.isCompleted
        try? store.save(r, commit: true)
    }
    func add(_ title: String) -> Bool {
        guard remindersOK, let c = store.defaultCalendarForNewReminders() else { return false }
        let r = EKReminder(eventStore: store); r.title = title; r.calendar = c
        do { try store.save(r, commit: true); refresh(); return true } catch { return false }
    }
}

// MARK: Music

@MainActor @Observable final class MusicStore {
    var title: String?
    var artist: String?
    var art: UIImage?
    var playing = false
    var length = 0.0
    var time = 0.0
    var allowed = MPMediaLibrary.authorizationStatus() == .authorized
    private var player: MPMusicPlayerController?
    private var obs: [Task<Void, Never>] = []
    var hasGlassMusic: Bool { UIApplication.shared.canOpenURL(URL(string: "glassmusic://play")!) }

    func start() {
        guard allowed, player == nil else { return }
        let p = MPMusicPlayerController.systemMusicPlayer; player = p
        p.beginGeneratingPlaybackNotifications()
        for n in [Notification.Name.MPMusicPlayerControllerNowPlayingItemDidChange, .MPMusicPlayerControllerPlaybackStateDidChange] {
            obs.append(Task { [weak self] in for await _ in NotificationCenter.default.notifications(named: n).map({ _ in () }) { self?.sync() } })
        }
        sync()
    }
    func connect() async {
        let s: MPMediaLibraryAuthorizationStatus = await withCheckedContinuation { k in MPMediaLibrary.requestAuthorization { k.resume(returning: $0) } }
        allowed = s == .authorized; start()
    }
    func sync() {
        guard let p = player else { return }
        let i = p.nowPlayingItem
        title = i?.title; artist = i?.artist; length = i?.playbackDuration ?? 0
        art = i?.artwork?.image(at: CGSize(width: 700, height: 700)); playing = p.playbackState == .playing; tick()
    }
    func tick() { if let t = player?.currentPlaybackTime, t.isFinite { time = t } }
    func toggle() { guard let p = player else { return }; playing ? p.pause() : p.play(); playing.toggle() }
    func next() { player?.skipToNextItem() }
    func back() { if time > 4 { player?.skipToBeginning() } else { player?.skipToPreviousItem() } }
    func seek(_ t: Double) { player?.currentPlaybackTime = t; time = t }
    func openGlassMusic() { UIApplication.shared.open(URL(string: "glassmusic://play")!) }
}

// MARK: Timers

@MainActor @Observable final class TimerStore {
    var ringing: KitchenTimer?
    @ObservationIgnored private weak var prefs: Prefs?
    var list: [KitchenTimer] { prefs?.s.timers ?? [] }
    var soonest: KitchenTimer? { list.min { $0.left(.now) < $1.left(.now) } }

    func attach(_ p: Prefs) {
        prefs = p
        p.s.timers.removeAll { $0.pausedLeft == nil && $0.end < Date().addingTimeInterval(-600) }
        Task { [weak self] in while let self { self.check(); try? await Task.sleep(for: .milliseconds(400)) } }
    }
    private func check() {
        guard ringing == nil, let p = prefs, let t = p.s.timers.first(where: { $0.pausedLeft == nil && $0.end <= Date() }) else { return }
        ringing = t; p.s.timers.removeAll { $0.id == t.id }
        Chime.shared.play(loop: true); Touch.shared.play(.hold)
    }
    func silence() { ringing = nil; Chime.shared.stop() }
    func add(_ seconds: Double, _ name: String? = nil) {
        let m = Int(seconds / 60)
        let t = KitchenTimer(name: name ?? (seconds >= 60 ? "\(m) min timer" : "\(Int(seconds)) sec timer"), total: seconds, end: Date().addingTimeInterval(seconds))
        prefs?.s.timers.append(t); schedule(t)
    }
    func pause(_ t: KitchenTimer) {
        guard let i = prefs?.s.timers.firstIndex(where: { $0.id == t.id }) else { return }
        if let l = t.pausedLeft { prefs?.s.timers[i].end = Date().addingTimeInterval(l); prefs?.s.timers[i].pausedLeft = nil; if let n = prefs?.s.timers[i] { schedule(n) } }
        else { prefs?.s.timers[i].pausedLeft = t.left(.now); cancel(t) }
    }
    func remove(_ t: KitchenTimer) { prefs?.s.timers.removeAll { $0.id == t.id }; cancel(t) }
    private func cancel(_ t: KitchenTimer) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [t.id.uuidString]) }
    private func schedule(_ t: KitchenTimer) {
        Task {
            let c = UNUserNotificationCenter.current()
            guard (try? await c.requestAuthorization(options: [.alert, .sound])) == true else { return }
            let n = UNMutableNotificationContent(); n.title = t.name; n.body = "Time’s up"; n.sound = .default
            try? await c.add(.init(identifier: t.id.uuidString, content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, t.left(.now)), repeats: false)))
        }
    }
}

// MARK: Photos

@MainActor @Observable final class PhotoStore {
    @ObservationIgnored private weak var prefs: Prefs?
    private(set) var image: UIImage?
    private var index = 0
    var count: Int { prefs?.s.photos.count ?? 0 }
    private static var dir: URL { let u = URL.documentsDirectory.appending(path: "photos"); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }
    func attach(_ p: Prefs) { prefs = p; show() }
    func add(_ d: Data) async {
        let img: UIImage? = await Task.detached { UIImage(data: d)?.preparingThumbnail(of: Self.fit(d)) }.value
        guard let j = img?.jpegData(compressionQuality: 0.86) else { return }
        let n = UUID().uuidString + ".jpg"
        do { try j.write(to: Self.dir.appending(path: n)); prefs?.s.photos.append(n); if image == nil { show() } } catch {}
    }
    nonisolated private static func fit(_ d: Data) -> CGSize {
        guard let s = UIImage(data: d)?.size, max(s.width, s.height) > 0 else { return CGSize(width: 100, height: 100) }
        let k = min(1, 2200 / max(s.width, s.height)); return CGSize(width: s.width * k, height: s.height * k)
    }
    func next() { guard count > 0 else { image = nil; return }; index = (index + 1) % count; show() }
    private func show() { guard let p = prefs?.s.photos, !p.isEmpty else { image = nil; return }; index = min(index, p.count - 1); image = UIImage(contentsOfFile: Self.dir.appending(path: p[index]).path) }
    func removeAll() { prefs?.s.photos.forEach { try? FileManager.default.removeItem(at: Self.dir.appending(path: $0)) }; prefs?.s.photos = []; image = nil }
}
