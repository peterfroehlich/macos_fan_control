import Foundation

enum ControlMode: String, Codable, CaseIterable {
    case rpm = "Internal fans", temperature = "Temperature", hybrid = "Fans + temperature", manual = "Manual"
}
struct Settings: Codable {
    var enabled = false
    var mode = ControlMode.rpm
    var ratio1 = 1.0, ratio2 = 1.0
    var manual1 = 50.0, manual2 = 50.0
    var startTemperature = 50.0, fullTemperature = 85.0
    var rememberedDevice: String? = nil

    mutating func sanitize() {
        ratio1 = bounded(ratio1, 0...2, fallback: 1)
        ratio2 = bounded(ratio2, 0...2, fallback: 1)
        manual1 = bounded(manual1, 0...100, fallback: 50)
        manual2 = bounded(manual2, 0...100, fallback: 50)
        startTemperature = bounded(startTemperature, 30...80, fallback: 50)
        fullTemperature = bounded(fullTemperature, (startTemperature + 5)...110, fallback: 85)
    }
    static func load(_ defaults: UserDefaults = .standard) -> Settings {
        var value = defaults.data(forKey: "settings").flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
        value.sanitize()
        value.enabled = false // Each launch requires an intentional enable.
        return value
    }
}
func bounded(_ value: Double, _ range: ClosedRange<Double>, fallback: Double) -> Double {
    value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
}
struct InternalFan {
    var rpm: Double?, minimum: Double?, maximum: Double?
    var demand: Double? {
        guard let rpm, let minimum, let maximum, rpm.isFinite, minimum.isFinite, maximum.isFinite,
              rpm >= 0, rpm <= 20000, minimum >= 0, maximum > minimum, maximum <= 20000 else { return nil }
        return bounded((rpm - minimum) / (maximum - minimum), 0...1, fallback: 0)
    }
}
struct Sensors {
    var sampledAt = 0.0 // Monotonic seconds.
    var fanCount: Int? = nil
    var fans: [InternalFan] = []
    var cpu: Double? = nil, gpu: Double? = nil
    var cpuKey = "", gpuKey = ""
    var fanDemand: Double? {
        guard let fanCount, (1...2).contains(fanCount), fans.count >= fanCount else { return nil }
        let values = fans.prefix(fanCount).compactMap(\.demand)
        return values.count == fanCount ? values.max() : nil
    }
}
struct Target: Equatable {
    var first: UInt8 = 0, second: UInt8 = 0
    var reason = "Disabled"
}
struct Policy {
    private var temperatureRunning = false
    mutating func target(settings raw: Settings, sensors: Sensors, now: Double) -> Target {
        var settings = raw; settings.sanitize()
        guard settings.enabled else { temperatureRunning = false; return Target() }
        if settings.mode == .manual {
            return Target(first: byte(settings.manual1 / 100), second: byte(settings.manual2 / 100), reason: "Manual")
        }
        // Missing automatic inputs have an explicit cooling fallback; never masquerade as zero.
        guard now >= sensors.sampledAt, now - sensors.sampledAt <= 3 else { return fallback("Sensor data stale") }
        var base: Double
        switch settings.mode {
        case .rpm:
            guard let demand = sensors.fanDemand else { return fallback("Internal fan data unavailable") }
            base = demand
        case .temperature, .hybrid:
            guard let cpu = sensors.cpu, let gpu = sensors.gpu, cpu.isFinite, gpu.isFinite,
                  (0..<125).contains(cpu), (0..<125).contains(gpu) else {
                return fallback("Temperature data unavailable")
            }
            let temperature = max(cpu, gpu)
            if temperature >= settings.startTemperature { temperatureRunning = true }
            if temperature <= settings.startTemperature - 3 { temperatureRunning = false }
            base = temperatureRunning ? max(0.01, bounded(
                (temperature - settings.startTemperature) / (settings.fullTemperature - settings.startTemperature),
                0...1, fallback: 1)) : 0
            if settings.mode == .hybrid {
                guard let demand = sensors.fanDemand else { return fallback("Internal fan data unavailable") }
                base = max(base, demand)
            }
        case .manual: preconditionFailure("Handled above")
        }
        return Target(first: byte(base * settings.ratio1), second: byte(base * settings.ratio2), reason: settings.mode.rawValue)
    }
    private func fallback(_ reason: String) -> Target {
        Target(first: 255, second: 255, reason: "Fallback: \(reason); both fans 100%")
    }
    private func byte(_ value: Double) -> UInt8 { UInt8((bounded(value, 0...1, fallback: 1) * 255).rounded()) }
}

struct Telemetry: Equatable {
    var sequence: UInt32
    var rpm1: Int, rpm2: Int
    var pwm1: UInt8, pwm2: UInt8, faults: UInt8
    static func parse(_ line: String) -> Telemetry? {
        guard line.hasPrefix("STAT:") else { return nil }
        let parts = line.dropFirst(5).split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 6, parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let sequence = UInt32(parts[0]), let rpm1 = Int(parts[1]), let rpm2 = Int(parts[2]),
              (0...20000).contains(rpm1), (0...20000).contains(rpm2),
              let pwm1 = UInt8(parts[3]), let pwm2 = UInt8(parts[4]), let faults = UInt8(parts[5]), faults < 16 else { return nil }
        return Telemetry(sequence: sequence, rpm1: rpm1, rpm2: rpm2, pwm1: pwm1, pwm2: pwm2, faults: faults)
    }
}
struct Identity {
    let id: String
    let powerSwitches: Bool
    init?(_ line: String) {
        let parts = line.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "ID:MacFanController", parts[1] == "1", ["0", "1"].contains(parts[3]),
              parts[2].count == 16, parts[2].utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else { return nil }
        id = parts[2].lowercased()
        powerSwitches = parts[3] == "1"
    }
}
struct LineBuffer {
    private var bytes: [UInt8] = []
    private var discarding = false
    mutating func feed(_ chunk: [UInt8]) -> [String] {
        var result: [String] = []
        for byte in chunk {
            if byte == 10 {
                if bytes.last == 13 { bytes.removeLast() }
                if !discarding, let line = String(bytes: bytes, encoding: .ascii) { result.append(line) }
                bytes.removeAll(keepingCapacity: true); discarding = false
            } else if bytes.count >= 127 || (byte < 32 && byte != 13) || byte > 126 {
                discarding = true
            } else if !discarding { bytes.append(byte) }
        }
        return result
    }
}
