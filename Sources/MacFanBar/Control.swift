import Foundation

enum ControlMode: String, Codable, CaseIterable {
    case rpm = "Internal fans", temperature = "Temperature", hybrid = "Fans + temperature", manual = "Manual"
}
struct CurvePoint: Codable, Equatable {
    var x: Double, y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}
enum CurveKind: CaseIterable {
    case fans, temperature
    /// Input range: internal fan demand in percent, or the hotter sensor in °C.
    var domain: ClosedRange<Double> { self == .fans ? 0...100 : 30...110 }
}
/// Piecewise-linear output curve, in percent. Left of the first point its output holds; right of
/// the last point the last output holds. Output below the firmware minimum means off.
struct FanCurve: Codable, Equatable {
    static let pointLimit = 2...6
    /// Firmware raises any nonzero request below this, so lower curve values turn the fans off.
    static let minimumOutput = 30.0
    var points: [CurvePoint]
    init(_ points: [CurvePoint]) { self.points = points }

    /// Reproduces `ratio` × a linear ramp from 0% at `start` to 100% at `full`, after the firmware
    /// minimum: off at `start`, the minimum just above it, then the ramp.
    static func scaled(from start: Double, to full: Double, ratio: Double) -> FanCurve {
        guard ratio > 0 else { return FanCurve([CurvePoint(start, 0), CurvePoint(full, 0)]) }
        let peak = max(minimumOutput, min(100, ratio * 100))
        let top = max(start + 2, start + (full - start) * peak / (ratio * 100))
        return FanCurve([CurvePoint(start, 0), CurvePoint(start + 1, minimumOutput), CurvePoint(top, peak)])
    }
    /// Interpolated curve value for `x`, before the off cutoff.
    func value(at x: Double) -> Double {
        guard let first = points.first, let last = points.last, x.isFinite else { return 100 }
        if x <= first.x { return first.y }
        for (a, b) in zip(points, points.dropFirst()) where x <= b.x {
            return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
        }
        return last.y
    }
    /// Requested output for `x`; 0 means off.
    func output(at x: Double) -> Double {
        let value = value(at: x)
        return value >= Self.minimumOutput ? value : 0
    }
    /// Lowest input at which the fans run; nil when they never do.
    var onset: Double? {
        guard let first = points.first else { return nil }
        if first.y >= Self.minimumOutput { return -.infinity }
        guard let (a, b) = zip(points, points.dropFirst()).first(where: { $0.1.y >= Self.minimumOutput }).map({ ($0.0, $0.1) })
        else { return nil }
        return a.x + (Self.minimumOutput - a.y) / (b.y - a.y) * (b.x - a.x)
    }
    /// Keeps finite points inside the domain, at least 1 unit apart, with output never decreasing.
    mutating func sanitize(in domain: ClosedRange<Double>, fallback: FanCurve) {
        var result: [CurvePoint] = []
        let sorted = points.filter { $0.x.isFinite && $0.y.isFinite }
            .map { CurvePoint(bounded($0.x, domain, fallback: domain.lowerBound), bounded($0.y, 0...100, fallback: 100)) }
            .sorted { $0.x < $1.x }
        for point in sorted where result.count < Self.pointLimit.upperBound {
            if let last = result.last {
                if point.x - last.x < 1 { continue }
                result.append(CurvePoint(point.x, max(point.y, last.y)))
            } else { result.append(point) }
        }
        points = result.count >= Self.pointLimit.lowerBound ? result : fallback.points
    }
}
struct Settings: Codable {
    /// Internal fans rarely exceed 60% of their range, so full output arrives there.
    static let defaultFanCurve = FanCurve([CurvePoint(0, 0), CurvePoint(1, 30), CurvePoint(60, 100)])
    static let defaultTemperatureCurve = FanCurve.scaled(from: 50, to: 85, ratio: 1)
    var enabled = true
    var mode = ControlMode.rpm
    var manual = 50.0
    var fanCurve = Settings.defaultFanCurve
    var temperatureCurve = Settings.defaultTemperatureCurve
    var rememberedDevice: String? = nil

    init() {}
    enum CodingKeys: String, CodingKey {
        case enabled, mode, manual, fanCurve, temperatureCurve, rememberedDevice
    }
    private enum LegacyKeys: String, CodingKey { case ratio, ratio1, ratio2, manual1, manual2, startTemperature, fullTemperature }
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        enabled = try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        mode = try values.decodeIfPresent(ControlMode.self, forKey: .mode) ?? .rpm
        manual = try values.decodeIfPresent(Double.self, forKey: .manual) ?? max(
            legacy.decodeIfPresent(Double.self, forKey: .manual1) ?? 50,
            legacy.decodeIfPresent(Double.self, forKey: .manual2) ?? 50)
        // Settings without curves carry a ratio and temperature thresholds; convert them to equivalent curves.
        let ratio = bounded(try legacy.decodeIfPresent(Double.self, forKey: .ratio) ?? max(
            legacy.decodeIfPresent(Double.self, forKey: .ratio1) ?? 1,
            legacy.decodeIfPresent(Double.self, forKey: .ratio2) ?? 1), 0...2, fallback: 1)
        let start = bounded(try legacy.decodeIfPresent(Double.self, forKey: .startTemperature) ?? 50, 30...80, fallback: 50)
        let full = bounded(try legacy.decodeIfPresent(Double.self, forKey: .fullTemperature) ?? 85, (start + 5)...110, fallback: 85)
        fanCurve = try values.decodeIfPresent(FanCurve.self, forKey: .fanCurve) ?? .scaled(from: 0, to: 100, ratio: ratio)
        temperatureCurve = try values.decodeIfPresent(FanCurve.self, forKey: .temperatureCurve) ?? .scaled(from: start, to: full, ratio: ratio)
        rememberedDevice = try values.decodeIfPresent(String.self, forKey: .rememberedDevice)
    }

    mutating func sanitize() {
        manual = bounded(manual, 0...100, fallback: 50)
        fanCurve.sanitize(in: CurveKind.fans.domain, fallback: Self.defaultFanCurve)
        temperatureCurve.sanitize(in: CurveKind.temperature.domain, fallback: Self.defaultTemperatureCurve)
    }
    static func load(_ defaults: UserDefaults = .standard) -> Settings {
        var value = defaults.data(forKey: "settings").flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
        value.sanitize()
        return value
    }
}
func bounded(_ value: Double, _ range: ClosedRange<Double>, fallback: Double) -> Double {
    value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
}
struct InternalFan: Equatable {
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
    func sameReadings(as other: Sensors) -> Bool {
        fanCount == other.fanCount && fans == other.fans &&
        cpu == other.cpu && gpu == other.gpu &&
        cpuKey == other.cpuKey && gpuKey == other.gpuKey
    }
    var fanDemand: Double? {
        guard let fanCount, (1...2).contains(fanCount), fans.count >= fanCount else { return nil }
        let values = fans.prefix(fanCount).compactMap(\.demand)
        return values.count == fanCount ? values.max() : nil
    }
}
struct Target: Equatable {
    var pwm: UInt8 = 0
    var reason = "Disabled"
}
struct Policy {
    private var temperatureRunning = false
    mutating func target(settings raw: Settings, sensors: Sensors, now: Double) -> Target {
        var settings = raw; settings.sanitize()
        guard settings.enabled else { temperatureRunning = false; return Target() }
        if settings.mode == .manual {
            return Target(pwm: byte(settings.manual / 100), reason: "Manual")
        }
        // Missing automatic inputs have an explicit cooling fallback; never masquerade as zero.
        guard now >= sensors.sampledAt, now - sensors.sampledAt <= 3 else { return fallback("Sensor data stale") }
        var base: Double
        switch settings.mode {
        case .rpm:
            guard let demand = sensors.fanDemand else { return fallback("Internal fan data unavailable") }
            base = settings.fanCurve.output(at: demand * 100) / 100
        case .temperature, .hybrid:
            guard let cpu = sensors.cpu, let gpu = sensors.gpu, cpu.isFinite, gpu.isFinite,
                  (0..<125).contains(cpu), (0..<125).contains(gpu) else {
                return fallback("Temperature data unavailable")
            }
            let temperature = max(cpu, gpu), curve = settings.temperatureCurve
            if let onset = curve.onset {
                if temperature >= onset { temperatureRunning = true }
                if temperature <= onset - 3 { temperatureRunning = false }
            } else { temperatureRunning = false }
            // Within the hysteresis band the fans keep the firmware minimum.
            base = temperatureRunning ? max(FanCurve.minimumOutput, curve.output(at: temperature)) / 100 : 0
            if settings.mode == .hybrid {
                guard let demand = sensors.fanDemand else { return fallback("Internal fan data unavailable") }
                base = max(base, settings.fanCurve.output(at: demand * 100) / 100)
            }
        case .manual: preconditionFailure("Handled above")
        }
        return Target(pwm: byte(base), reason: settings.mode.rawValue)
    }
    private func fallback(_ reason: String) -> Target {
        Target(pwm: 255, reason: "Fallback: \(reason); both fans 100%")
    }
    private func byte(_ value: Double) -> UInt8 { UInt8((bounded(value, 0...1, fallback: 1) * 255).rounded()) }
}

struct Telemetry: Equatable {
    var sequence: UInt32
    var rpm1: Int, rpm2: Int
    var pwm: UInt8, faults: UInt8
    static func parse(_ line: String) -> Telemetry? {
        guard line.hasPrefix("STAT:") else { return nil }
        let parts = line.dropFirst(5).split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 5, parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let sequence = UInt32(parts[0]), let rpm1 = Int(parts[1]), let rpm2 = Int(parts[2]),
              (0...20000).contains(rpm1), (0...20000).contains(rpm2),
              let pwm = UInt8(parts[3]), let faults = UInt8(parts[4]), faults < 16 else { return nil }
        return Telemetry(sequence: sequence, rpm1: rpm1, rpm2: rpm2, pwm: pwm, faults: faults)
    }
}
struct Identity {
    let id: String
    let powerCutoff: Bool
    init?(_ line: String) {
        let parts = line.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "ID:MacFanController", parts[1] == "2", ["0", "1"].contains(parts[3]),
              parts[2].count == 16, parts[2].utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else { return nil }
        id = parts[2].lowercased()
        powerCutoff = parts[3] == "1"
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
