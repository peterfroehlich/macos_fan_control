import AppKit
import SwiftUI

@MainActor
final class FanViewModel: ObservableObject {
    @Published var snapshot = Snapshot()
    @Published var settings = Settings.load() {
        didSet {
            settings.sanitize()
            if let data = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(data, forKey: "settings") }
            service?.configure(settings)
        }
    }
    private var service: ControllerService?
    var statusChanged: ((String) -> Void)?
    func start() {
        let service = ControllerService(settings: settings)
        service.onUpdate = { [weak self] snapshot in
            DispatchQueue.main.async {
                guard let self else { return }
                self.snapshot = snapshot
                if self.settings.rememberedDevice == nil, let id = snapshot.deviceID { self.settings.rememberedDevice = id }
                let temperature = snapshot.sensors.cpu.map { String(format: "%.0f°C", $0) } ?? "—°C"
                let output = snapshot.online ? "\(Int((Double(snapshot.telemetry?.pwm1 ?? 0) / 255 * 100).rounded()))%" : "—"
                self.statusChanged?("\(temperature) | \(output)")
            }
        }
        self.service = service; service.start()
    }
    func forgetDevice() { settings.rememberedDevice = nil; service?.forgetDevice() }
    func sleep() { service?.sleep() }
    func wake() { service?.wake() }
    func shutdown() { service?.shutdown() }
}

struct FanPopover: View {
    @ObservedObject var model: FanViewModel
    private func metric(_ value: Double?, suffix: String) -> String {
        value.map { String(format: "%.0f", $0) + suffix } ?? "—"
    }
    private func percent(_ value: UInt8) -> Int { Int((Double(value) / 255 * 100).rounded()) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("External Fan Controller", systemImage: "fanblades.fill").font(.headline)
                Spacer()
                Circle().fill(model.snapshot.online ? .green : .orange).frame(width: 8, height: 8)
            }
            Text(model.snapshot.status).font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack {
                Text("CPU sensor: \(metric(model.snapshot.sensors.cpu, suffix: "°C"))")
                Spacer()
                Text("GPU sensor: \(metric(model.snapshot.sensors.gpu, suffix: "°C"))")
            }
            HStack {
                Text(model.snapshot.sensors.cpuKey.isEmpty ? "Unavailable" : model.snapshot.sensors.cpuKey)
                Spacer()
                Text(model.snapshot.sensors.gpuKey.isEmpty ? "Unavailable" : model.snapshot.sensors.gpuKey)
            }.font(.caption2).foregroundStyle(.secondary)
            ForEach(Array(model.snapshot.sensors.fans.enumerated()), id: \.offset) { index, fan in
                HStack {
                    Text("Internal fan \(index + 1)")
                    Spacer()
                    Text(metric(fan.rpm, suffix: " RPM"))
                }.font(.caption).monospacedDigit()
            }
            Text("Internal fan demand: \(metric(model.snapshot.sensors.fanDemand.map { $0 * 100 }, suffix: "%"))")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            ForEach(0..<2) { index in
                HStack {
                    Text("External \(index + 1)")
                    Spacer()
                    let target = index == 0 ? model.snapshot.target.first : model.snapshot.target.second
                    Text("Target \(percent(target))%")
                    if let report = model.snapshot.telemetry, model.snapshot.online {
                        let applied = index == 0 ? report.pwm1 : report.pwm2
                        Text("· \(percent(applied))% · \(index == 0 ? report.rpm1 : report.rpm2) RPM")
                    } else { Text("· Applied — · RPM —") }
                }.font(.caption).monospacedDigit()
            }
            if (model.snapshot.telemetry?.faults ?? 0) & 8 != 0 {
                Text("Controller recovered from a watchdog reset.").font(.caption).foregroundStyle(.orange)
            }
            if model.snapshot.powerSwitches == false {
                Text("PWM-only wiring: 0% may keep fans spinning. USB unplug may run them at full speed.")
                    .font(.caption).foregroundStyle(.orange)
            }
            Toggle("Fans enabled", isOn: $model.settings.enabled)
            Picker("Control", selection: $model.settings.mode) {
                ForEach(ControlMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if model.settings.mode == .manual {
                slider("Fan 1 PWM", value: $model.settings.manual1, range: 0...100, scale: 1)
                slider("Fan 2 PWM", value: $model.settings.manual2, range: 0...100, scale: 1)
            } else {
                slider("Fan 1 ratio", value: $model.settings.ratio1, range: 0...2, scale: 100)
                slider("Fan 2 ratio", value: $model.settings.ratio2, range: 0...2, scale: 100)
                if model.settings.mode != .rpm {
                    Text("Verify the sensor keys on your Mac before using temperature control.")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Text("Starts at")
                        TextField("°C", value: $model.settings.startTemperature, format: .number).frame(width: 42)
                        Text("°C; full at")
                        TextField("°C", value: $model.settings.fullTemperature, format: .number).frame(width: 42)
                        Text("°C")
                    }.font(.caption)
                }
            }
            Text(model.snapshot.target.reason).font(.caption).foregroundStyle(.secondary)
            Text("Nonzero output has a 30% firmware minimum and a startup boost. Disable to clear a stall before re-enabling.")
                .font(.caption2).foregroundStyle(.secondary)
            Divider()
            Text(model.snapshot.path.isEmpty ? "USB disconnected" : model.snapshot.path)
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            HStack {
                Button("Forget controller") { model.forgetDevice() }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }.controlSize(.small)
        }
        .padding(16)
        .frame(width: 430)
        .fixedSize(horizontal: false, vertical: true)
    }
    private func slider(_ name: String, value: Binding<Double>, range: ClosedRange<Double>, scale: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(name): \(Int(bounded(value.wrappedValue * scale, 0...200, fallback: 0)))%")
                .font(.caption).monospacedDigit()
            Slider(value: value, in: range, step: scale == 100 ? 0.05 : 1)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let model = FanViewModel()
    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "fanblades.fill", accessibilityDescription: "External fan controller")
            button.imagePosition = .imageLeading
            button.title = " —°C | —"
            button.target = self; button.action = #selector(togglePopover)
        }
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: FanPopover(model: model))
        model.statusChanged = { [weak self] in self?.statusItem.button?.title = " " + $0 }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        model.start()
    }
    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown { popover.performClose(nil) }
        else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
    @objc private func willSleep() { model.sleep() }
    @objc private func didWake() { model.wake() }
    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        model.shutdown()
    }
}

@main
enum MacFanBar {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--diagnostics") {
            // Read-only: never open serial ports or send fan commands.
            let sensors = ControllerService.sample()
            print("Fans: \(sensors.fanCount.map(String.init) ?? "unavailable")")
            for (index, fan) in sensors.fans.enumerated() {
                print("Fan \(index + 1): RPM=\(fan.rpm.map(String.init(describing:)) ?? "unavailable"), min=\(fan.minimum.map(String.init(describing:)) ?? "unavailable"), max=\(fan.maximum.map(String.init(describing:)) ?? "unavailable")")
            }
            print("CPU candidate [\(sensors.cpuKey)]: \(sensors.cpu.map(String.init(describing:)) ?? "unavailable")")
            print("GPU candidate [\(sensors.gpuKey)]: \(sensors.gpu.map(String.init(describing:)) ?? "unavailable")")
            print("Supported USB candidates: \(ControllerService.discover().count)")
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
