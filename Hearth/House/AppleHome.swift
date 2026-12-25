import HomeKit
import SwiftUI

@MainActor final class AppleHome: NSObject, Source {
    private(set) var devices: [Device] = []
    private(set) var moods: [Mood] = []
    private(set) var lenses: [Lens] = []
    private(set) var note = "Connecting to Apple Home"
    var update: () -> Void = {}
    private(set) var cameras: [String: HMCameraProfile] = [:]
    private var manager: HMHomeManager?
    private var home: HMHome?
    private var parts: [String: HMService] = [:]
    private var known: Set<UUID> = []
    private var patience: Task<Void, Never>?
    private var heard = false
    private enum Trouble: Error { case gone }

    func begin() {
        // Without the HomeKit permission iOS simply never answers, so say so instead of waiting.
        if Profile.homeKit == false || !Profile.signedHomeKit { say("Your installer removed Hearth’s Apple Home permission when it signed the app. Hearth can’t put it back. Sign it with HomeKit turned on, or connect through Home Assistant."); return }
        let m = HMHomeManager(); m.delegate = self; manager = m
        patience = Task { [weak self] in
            try? await Task.sleep(for: .seconds(9))
            guard let self, !Task.isCancelled, !self.heard else { return }
            let status = self.manager?.authorizationStatus ?? []
            if status.contains(.restricted) { self.say("Apple Home is restricted on this device") }
            else if status.contains(.determined) && !status.contains(.authorized) { self.say("Turn on Home Data for Hearth in Settings, under Privacy") }
            else { self.say("Hearth has its Apple Home permission, but Apple Home isn’t answering. Open the Home app once, then turn this off and on.") }
        }
    }
    func end() { patience?.cancel(); manager?.delegate = nil; manager = nil }
    private func say(_ s: String) { note = s; update() }

    private func open() {
        heard = true
        guard let h = manager?.primaryHome() else { say("No home found in the Home app"); return }
        home = h; h.delegate = self; h.accessories.forEach { $0.delegate = self }
        rebuild()
        Task {
            for a in h.accessories where known.insert(a.uniqueIdentifier).inserted {
                for c in a.services.filter({ Self.kind(of: $0) != nil }).flatMap(\.characteristics) where Self.interesting.contains(c.characteristicType) {
                    if c.properties.contains(HMCharacteristicPropertyReadable) { try? await c.readValue() }
                    if c.properties.contains(HMCharacteristicPropertySupportsEventNotification) { try? await c.enableNotification(true) }
                }
                rebuild()
            }
        }
    }
    private static let interesting: Set<String> = [
        HMCharacteristicTypePowerState, HMCharacteristicTypeActive, HMCharacteristicTypeBrightness, HMCharacteristicTypeColorTemperature, HMCharacteristicTypeRotationSpeed,
        HMCharacteristicTypeCurrentLockMechanismState, HMCharacteristicTypeCurrentTemperature, HMCharacteristicTypeTargetTemperature, HMCharacteristicTypeTargetHeatingCooling,
        HMCharacteristicTypeCurrentPosition, HMCharacteristicTypeCurrentDoorState,
    ]
    private static func kind(of s: HMService) -> Device.Kind? {
        switch s.serviceType {
        case HMServiceTypeLightbulb: .light
        case HMServiceTypeSwitch, HMServiceTypeOutlet: .plug
        case HMServiceTypeFan, HMServiceTypeVentilationFan: .fan
        case HMServiceTypeAirPurifier: .purifier
        case HMServiceTypeLockMechanism: .lock
        case HMServiceTypeThermostat: .climate
        case HMServiceTypeWindowCovering: .cover
        case HMServiceTypeGarageDoorOpener: .door
        default: nil
        }
    }

    private func rebuild() {
        guard let h = home else { return }
        var found: [Device] = [], map: [String: HMService] = [:], views: [String: HMCameraProfile] = [:], names: [Lens] = []
        for a in h.accessories {
            let everywhere = h.roomForEntireHome().uniqueIdentifier
            let room = a.room.flatMap { $0.uniqueIdentifier == everywhere ? nil : $0.name } ?? "Home"
            if let c = a.cameraProfiles?.first { let id = a.uniqueIdentifier.uuidString; views[id] = c; names.append(Lens(id: id, name: a.name)) }
            for s in a.services where s.isUserInteractive {
                guard let kind = Self.kind(of: s) else { continue }
                let id = s.uniqueIdentifier.uuidString
                var d = Device(id: id, name: s.name.isEmpty ? a.name : s.name, room: room, kind: kind, on: false)
                d.answering = a.isReachable; d.maker = a.manufacturer
                switch kind {
                case .lock: d.on = s.value(HMCharacteristicTypeCurrentLockMechanismState) == 1
                case .door: d.on = s.value(HMCharacteristicTypeCurrentDoorState).map { $0 != 1 } ?? false
                case .cover: let p = (s.value(HMCharacteristicTypeCurrentPosition) ?? 0) / 100; d.level = p; d.on = p > 0.01
                case .climate:
                    d.on = (s.value(HMCharacteristicTypeTargetHeatingCooling) ?? 0) > 0
                    d.goal = s.value(HMCharacteristicTypeTargetTemperature); d.inside = s.value(HMCharacteristicTypeCurrentTemperature)
                default:
                    d.on = (s.value(HMCharacteristicTypePowerState) ?? s.value(HMCharacteristicTypeActive) ?? 0) > 0
                    let dial = kind == .light ? HMCharacteristicTypeBrightness : HMCharacteristicTypeRotationSpeed
                    if s.part(dial) != nil { d.level = (s.value(dial) ?? 100) / 100 }
                    if let c = s.part(HMCharacteristicTypeColorTemperature), let v = s.value(HMCharacteristicTypeColorTemperature) { let r = c.range(140...500); d.warmth = 1 - (v - r.lowerBound) / max(1, r.upperBound - r.lowerBound) }
                }
                map[id] = s; found.append(d)
            }
        }
        devices = found.sorted { ($0.room, $0.name) < ($1.room, $1.name) }; parts = map; cameras = views; lenses = names
        moods = h.actionSets.filter { !$0.actions.isEmpty && $0.actionSetType != HMActionSetTypeTriggerOwned }.map { Mood(id: $0.uniqueIdentifier.uuidString, name: $0.name) }
        say("\(h.name), \(found.count) devices")
    }

    func perform(_ order: Order, on id: String) async throws {
        guard let s = parts[id], let kind = Self.kind(of: s) else { throw Trouble.gone }
        let power = s.part(HMCharacteristicTypePowerState) != nil ? HMCharacteristicTypePowerState : HMCharacteristicTypeActive
        switch (order, kind) {
        case (.on(let v), .lock): try await s.set(HMCharacteristicTypeTargetLockMechanismState, v ? 1 : 0)
        case (.on(let v), .door): try await s.set(HMCharacteristicTypeTargetDoorState, v ? 0 : 1)
        case (.on(let v), .cover): try await s.set(HMCharacteristicTypeTargetPosition, v ? 100 : 0)
        case (.on(let v), .climate): try await s.set(HMCharacteristicTypeTargetHeatingCooling, v ? 1 : 0)
        case (.on(let v), _): try await s.set(power, v ? 1 : 0)
        case (.level(let v), .cover): try await s.set(HMCharacteristicTypeTargetPosition, (v * 100).rounded())
        case (.level(let v), _):
            if v < 0.005 { try await s.set(power, 0); return }
            if s.value(power) == 0 { try await s.set(power, 1) }
            try await s.set(kind == .light ? HMCharacteristicTypeBrightness : HMCharacteristicTypeRotationSpeed, (v * 100).rounded())
        case (.warmth(let v), _):
            guard let c = s.part(HMCharacteristicTypeColorTemperature) else { throw Trouble.gone }
            let r = c.range(140...500); try await s.set(HMCharacteristicTypeColorTemperature, (r.lowerBound + (1 - v) * (r.upperBound - r.lowerBound)).rounded())
        case (.goal(let v), _): try await s.set(HMCharacteristicTypeTargetTemperature, (v * 2).rounded() / 2)
        }
    }
    func start(mood id: String) async throws {
        guard let h = home, let a = h.actionSets.first(where: { $0.uniqueIdentifier.uuidString == id }) else { throw Trouble.gone }
        try await h.executeActionSet(a)
    }
}

extension AppleHome: @preconcurrency HMHomeManagerDelegate, @preconcurrency HMHomeDelegate, @preconcurrency HMAccessoryDelegate {
    func homeManagerDidUpdateHomes(_ manager: HMHomeManager) { open() }
    func homeManager(_ manager: HMHomeManager, didUpdate status: HMHomeManagerAuthorizationStatus) { if status.contains(.authorized) { open() } }
    func home(_ home: HMHome, didAdd accessory: HMAccessory) { open() }
    func home(_ home: HMHome, didRemove accessory: HMAccessory) { open() }
    func accessoryDidUpdateReachability(_ accessory: HMAccessory) { rebuild() }
    func accessory(_ accessory: HMAccessory, service: HMService, didUpdateValueFor characteristic: HMCharacteristic) { rebuild() }
}
private extension HMHomeManager { func primaryHome() -> HMHome? { homes.first { $0.isPrimary } ?? homes.first } }
private extension HMCharacteristic {
    func range(_ fallback: ClosedRange<Double>) -> ClosedRange<Double> {
        let a = metadata?.minimumValue?.doubleValue ?? fallback.lowerBound, b = metadata?.maximumValue?.doubleValue ?? fallback.upperBound
        return a < b ? a...b : fallback
    }
}
private extension HMService {
    func part(_ type: String) -> HMCharacteristic? { characteristics.first { $0.characteristicType == type } }
    func value(_ type: String) -> Double? { (part(type)?.value as? NSNumber)?.doubleValue }
    func set(_ type: String, _ v: Double) async throws {
        guard let c = part(type) else { throw CocoaError(.featureUnsupported) }
        let r = c.range(-1000...1000); try await c.writeValue(NSNumber(value: min(r.upperBound, max(r.lowerBound, v))))
    }
}

/// A still in the grid, live video when opened.
struct AppleCamera: UIViewRepresentable {
    let camera: HMCameraProfile; let live: Bool
    final class Eye: NSObject, HMCameraStreamControlDelegate, HMCameraSnapshotControlDelegate {
        weak var view: HMCameraView?
        func cameraStreamControlDidStartStream(_ control: HMCameraStreamControl) { view?.cameraSource = control.cameraStream }
        func cameraSnapshotControl(_ control: HMCameraSnapshotControl, didTake snapshot: HMCameraSnapshot?, error: (any Error)?) { if let snapshot { view?.cameraSource = snapshot } }
    }
    func makeCoordinator() -> Eye { Eye() }
    func makeUIView(context: Context) -> HMCameraView {
        let view = HMCameraView(); context.coordinator.view = view
        if live, let c = camera.streamControl { c.delegate = context.coordinator; c.startStream() }
        else if let c = camera.snapshotControl { c.delegate = context.coordinator; view.cameraSource = c.mostRecentSnapshot; c.takeSnapshot() }
        return view
    }
    func updateUIView(_ view: HMCameraView, context: Context) {}
}
