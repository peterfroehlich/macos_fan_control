import Foundation
import Combine
import ServiceManagement

enum LoginItemStatus: Equatable {
    case enabled
    case requiresApproval
    case notRegistered
    case notFound
}

struct LoginItemClient {
    var status: () -> LoginItemStatus
    var setEnabled: (Bool) throws -> Void
    var openSettings: () -> Void

    static let system = LoginItemClient(
        status: {
            switch SMAppService.mainApp.status {
            case .enabled: return .enabled
            case .requiresApproval: return .requiresApproval
            case .notRegistered: return .notRegistered
            case .notFound: return .notFound
            @unknown default: return .notFound
            }
        },
        setEnabled: { enabled in
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        },
        openSettings: {
            SMAppService.openSystemSettingsLoginItems()
        }
    )
}

@MainActor
final class FanViewModel: ObservableObject {
    @Published var snapshot = Snapshot()
    @Published private var validatedSettings: Settings
    @Published private(set) var launchAtLogin = false
    @Published private(set) var launchAtLoginRequiresApproval = false
    @Published private(set) var launchAtLoginMessage: String? = nil
    private let defaults: UserDefaults
    private let loginItem: LoginItemClient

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
    init(defaults: UserDefaults = .standard, loginItem: LoginItemClient = .system) {
        self.defaults = defaults
        self.loginItem = loginItem
        validatedSettings = Settings.load(defaults)
        refreshLaunchAtLogin()
    }
    func refreshLaunchAtLogin() {
        let status = loginItem.status()
        let enabled = status == .enabled || status == .requiresApproval
        let needsApproval = status == .requiresApproval
        let message: String? = needsApproval ? "Approve MacFanBar in System Settings → Login Items." : nil
        if launchAtLogin != enabled { launchAtLogin = enabled }
        if launchAtLoginRequiresApproval != needsApproval { launchAtLoginRequiresApproval = needsApproval }
        if launchAtLoginMessage != message { launchAtLoginMessage = message }
    }
    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try loginItem.setEnabled(enabled)
            refreshLaunchAtLogin()
        } catch {
            refreshLaunchAtLogin()
            launchAtLoginMessage = "Could not update login item: \(error.localizedDescription)"
        }
    }
    func openLoginItemsSettings() { loginItem.openSettings() }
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
