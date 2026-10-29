import AppKit
import SwiftUI

struct FanPopover: View {
    @ObservedObject var model: FanViewModel
    @ViewState private var configurationPresented = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private var telemetry: Telemetry? { model.snapshot.online ? model.snapshot.telemetry : nil }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("MacFanBar").font(.system(size: 28, weight: .bold))
                Spacer()
                HStack(spacing: 8) {
                    Circle().fill(model.snapshot.online ? Color.green : Color.orange).frame(width: 9, height: 9)
                    Text(model.snapshot.online ? "Connected" : "Offline")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(model.snapshot.online ? Color.green : Color.secondary)
                }
                .accessibilityElement(children: .combine)
                .help(model.snapshot.status)
            }
            .padding(.bottom, 2)

            LazyVGrid(columns: columns, spacing: 12) {
                MetricPlate(title: "CPU", value: number(model.snapshot.sensors.cpu), unit: "°C", symbol: "cpu", tint: .blue)
                MetricPlate(title: "GPU", value: number(model.snapshot.sensors.gpu), unit: "°C", symbol: "display", tint: .purple)
                MetricPlate(title: "Fan 1", value: telemetry.map { String($0.rpm1) } ?? "—", unit: "RPM", symbol: "fanblades.fill", tint: .blue)
                MetricPlate(title: "Fan 2", value: telemetry.map { String($0.rpm2) } ?? "—", unit: "RPM", symbol: "fanblades.fill", tint: .blue)
            }

            Plate {
                HStack(spacing: 12) {
                    Image(systemName: "fanblades.fill").font(.system(size: 24)).foregroundStyle(.secondary)
                    Text("Internal fans").font(.system(size: 18, weight: .medium))
                    Spacer(minLength: 8)
                    Text(internalRPMs).font(.system(size: 23, weight: .semibold)).monospacedDigit()
                    Text("RPM").font(.system(size: 16, weight: .medium)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 18)
                .frame(height: 58)
            }
            .accessibilityElement(children: .combine)

            Plate {
                HStack(spacing: 18) {
                    output("Target", value: percentage(model.snapshot.target.pwm))
                    Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1, height: 38)
                    output("Applied", value: telemetry.map { percentage($0.pwm) } ?? "—")
                }
                .padding(.horizontal, 18)
                .frame(height: 72)
            }

            if let notice = notice {
                Label(notice, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            HStack(spacing: 16) {
                Toggle("Fans enabled", isOn: $model.settings.enabled)
                    .toggleStyle(.switch)
                    .font(.system(size: 18, weight: .semibold))
                    .fixedSize()
                    .accessibilityHint("Controls both external fans together")
                Spacer(minLength: 8)
                Text(model.settings.mode.dashboardLabel)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityLabel("Control mode: \(model.settings.mode.rawValue)")
                Button { configurationPresented.toggle() } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 24))
                        .frame(width: 44, height: 44)
                        .background(Color.primary.opacity(configurationPresented ? 0.14 : 0.07), in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .help("Configuration")
                .accessibilityLabel("Configuration")
                .popover(isPresented: $configurationPresented, arrowEdge: .leading) {
                    ConfigurationView(model: model)
                }
            }
        }
        .padding(20)
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
        .background(.regularMaterial)
        .popoverScale()
    }

    private var internalRPMs: String {
        guard let count = model.snapshot.sensors.fanCount, (1...2).contains(count) else { return "—" }
        return (0..<count).map { index in
            guard model.snapshot.sensors.fans.indices.contains(index) else { return "—" }
            return number(model.snapshot.sensors.fans[index].rpm)
        }.joined(separator: " / ")
    }
    private var notice: String? {
        if let telemetry, telemetry.faults & 3 != 0 { return "Fan signal lost · shared output at 100%" }
        if model.settings.enabled && model.snapshot.target.reason.hasPrefix("Fallback:") {
            return "Sensor data unavailable · using 100%"
        }
        return nil
    }
    private func number(_ value: Double?) -> String { value.map { String(format: "%.0f", $0) } ?? "—" }
    private func percentage(_ value: UInt8) -> String { "\(Int((Double(value) / 255 * 100).rounded()))%" }
    private func output(_ label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label).font(.system(size: 17, weight: .medium)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 30, weight: .semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct MetricPlate: View {
    let title: String
    let value: String
    let unit: String
    let symbol: String
    let tint: Color

    var body: some View {
        Plate {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 34)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 18, weight: .medium)).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(value).font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(unit).font(.system(size: unit == "°C" ? 22 : 16, weight: .semibold)).foregroundStyle(.secondary)
                    }
                    .fixedSize()
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(height: 108)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(value) \(unit)")
    }
}

private struct Plate<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color.primary.opacity(0.10), lineWidth: 1))
    }
}

extension ControlMode {
    var dashboardLabel: String {
        switch self {
        case .rpm: return "Internal fans"
        case .temperature: return "Temperature"
        case .hybrid: return "Fans + temp"
        case .manual: return "Manual"
        }
    }
    var symbol: String {
        switch self {
        case .rpm: return "fanblades"
        case .temperature: return "thermometer.medium"
        case .hybrid: return "cpu"
        case .manual: return "slider.horizontal.3"
        }
    }
}
