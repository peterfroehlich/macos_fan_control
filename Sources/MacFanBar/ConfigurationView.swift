import AppKit
import SwiftUI

struct ConfigurationView: View {
    @ObservedObject var model: FanViewModel
    @ViewState private var automaticExpanded = false
    @ViewState private var detailsExpanded = false

    var body: some View {
        VStack(spacing: 0) {
            Text("Configuration")
                .font(.system(size: 25, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Control mode").foregroundStyle(.secondary)
                        VStack(spacing: 2) {
                            ForEach(ControlMode.allCases, id: \.self) { mode in
                                Button { model.settings.mode = mode } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: model.settings.mode == mode ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(model.settings.mode == mode ? Color.accentColor : Color.secondary)
                                            .font(.system(size: 21))
                                        Image(systemName: mode.symbol).frame(width: 23).foregroundStyle(.secondary)
                                        Text(mode.rawValue)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 40)
                                    .background(model.settings.mode == mode ? Color.accentColor.opacity(0.15) : .clear,
                                                in: RoundedRectangle(cornerRadius: 9))
                                    .contentShape(RoundedRectangle(cornerRadius: 9))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Control mode: \(mode.rawValue)")
                                .accessibilityValue(model.settings.mode == mode ? "Selected" : "Not selected")
                            }
                        }
                    }

                    if model.settings.mode == .manual {
                        Divider()
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Both fans")
                                Spacer()
                                Text("\(Int(model.settings.manual))%").fontWeight(.semibold).monospacedDigit()
                            }
                            Slider(value: Binding(get: { model.settings.manual }, set: { model.settings.manual = $0.rounded() }), in: 0...100)
                                .accessibilityLabel("Shared fan PWM")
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
                                .font(.system(size: 14))
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if model.launchAtLoginRequiresApproval {
                            Button("Open Login Items…") { model.openLoginItemsSettings() }
                                .buttonStyle(.link)
                                .font(.system(size: 14))
                        }
                    }

                    Divider()
                    DisclosureGroup("Automatic settings", isExpanded: $automaticExpanded) {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack {
                                Text("Fan ratio")
                                Spacer()
                                Text("\(Int((model.settings.ratio * 100).rounded()))%")
                                    .fontWeight(.semibold).monospacedDigit()
                            }
                            Slider(value: Binding(get: { model.settings.ratio }, set: { model.settings.ratio = ($0 * 20).rounded() / 20 }), in: 0...2)
                                .accessibilityLabel("Automatic fan ratio")
                            Stepper(value: $model.settings.startTemperature, in: 30...80, step: 1) {
                                Text("Starts at \(Int(model.settings.startTemperature))°C").monospacedDigit()
                            }
                            Stepper(value: $model.settings.fullTemperature,
                                    in: (model.settings.startTemperature + 5)...110, step: 1) {
                                Text("Full at \(Int(model.settings.fullTemperature))°C").monospacedDigit()
                            }
                            Text("The curve uses the hotter CPU/GPU sensor, with 3°C hysteresis. Verify the sensor keys below before using temperature control.")
                                .font(.system(size: 16)).foregroundStyle(.secondary)
                        }
                        .padding(.top, 14)
                        .padding(.bottom, 4)
                    }

                    Divider()
                    DisclosureGroup("Sensor details", isExpanded: $detailsExpanded) {
                        details.padding(.top, 14)
                    }
                }
                .font(.system(size: 17))
                .padding(16)
            }
            Divider()
            HStack {
                Button("Forget controller…") { model.forgetDevice() }
                    .buttonStyle(.plain)
                    .disabled(model.settings.rememberedDevice == nil)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Quit MacFanBar")
            }
            .font(.system(size: 16))
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .frame(width: 360, height: 560)
        .background(.regularMaterial)
        .popoverScale()
        .onAppear { model.refreshLaunchAtLogin() }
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
                Text(model.snapshot.path).font(.system(size: 16, design: .monospaced)).textSelection(.enabled)
            }
            if let id = model.settings.rememberedDevice {
                Text("Controller: \(id)").font(.system(size: 16, design: .monospaced)).textSelection(.enabled)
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
        .font(.system(size: 16))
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
