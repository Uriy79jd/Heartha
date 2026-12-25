import CoreLocation
import SwiftUI

struct Outlook {
    struct Hour: Identifiable { var id: Date; var degrees: Double; var code: Int; var day: Bool }
    struct Day: Identifiable { var id: Date; var code: Int; var low: Double; var high: Double; var rise: Date; var set: Date }
    var degrees = 0.0
    var feels = 0.0
    var humidity = 0
    var wind = 0.0
    var code = 0
    var day = true
    var air: Int?
    var hours: [Hour] = []
    var days: [Day] = []
    var zone = TimeZone.current

    var words: String { Self.words(code) }
    var icon: String { Self.icon(code, day) }
    var breeze: String { Degrees.fahrenheit ? "\(Int((wind * 0.6214).rounded())) mph" : "\(Int(wind.rounded())) km/h" }
    static func words(_ c: Int) -> String {
        switch c { case 0: "Clear"; case 1: "Mostly clear"; case 2: "Partly cloudy"; case 3: "Cloudy"; case 45, 48: "Fog"; case 51...57: "Drizzle"; case 61, 80: "Light rain"; case 63, 81: "Rain"; case 65, 82: "Heavy rain"; case 66, 67: "Freezing rain"; case 71, 85: "Light snow"; case 73, 77: "Snow"; case 75, 86: "Heavy snow"; case 95...: "Thunderstorms"; default: "Cloudy" }
    }
    static func icon(_ c: Int, _ day: Bool) -> String {
        switch c { case 0: day ? "sun.max" : "moon.stars"; case 1, 2: day ? "cloud.sun" : "cloud.moon"; case 45, 48: "cloud.fog"; case 51...57: "cloud.drizzle"; case 61...65, 80...82: "cloud.rain"; case 66, 67: "cloud.sleet"; case 71...77, 85, 86: "cloud.snow"; case 95...: "cloud.bolt.rain"; default: "cloud" }
    }
    /// The colour of the sky right now, top to bottom.
    var sky: [Color] {
        guard day else { return [Color(hex: 0x070B18), Color(hex: 0x14203F), Color(hex: 0x2B3E68)] }
        switch code { case 0, 1: return [Color(hex: 0x1657A8), Color(hex: 0x3E8BD6), Color(hex: 0x8FC3EC)]; case 2: return [Color(hex: 0x2A5F9C), Color(hex: 0x5B90C2), Color(hex: 0xA3C4DD)]; case 71...77, 85, 86: return [Color(hex: 0x40566F), Color(hex: 0x6B8199), Color(hex: 0x98A9B9)]; default: return [Color(hex: 0x33475C), Color(hex: 0x566C82), Color(hex: 0x84969F)] }
    }
}

struct City: Decodable, Identifiable { let id: Int; let name: String; let latitude: Double; let longitude: Double; let admin1: String?; let country: String?; var title: String { [name, admin1, country].compactMap { $0 }.joined(separator: ", ") } }

/// Forecasts from Open-Meteo, for where the display is or a chosen city.
@MainActor @Observable final class Sky: NSObject {
    var now: Outlook?
    var trouble: String?
    @ObservationIgnored private let finder = CLLocationManager()
    @ObservationIgnored private var settings: Settings?
    @ObservationIgnored private var loading = false
    var place: String { settings?.saved.city ?? "" }

    func begin(_ s: Settings) { settings = s; finder.delegate = self; finder.desiredAccuracy = kCLLocationAccuracyKilometer; refresh() }
    func refresh() {
        guard let s = settings?.saved else { return }
        if let a = s.latitude, let b = s.longitude { Task { await load(a, b) } } else if now == nil { trouble = "Choose where you are" }
        if !s.cityChosen, [.authorizedWhenInUse, .authorizedAlways].contains(finder.authorizationStatus) { finder.requestLocation() }
    }
    func locate() {
        settings?.saved.cityChosen = false
        switch finder.authorizationStatus { case .notDetermined: finder.requestWhenInUseAuthorization(); case .denied, .restricted: trouble = "Location is off for Hearth. Choose a city in Settings."; default: finder.requestLocation() }
    }
    func choose(_ c: City) { settings?.saved.city = c.name; settings?.saved.latitude = c.latitude; settings?.saved.longitude = c.longitude; settings?.saved.cityChosen = true; now = nil; refresh() }
    static func find(_ name: String) async -> [City] {
        struct Reply: Decodable { let results: [City]? }
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!; c.queryItems = [URLQueryItem(name: "name", value: name), URLQueryItem(name: "count", value: "5")]
        guard let (d, _) = try? await URLSession.shared.data(from: c.url!) else { return [] }
        return (try? JSONDecoder().decode(Reply.self, from: d))?.results ?? []
    }
    private func arrived(_ l: CLLocation) async {
        guard settings?.saved.cityChosen == false else { return }
        let name = try? await CLGeocoder().reverseGeocodeLocation(l).first?.locality
        settings?.saved.latitude = l.coordinate.latitude; settings?.saved.longitude = l.coordinate.longitude; settings?.saved.city = name ?? "Here"
        await load(l.coordinate.latitude, l.coordinate.longitude)
    }
    private struct Reply: Decodable {
        struct Now: Decodable { let temperature_2m: Double; let apparent_temperature: Double; let relative_humidity_2m: Double; let wind_speed_10m: Double; let weather_code: Int; let is_day: Int }
        struct Hours: Decodable { let time: [Double]; let temperature_2m: [Double?]; let weather_code: [Int?]; let is_day: [Int?] }
        struct Days: Decodable { let time: [Double]; let weather_code: [Int?]; let temperature_2m_max: [Double?]; let temperature_2m_min: [Double?]; let sunrise: [Double?]; let sunset: [Double?] }
        let utc_offset_seconds: Int; let current: Now; let hourly: Hours; let daily: Days
    }
    private func load(_ a: Double, _ b: Double) async {
        guard !loading else { return }; loading = true; defer { loading = false }
        let spot = "latitude=\(a)&longitude=\(b)"
        let ask = "https://api.open-meteo.com/v1/forecast?" + spot + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day&hourly=temperature_2m,weather_code,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset&timezone=auto&timeformat=unixtime&forecast_days=8"
        guard let (raw, _) = try? await URLSession.shared.data(from: URL(string: ask)!), let r = try? JSONDecoder().decode(Reply.self, from: raw) else { if now == nil { trouble = "The forecast isn’t available right now" }; return }
        var o = Outlook()
        o.degrees = r.current.temperature_2m; o.feels = r.current.apparent_temperature; o.humidity = Int(r.current.relative_humidity_2m); o.wind = r.current.wind_speed_10m; o.code = r.current.weather_code; o.day = r.current.is_day == 1
        o.zone = TimeZone(secondsFromGMT: r.utc_offset_seconds) ?? .current
        for (i, t) in r.hourly.time.enumerated() where t > Date.now.timeIntervalSince1970 - 3600 && o.hours.count < 24 { if let v = r.hourly.temperature_2m[i] { o.hours.append(.init(id: Date(timeIntervalSince1970: t), degrees: v, code: r.hourly.weather_code[i] ?? 3, day: r.hourly.is_day[i] == 1)) } }
        for (i, t) in r.daily.time.enumerated() { if let hi = r.daily.temperature_2m_max[i], let lo = r.daily.temperature_2m_min[i], let up = r.daily.sunrise[i], let down = r.daily.sunset[i] { o.days.append(.init(id: Date(timeIntervalSince1970: t), code: r.daily.weather_code[i] ?? 3, low: lo, high: hi, rise: Date(timeIntervalSince1970: up), set: Date(timeIntervalSince1970: down))) } }
        now = o; trouble = nil
        struct Air: Decodable { struct Now: Decodable { let us_aqi: Double? }; let current: Now }
        if let (d, _) = try? await URLSession.shared.data(from: URL(string: "https://air-quality-api.open-meteo.com/v1/air-quality?\(spot)&current=us_aqi")!), let q = try? JSONDecoder().decode(Air.self, from: d) { now?.air = q.current.us_aqi.map { Int($0) } }
    }
}
extension Sky: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { Task { @MainActor in self.refresh() } }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { guard let l = locations.last else { return }; Task { @MainActor in await self.arrived(l) } }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) { Task { @MainActor in if self.now == nil { self.trouble = "Couldn’t find your location" } } }
}
