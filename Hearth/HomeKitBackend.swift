import HomeKit
import SwiftUI

/// Reads the profile the app was signed with.
enum Signing {
    /// nil when there is no profile to read, as in the simulator.
    static let allowsHomeKit: Bool? = {
        guard let u = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let d = try? Data(contentsOf: u),
              let a = d.range(of: Data("<?xml".utf8)), let b = d.range(of: Data("</plist>".utf8)), a.lowerBound < b.upperBound,
              let p = try? PropertyListSerialization.propertyList(from: d[a.lowerBound..<b.upperBound], format: nil) as? [String: Any],
              let e = p["Entitlements"] as? [String: Any] else { return nil }
        return e["com.apple.developer.homekit"] != nil
    }()
    static let groups: [String] = {
        guard let u = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let d = try? Data(contentsOf: u),
              let a = d.range(of: Data("<?xml".utf8)), let b = d.range(of: Data("</plist>".utf8)), a.lowerBound < b.upperBound,
              let p = try? PropertyListSerialization.propertyList(from: d[a.lowerBound..<b.upperBound], format: nil) as? [String: Any],
              let e = p["Entitlements"] as? [String: Any] else { return [] }
        return e["com.apple.security.application-groups"] as? [String] ?? []
    }()
}

@MainActor final class HomeKitBackend: NSObject, HomeBackend, HMHomeManagerDelegate, HMAccessoryDelegate, HMHomeDelegate {
    let title = "Apple Home"
    var state = "Connecting"
    var isReady = false
    var changed: (() -> Void)?
    var devices: [Device] = []
    var scenes: [HomeScene] = []
    var cameras: [HomeCamera] = []
    private var manager: HMHomeManager?
    private var home: HMHome?
    private var services: [String: HMService] = [:]
    private(set) var cameraProfiles: [String: HMCameraProfile] = [:]
    private var read = Set<UUID>()

    private var watchdog: Task<Void, Never>?
    private var answered = false

    /// iOS never answers when the app was signed without HomeKit, so check first and never wait forever.
    func start() {
        if Signing.allowsHomeKit == false {
            state = "Hearth was installed without its Apple Home permission. Reinstall it with a tool that keeps HomeKit, or use Home Assistant."
            changed?(); return
        }
        connect()
    }
    private func connect() {
        manager = HMHomeManager(); manager?.delegate = self
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard let self, !Task.isCancelled, !self.answered else { return }
            let s = self.manager?.authorizationStatus ?? []
            if s.contains(.restricted) { self.state = "Apple Home is restricted on this device" }
            else if s.contains(.determined), !s.contains(.authorized) { self.state = "Turn on Home Data for Hearth in Settings, Privacy" }
            else if s.contains(.authorized) { self.state = "Apple Home is slow to answer. Still trying"; self.load() }
            else { self.state = "Apple Home isn’t answering. The app that installed Hearth probably removed its HomeKit permission." }
            self.changed?()
        }
    }
    func stop() { watchdog?.cancel(); manager?.delegate = nil; manager = nil }

    func homeManagerDidUpdateHomes(_ manager: HMHomeManager) { answered = true; load() }
    func homeManager(_ manager: HMHomeManager, didUpdate status: HMHomeManagerAuthorizationStatus) {
        if !status.contains(.authorized), status.contains(.determined) { state = "Allow Home Data for Hearth in Settings"; isReady = false; changed?() } else { load() }
    }
    func accessory(_ accessory: HMAccessory, service: HMService, didUpdateValueFor characteristic: HMCharacteristic) { rebuild() }
    func accessoryDidUpdateReachability(_ accessory: HMAccessory) { rebuild() }
    func home(_ home: HMHome, didAdd accessory: HMAccessory) { load() }
    func home(_ home: HMHome, didRemove accessory: HMAccessory) { load() }
    func home(_ home: HMHome, didUpdate room: HMRoom, for accessory: HMAccessory) { rebuild() }

    private func load() {
        guard let h = manager?.homes.first(where: { $0.isPrimary }) ?? manager?.homes.first else {
            state = "No home found in the Home app"; isReady = false; changed?(); return
        }
        home = h; h.delegate = self
        for a in h.accessories { a.delegate = self }
        rebuild()
        Task {
            for a in h.accessories where !read.contains(a.uniqueIdentifier) {
                read.insert(a.uniqueIdentifier)
                for s in a.services where Self.kind(s) != nil {
                    for c in s.characteristics where Self.watched.contains(c.characteristicType) {
                        if c.properties.contains(HMCharacteristicPropertyReadable) { try? await c.readValue() }
                        if c.properties.contains(HMCharacteristicPropertySupportsEventNotification) { try? await c.enableNotification(true) }
                    }
                }
                rebuild()
            }
        }
    }

    private static let watched: Set<String> = [HMCharacteristicTypePowerState, HMCharacteristicTypeActive, HMCharacteristicTypeBrightness, HMCharacteristicTypeColorTemperature, HMCharacteristicTypeRotationSpeed, HMCharacteristicTypeCurrentLockMechanismState, HMCharacteristicTypeTargetLockMechanismState, HMCharacteristicTypeCurrentTemperature, HMCharacteristicTypeTargetTemperature, HMCharacteristicTypeTargetHeatingCooling, HMCharacteristicTypeCurrentPosition, HMCharacteristicTypeTargetPosition, HMCharacteristicTypeCurrentDoorState, HMCharacteristicTypeTargetDoorState]

    private static func kind(_ s: HMService) -> DeviceKind? {
        switch s.serviceType {
        case HMServiceTypeLightbulb: .light
        case HMServiceTypeSwitch, HMServiceTypeOutlet: .outlet
        case HMServiceTypeFan, HMServiceTypeVentilationFan: .fan
        case HMServiceTypeAirPurifier: .purifier
        case HMServiceTypeLockMechanism: .lock
        case HMServiceTypeThermostat: .thermostat
        case HMServiceTypeWindowCovering, HMServiceTypeGarageDoorOpener: .cover
        default: nil
        }
    }
    private func ch(_ s: HMService, _ t: String) -> HMCharacteristic? { s.characteristics.first { $0.characteristicType == t } }
    private func num(_ s: HMService, _ t: String) -> Double? { (ch(s, t)?.value as? NSNumber)?.doubleValue }

    private func rebuild() {
        guard let h = home else { return }
        var out: [Device] = [], map: [String: HMService] = [:], cams: [HomeCamera] = [], prof: [String: HMCameraProfile] = [:]
        for a in h.accessories {
            let room = a.room.map { $0.uniqueIdentifier == h.roomForEntireHome().uniqueIdentifier ? "Home" : $0.name } ?? "Home"
            if let p = a.cameraProfiles?.first { let id = a.uniqueIdentifier.uuidString; cams.append(.init(id: id, name: a.name)); prof[id] = p }
            for s in a.services where s.isUserInteractive {
                guard let k = Self.kind(s) else { continue }
                let id = s.uniqueIdentifier.uuidString
                var d = Device(id: id, name: s.name.isEmpty ? a.name : s.name, room: room, kind: k, isOn: false)
                d.reachable = a.isReachable; d.maker = a.manufacturer
                switch k {
                case .lock: d.isOn = num(s, HMCharacteristicTypeCurrentLockMechanismState) == 1
                case .thermostat:
                    d.isOn = (num(s, HMCharacteristicTypeTargetHeatingCooling) ?? 0) != 0
                    d.target = num(s, HMCharacteristicTypeTargetTemperature); d.current = num(s, HMCharacteristicTypeCurrentTemperature)
                case .cover where s.serviceType == HMServiceTypeGarageDoorOpener:
                    d.secure = true; d.isOn = num(s, HMCharacteristicTypeCurrentDoorState).map { $0 != 1 } ?? false
                case .cover: let p = (num(s, HMCharacteristicTypeCurrentPosition) ?? 0) / 100; d.level = p; d.isOn = p > 0.01
                default:
                    d.isOn = (num(s, HMCharacteristicTypePowerState) ?? num(s, HMCharacteristicTypeActive) ?? 0) != 0
                    if let c = ch(s, k == .light ? HMCharacteristicTypeBrightness : HMCharacteristicTypeRotationSpeed) { d.level = ((c.value as? NSNumber)?.doubleValue ?? 100) / 100 }
                    if let c = ch(s, HMCharacteristicTypeColorTemperature), let v = (c.value as? NSNumber)?.doubleValue {
                        let lo = c.metadata?.minimumValue?.doubleValue ?? 140, hi = c.metadata?.maximumValue?.doubleValue ?? 500
                        if hi > lo { d.warmth = 1 - (v - lo) / (hi - lo) }
                    }
                }
                map[id] = s; out.append(d)
            }
        }
        devices = out; services = map; cameras = cams; cameraProfiles = prof
        scenes = h.actionSets.filter { !$0.actions.isEmpty && $0.actionSetType != HMActionSetTypeTriggerOwned }.map { .init(id: $0.uniqueIdentifier.uuidString, name: $0.name) }
        state = "\(h.name), \(out.count) device\(out.count == 1 ? "" : "s")"; isReady = true
        changed?()
    }

    private enum Fail: Error { case missing }
    private func write(_ c: HMCharacteristic?, _ v: Double) async throws {
        guard let c else { throw Fail.missing }
        let lo = c.metadata?.minimumValue?.doubleValue ?? -.greatestFiniteMagnitude, hi = c.metadata?.maximumValue?.doubleValue ?? .greatestFiniteMagnitude
        try await c.writeValue(NSNumber(value: min(hi, max(lo, v))))
    }
    func send(_ c: DeviceCommand, to id: String) async throws {
        guard let s = services[id], let k = Self.kind(s) else { throw Fail.missing }
        switch c {
        case .on(let v):
            switch k {
            case .lock: try await write(ch(s, HMCharacteristicTypeTargetLockMechanismState), v ? 1 : 0)
            case .thermostat: try await write(ch(s, HMCharacteristicTypeTargetHeatingCooling), v ? 1 : 0)
            case .cover where s.serviceType == HMServiceTypeGarageDoorOpener: try await write(ch(s, HMCharacteristicTypeTargetDoorState), v ? 0 : 1)
            case .cover: try await write(ch(s, HMCharacteristicTypeTargetPosition), v ? 100 : 0)
            default: try await write(ch(s, HMCharacteristicTypePowerState) ?? ch(s, HMCharacteristicTypeActive), v ? 1 : 0)
            }
        case .level(let v):
            if k == .cover { try await write(ch(s, HMCharacteristicTypeTargetPosition), (v * 100).rounded()); return }
            let power = ch(s, HMCharacteristicTypePowerState) ?? ch(s, HMCharacteristicTypeActive)
            if v <= 0.004 { try await write(power, 0); return }
            if (power?.value as? NSNumber)?.intValue == 0 { try await write(power, 1) }
            try await write(ch(s, k == .light ? HMCharacteristicTypeBrightness : HMCharacteristicTypeRotationSpeed), (v * 100).rounded())
        case .warmth(let v):
            let c = ch(s, HMCharacteristicTypeColorTemperature)
            let lo = c?.metadata?.minimumValue?.doubleValue ?? 140, hi = c?.metadata?.maximumValue?.doubleValue ?? 500
            try await write(c, (lo + (1 - v) * (hi - lo)).rounded())
        case .target(let v): try await write(ch(s, HMCharacteristicTypeTargetTemperature), (v * 2).rounded() / 2)
        }
    }
    func run(_ scene: String) async throws {
        guard let h = home, let a = h.actionSets.first(where: { $0.uniqueIdentifier.uuidString == scene }) else { throw Fail.missing }
        try await h.executeActionSet(a)
    }
}

/// Live HomeKit camera. Snapshot in the grid, video when opened.
struct HomeKitCameraView: UIViewRepresentable {
    let profile: HMCameraProfile
    var live = false
    final class Box: NSObject, HMCameraStreamControlDelegate, HMCameraSnapshotControlDelegate {
        weak var view: HMCameraView?
        func cameraStreamControlDidStartStream(_ c: HMCameraStreamControl) { view?.cameraSource = c.cameraStream }
        func cameraSnapshotControl(_ c: HMCameraSnapshotControl, didTake snapshot: HMCameraSnapshot?, error: (any Error)?) { if let snapshot { view?.cameraSource = snapshot } }
    }
    func makeCoordinator() -> Box { Box() }
    func makeUIView(context: Context) -> HMCameraView {
        let v = HMCameraView(); context.coordinator.view = v
        if live, let s = profile.streamControl { s.delegate = context.coordinator; s.startStream() }
        else if let s = profile.snapshotControl { s.delegate = context.coordinator; v.cameraSource = s.mostRecentSnapshot; s.takeSnapshot() }
        return v
    }
    func updateUIView(_ v: HMCameraView, context: Context) {}
    static func dismantleUIView(_ v: HMCameraView, coordinator: Box) { v.cameraSource = nil }
}
