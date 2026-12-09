import AppKit
import SwiftUI

struct ConfigurationView: View {
    @ObservedObject var model: FanViewModel
    @ViewState private var curveKind = CurveKind.fans
    @ViewState private var detailsExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                section("Control mode") {
                    Picker("Control mode", selection: $model.settings.mode) {
                        ForEach(ControlMode.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    if model.settings.mode == .manual {
                        HStack {
                            Slider(value: Binding(get: { model.settings.manual }, set: { model.settings.manual = $0.rounded() }), in: 0...100)
                                .accessibilityLabel("Shared fan PWM")
                            Text("\(Int(model.settings.manual))%").fontWeight(.semibold).monospacedDigit().frame(width: 44, alignment: .trailing)
                        }
                    }
                }

                Divider()
                section("Curves") {
                    Picker("Curve", selection: $curveKind) {
                        ForEach(CurveKind.allCases, id: \.self) { kind in Text(kind.title).tag(kind) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text("External fan output vs \(curveKind.axis). \(curveUsage)")
                        .font(.callout).foregroundStyle(.secondary)
                    if curveKind == .fans {
                        CurveEditor(curve: $model.settings.fanCurve, kind: .fans,
                                    now: model.snapshot.sensors.fanDemand.map { $0 * 100 })
                    } else {
                        CurveEditor(curve: $model.settings.temperatureCurve, kind: .temperature, now: hotterSensor)
                    }
                }

                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Start at login", isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    ))
                    .toggleStyle(.checkbox)
                    if let message = model.launchAtLoginMessage {
                        Text(message)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if model.launchAtLoginRequiresApproval {
                        Button("Open Login Items…") { model.openLoginItemsSettings() }
                            .buttonStyle(.link)
                    }
                }

                Divider()
                DisclosureGroup("Sensor details", isExpanded: $detailsExpanded) {
                    details.padding(.top, 10)
                }
            }
            .padding(20)
            Divider()
            HStack {
                Button("Forget controller…") { model.forgetDevice() }
                    .disabled(model.settings.rememberedDevice == nil)
                Spacer()
                Button("Quit MacFanBar") { NSApplication.shared.terminate(nil) }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            model.refreshLaunchAtLogin()
            if model.settings.mode == .temperature { curveKind = .temperature }
        }
    }

    private var hotterSensor: Double? {
        guard let cpu = model.snapshot.sensors.cpu, let gpu = model.snapshot.sensors.gpu else { return nil }
        return max(cpu, gpu)
    }
    private var curveUsage: String {
        switch (model.settings.mode, curveKind) {
        case (.hybrid, _): return "Fans + temperature uses the higher of both curves."
        case (.rpm, .fans), (.temperature, .temperature): return "Active in the current mode."
        default: return "Not used in the current mode."
        }
    }
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            detail("CPU key", model.snapshot.sensors.cpuKey.isEmpty ? "Unavailable" : model.snapshot.sensors.cpuKey)
            detail("GPU key", model.snapshot.sensors.gpuKey.isEmpty ? "Unavailable" : model.snapshot.sensors.gpuKey)
            detail("Internal demand", model.snapshot.sensors.fanDemand.map { "\(Int(($0 * 100).rounded()))%" } ?? "Unavailable")
            ForEach(Array(model.snapshot.sensors.fans.enumerated()), id: \.offset) { index, fan in
                VStack(alignment: .leading, spacing: 4) {
                    Text("Internal fan \(index + 1)").fontWeight(.medium)
                    Text("Range: \(rpm(fan.minimum)) – \(rpm(fan.maximum)) RPM")
                        .foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Divider()
            Text(model.snapshot.status).fontWeight(.medium)
            if !model.snapshot.path.isEmpty {
                Text(model.snapshot.path).font(.system(.body, design: .monospaced)).textSelection(.enabled)
            }
            if let id = model.settings.rememberedDevice {
                Text("Controller: \(id)").font(.system(.body, design: .monospaced)).textSelection(.enabled)
            }
            if let cutoff = model.snapshot.powerCutoff {
                Text(cutoff ? "Shared 12V power cutoff" : "PWM only: zero duty may keep fans spinning; removing USB may run them at full speed.")
                    .foregroundStyle(.secondary)
            }
            Text(model.snapshot.target.reason).foregroundStyle(.secondary)
            if (model.snapshot.telemetry?.faults ?? 0) & 8 != 0 {
                Text("Controller recovered from a watchdog reset.").foregroundStyle(.orange)
            }
            Text("Nonzero output has a 30% firmware minimum and a startup boost. Disable fans to clear a latched tach/stall fault.")
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
    private func detail(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).monospacedDigit()
        }
    }
    private func rpm(_ value: Double?) -> String { value.map { String(format: "%.0f", $0) } ?? "—" }
}
