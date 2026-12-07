import Foundation
import Combine

@MainActor
func viewModelTests() throws {
    let name = "MacFanBar.viewModel.tests.\(UUID().uuidString)"
    let defaults = try unwrap(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let model = FanViewModel(defaults: defaults)
    expectFalse(model.settings.enabled)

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
    model.settings.ratio = .nan
    expectEqual(model.settings.ratio, 1)
    model.settings.startTemperature = 80
    model.settings.fullTemperature = 30
    expectEqual(model.settings.fullTemperature, 85)
    expectEqual(Settings.load(defaults).manual, 100)
    let notificationsBeforeIdle = notifications
    for _ in 0..<100 { model.receive(connected) }
    expectEqual(notifications, notificationsBeforeIdle)
    expectEqual(titleUpdates, 1)
    expectEqual(model.settings.rememberedDevice, connected.deviceID)
    expectFalse(model.settings.enabled)
    withExtendedLifetime(observation) {}
}
