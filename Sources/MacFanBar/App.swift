import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let model = FanViewModel()
    private var configurationWindow: NSWindow?
    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "fanblades.fill", accessibilityDescription: "External fan controller")
            button.imagePosition = .imageLeading
            button.title = " —°C | —"
            button.target = self; button.action = #selector(togglePopover)
        }
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: FanPopover(model: model) { [weak self] in
            self?.showConfiguration()
        })
        model.statusChanged = { [weak self] title in
            guard let button = self?.statusItem.button else { return }
            let formatted = " " + title
            if button.title != formatted { button.title = formatted }
        }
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
    private func showConfiguration() {
        popover.performClose(nil)
        if configurationWindow == nil {
            let host = NSHostingController(rootView: ConfigurationView(model: model))
            host.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: host)
            window.title = "MacFanBar Configuration"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            configurationWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        configurationWindow?.makeKeyAndOrderFront(nil)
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
