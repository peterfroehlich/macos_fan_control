import Foundation
import Combine

@MainActor
final class FanViewModel: ObservableObject {
    @Published var snapshot = Snapshot()
    @Published private var validatedSettings: Settings
    private let defaults: UserDefaults

    // Validate a plain value before publishing. Mutating an @Published property in
    // its own didSet re-enters its setter and can overflow the stack.
    var settings: Settings {
        get { validatedSettings }
        set {
            var value = newValue
            value.sanitize()
            validatedSettings = value
            if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: "settings") }
            service?.configure(value)
        }
    }
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        validatedSettings = Settings.load(defaults)
    }
    private var service: ControllerService?
    private var lastStatusTitle: String?
    var statusChanged: ((String) -> Void)?
    func start() {
        let service = ControllerService(settings: settings)
        service.onUpdate = { [weak self] snapshot in
            DispatchQueue.main.async {
                self?.receive(snapshot)
            }
        }
        self.service = service; service.start()
    }
    func receive(_ snapshot: Snapshot) {
        if !self.snapshot.sameDisplayState(as: snapshot) {
            self.snapshot = snapshot
        }
        if settings.rememberedDevice == nil, let id = snapshot.deviceID { settings.rememberedDevice = id }
        let temperature = snapshot.sensors.cpu.map { String(format: "%.0f°C", $0) } ?? "—°C"
        let output = snapshot.online ? "\(Int((Double(snapshot.telemetry?.pwm ?? 0) / 255 * 100).rounded()))%" : "—"
        let title = "\(temperature) | \(output)"
        if title != lastStatusTitle {
            lastStatusTitle = title
            statusChanged?(title)
        }
    }
    func forgetDevice() { settings.rememberedDevice = nil; service?.forgetDevice() }
    func sleep() { service?.sleep() }
    func wake() { service?.wake() }
    func shutdown() { service?.shutdown() }
}
