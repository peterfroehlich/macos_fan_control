import Foundation
import Combine

@MainActor
func viewModelTests() throws {
    let name = "MacFanBar.viewModel.tests.\(UUID().uuidString)"
    let defaults = try unwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let model = FanViewModel(defaults: defaults, loginItem: LoginItemClient(
        status: { .notRegistered },
        setEnabled: { _ in },
        openSettings: {}
    ))
    expectFalse(model.settings.enabled)
    expectFalse(model.launchAtLogin)

    // A real first connection stores the controller ID through the settings setter.
    // Previously this entered @Published.didSet recursively and exhausted the stack.
    var connected = Snapshot()
    connected.deviceID = "0123456789abcdef"
    connected.online = true
    connected.telemetry = Telemetry(sequence: 1, rpm1: 0, rpm2: 0, pwm: 0, faults: 0)
    var title = ""
    var titleUpdates = 0
    model.statusChanged = { title = $0; titleUpdates += 1 }
    model.receive(connected)
    expectEqual(model.settings.rememberedDevice, connected.deviceID)
    expectTrue(model.snapshot.online)
    expectEqual(title, "—°C | 0%")
    expectEqual(titleUpdates, 1)
    let saved = try JSONDecoder().decode(Settings.self, from: unwrap(defaults.data(forKey: "settings")))
    expectEqual(saved.rememberedDevice, connected.deviceID)
    expectFalse(saved.enabled)

    // UI bindings also modify nested settings through the same setter.
    var notifications = 0
    let observation = model.objectWillChange.sink { notifications += 1 }
    model.settings.manual = 200
    expectEqual(model.settings.manual, 100)
    expectEqual(notifications, 1) // One publication, not reentrant validation.
    model.settings.fanCurve = FanCurve([CurvePoint(.nan, 50)])
    expectEqual(model.settings.fanCurve, Settings.defaultFanCurve)
    model.settings.temperatureCurve.points[1].y = .infinity
    expectEqual(model.settings.temperatureCurve.points[1].y, 100)
    expectEqual(Settings.load(defaults).manual, 100)
    let notificationsBeforeIdle = notifications
    for _ in 0..<100 { model.receive(connected) }
    expectEqual(notifications, notificationsBeforeIdle)
    expectEqual(titleUpdates, 1)
    expectEqual(model.settings.rememberedDevice, connected.deviceID)
    expectFalse(model.settings.enabled)
    withExtendedLifetime(observation) {}

    // Start at login reflects OS registration state, approval status, and errors.
    var loginStatus = LoginItemStatus.notRegistered
    var failNextLoginUpdate = false
    var openedLoginSettings = false
    let loginModel = FanViewModel(defaults: defaults, loginItem: LoginItemClient(
        status: { loginStatus },
        setEnabled: { enabled in
            if failNextLoginUpdate { throw NSError(domain: "test", code: 1) }
            loginStatus = enabled ? .enabled : .notRegistered
        },
        openSettings: { openedLoginSettings = true }
    ))
    expectFalse(loginModel.launchAtLogin)
    expectNil(loginModel.launchAtLoginMessage)
    loginModel.setLaunchAtLogin(true)
    expectTrue(loginModel.launchAtLogin)
    expectFalse(loginModel.launchAtLoginRequiresApproval)
    expectNil(loginModel.launchAtLoginMessage)

    loginStatus = .requiresApproval
    loginModel.refreshLaunchAtLogin()
    expectTrue(loginModel.launchAtLogin)
    expectTrue(loginModel.launchAtLoginRequiresApproval)
    expectTrue(loginModel.launchAtLoginMessage?.contains("System Settings") == true)
    loginModel.openLoginItemsSettings()
    expectTrue(openedLoginSettings)

    failNextLoginUpdate = true
    loginModel.setLaunchAtLogin(false)
    expectTrue(loginModel.launchAtLogin)
    expectTrue(loginModel.launchAtLoginMessage?.contains("Could not update login item") == true)

    failNextLoginUpdate = false
    loginModel.setLaunchAtLogin(false)
    expectFalse(loginModel.launchAtLogin)
    expectFalse(loginModel.launchAtLoginRequiresApproval)
    expectNil(loginModel.launchAtLoginMessage)
}
