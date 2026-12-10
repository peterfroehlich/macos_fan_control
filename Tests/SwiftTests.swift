import Foundation

final class ControlTests {
    private var sensors: Sensors {
        Sensors(sampledAt: 10, fanCount: 2, fans: [
            InternalFan(rpm: 3000, minimum: 1000, maximum: 5000),
            InternalFan(rpm: 3000, minimum: 2000, maximum: 4000)
        ], cpu: 60, gpu: 55)
    }
    func testFanNormalizationAndCurve() {
        var policy = Policy(), settings = Settings()
        settings.enabled = true; settings.fanCurve = FanCurve([CurvePoint(0, 30), CurvePoint(100, 50)])
        let output = policy.target(settings: settings, sensors: sensors, now: 11)
        expectEqual(output.pwm, 102)
        settings.fanCurve = FanCurve([CurvePoint(60, 0), CurvePoint(100, 50)])
        expectEqual(policy.target(settings: settings, sensors: sensors, now: 11).pwm, 0)
        // Curve values below the firmware minimum turn the fans off instead of being raised to it.
        settings.fanCurve = FanCurve([CurvePoint(0, 0), CurvePoint(100, 60)])
        expectEqual(policy.target(settings: settings, sensors: sensors, now: 11).pwm, 77)
        expectEqual(settings.fanCurve.output(at: 49), 0)
        var input = sensors
        input.fans[1].rpm = 3500
        expectEqual(input.fanDemand, 0.75)
    }
    func testMissingAndStaleSensorsAreNotZero() {
        var policy = Policy(), settings = Settings()
        settings.enabled = true; settings.fanCurve = FanCurve([CurvePoint(0, 0), CurvePoint(100, 0)])
        let missing = policy.target(settings: settings, sensors: Sensors(), now: 10)
        expectEqual(missing.pwm, 255); expectTrue(missing.reason.hasPrefix("Fallback:"))
        expectEqual(policy.target(settings: settings, sensors: sensors, now: 14).pwm, 255)
        var input = sensors; input.fans[1].maximum = .nan
        expectNil(input.fanDemand)
        input = sensors; input.fanCount = 3
        expectNil(input.fanDemand)
        settings.enabled = false
        expectEqual(policy.target(settings: settings, sensors: input, now: 14), Target())
    }
    func testManualClampsNonfiniteAndDoesNotNeedSensors() {
        var policy = Policy(), settings = Settings()
        settings.enabled = true; settings.mode = .manual
        settings.manual = .nan
        let output = policy.target(settings: settings, sensors: Sensors(), now: 100)
        expectEqual(output.pwm, 128)
    }
    func testValidStoppedFanAndOneFanMachine() {
        var input = sensors
        input.fanCount = 1; input.fans[0].rpm = 0; input.fans[1].rpm = nil
        expectEqual(input.fanDemand, 0)
    }
    func testTemperatureHysteresisAndHybridDemand() {
        var policy = Policy(), settings = Settings(), input = sensors
        settings.enabled = true; settings.mode = .temperature
        input.cpu = 49; input.gpu = 40
        expectEqual(policy.target(settings: settings, sensors: input, now: 11).pwm, 0)
        input.cpu = 51
        expectGreater(policy.target(settings: settings, sensors: input, now: 11).pwm, 0)
        input.cpu = 49
        expectGreater(policy.target(settings: settings, sensors: input, now: 11).pwm, 0)
        input.cpu = 47
        expectEqual(policy.target(settings: settings, sensors: input, now: 11).pwm, 0)
        settings.mode = .hybrid
        expectEqual(policy.target(settings: settings, sensors: input, now: 11).pwm, 225)
        input.gpu = nil
        expectEqual(policy.target(settings: settings, sensors: input, now: 11).pwm, 255)
    }
    func testSettingsLoadKeepsEnabledSwitch() throws {
        let name = "MacFanBar.tests.\(UUID().uuidString)"
        let defaults = try unwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        expectTrue(Settings.load(defaults).enabled)
        var settings = Settings(); settings.enabled = false
        settings.fanCurve = FanCurve([CurvePoint(0, 0), CurvePoint(100, 900)])
        defaults.set(try JSONEncoder().encode(settings), forKey: "settings")
        let restored = Settings.load(defaults)
        expectFalse(restored.enabled); expectEqual(restored.fanCurve.points.last, CurvePoint(100, 100))
    }
    func testLegacySettingsMigration() throws {
        let data = Data(#"{"enabled":true,"ratio1":0.5,"ratio2":1.5,"manual1":20,"manual2":70}"#.utf8)
        let migrated = try JSONDecoder().decode(Settings.self, from: data)
        expectEqual(migrated.fanCurve.output(at: 0), 0); expectEqual(migrated.fanCurve.output(at: 1), 30)
        expectEqual(migrated.fanCurve.output(at: 90), 100)
        expectEqual(migrated.manual, 70)
        let roundtrip = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(migrated))
        expectEqual(roundtrip.fanCurve, migrated.fanCurve)
        // Ratio and temperature thresholds become equivalent curves.
        let ratioData = Data(#"{"ratio":0.5,"startTemperature":40,"fullTemperature":60}"#.utf8)
        let curves = try JSONDecoder().decode(Settings.self, from: ratioData)
        expectEqual(curves.fanCurve.output(at: 0), 0); expectEqual(curves.fanCurve.output(at: 100), 50)
        expectEqual(curves.temperatureCurve.output(at: 39), 0); expectEqual(curves.temperatureCurve.output(at: 60), 50)
        expectEqual(curves.temperatureCurve.onset, 41)
        let off = try JSONDecoder().decode(Settings.self, from: Data(#"{"ratio":0}"#.utf8))
        expectNil(off.fanCurve.onset)
    }
    func testCurveSanitizeAndOnset() {
        var curve = FanCurve([CurvePoint(.nan, 10), CurvePoint(60, 20), CurvePoint(20, 50), CurvePoint(60.5, 90), CurvePoint(200, 70)])
        curve.sanitize(in: 0...100, fallback: Settings.defaultFanCurve)
        expectEqual(curve.points, [CurvePoint(20, 50), CurvePoint(60, 50), CurvePoint(100, 70)])
        expectEqual(curve.output(at: 0), 50); expectEqual(curve.output(at: 80), 60)
        expectEqual(curve.onset, -.infinity)
        let low = FanCurve([CurvePoint(10, 0), CurvePoint(50, 20)])
        expectNil(low.onset); expectEqual(low.output(at: 50), 0)
        expectEqual(FanCurve([CurvePoint(10, 0), CurvePoint(50, 60)]).onset, 30)
        var single = FanCurve([CurvePoint(10, 10)])
        single.sanitize(in: 0...100, fallback: Settings.defaultFanCurve)
        expectEqual(single, Settings.defaultFanCurve)
        var policy = Policy(), settings = Settings(), input = sensors
        settings.enabled = true; settings.mode = .temperature
        settings.temperatureCurve = FanCurve([CurvePoint(55, 0), CurvePoint(60, 30), CurvePoint(80, 100)])
        input.cpu = 61; input.gpu = 40
        expectGreater(policy.target(settings: settings, sensors: input, now: 11).pwm, 0)
        input.cpu = 58
        expectEqual(policy.target(settings: settings, sensors: input, now: 11).pwm, 77)
        input.cpu = 57
        expectEqual(policy.target(settings: settings, sensors: input, now: 11).pwm, 0)
    }
    func testStrictProtocolAndCapabilities() throws {
        let report = try unwrap(Telemetry.parse("STAT:4294967295,1200,900,77,8"))
        expectEqual(report.sequence, .max); expectEqual(report.pwm, 77)
        for invalid in ["STAT:1,2,3,4", "STAT:1,2,3,256,0", "STAT:1,2,3,0,16",
                        "STAT:1,2,30000,0,0", "STAT:1,-2,3,0,0", "STAT:1,2,3,0,0junk",
                        "STAT:1,,3,0,0", "STAT:+1,2,3,0,0", "STAT:1,2,3,0,0,0"] {
            expectNil(Telemetry.parse(invalid), invalid)
        }
        expectEqual(Identity("ID:MacFanController,2,0123456789ABCDEF,0")?.powerCutoff, false)
        expectEqual(Identity("ID:MacFanController,2,0123456789ABCDEF,1")?.id, "0123456789abcdef")
        expectNil(Identity("ID:MacFanController,1,0123456789abcdef,1"))
        expectNil(Identity("ID:MacFanController,2,wrong,1"))
    }
    func testFragmentedOverflowAndNonASCIIFraming() {
        var buffer = LineBuffer()
        expectTrue(buffer.feed(Array("STAT:1,12".utf8)).isEmpty)
        expectEqual(buffer.feed(Array("00,0,77,0\r\nHELLO\n".utf8)), ["STAT:1,1200,0,77,0", "HELLO"])
        expectTrue(buffer.feed([UInt8](repeating: 65, count: 10000)).isEmpty)
        expectEqual(buffer.feed(Array("HELLO\nOK\n".utf8)), ["OK"])
        expectEqual(buffer.feed([255, 65, 10, 66, 10]), ["B"])
    }
}

func expectTrue(_ value: @autoclosure () -> Bool, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
    if !value() { fatalError("Expectation failed: \(message)", file: (file), line: line) }
}
func expectFalse(_ value: @autoclosure () -> Bool, file: StaticString = #filePath, line: UInt = #line) {
    expectTrue(!value(), file: file, line: line)
}
func expectEqual<T: Equatable>(_ actual: T, _ expected: T, file: StaticString = #filePath, line: UInt = #line) {
    expectTrue(actual == expected, "\(actual) != \(expected)", file: file, line: line)
}
func expectGreater<T: Comparable>(_ actual: T, _ expected: T, file: StaticString = #filePath, line: UInt = #line) {
    expectTrue(actual > expected, file: file, line: line)
}
func expectNil<T>(_ value: T?, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
    expectTrue(value == nil, message, file: file, line: line)
}
func unwrap<T>(_ value: T?) throws -> T {
    guard let value else { throw NSError(domain: "TestUnwrap", code: 1) }; return value
}

@main
enum TestRunner {
    @MainActor static func main() throws {
        let tests = ControlTests()
        tests.testFanNormalizationAndCurve()
        tests.testMissingAndStaleSensorsAreNotZero()
        tests.testManualClampsNonfiniteAndDoesNotNeedSensors()
        tests.testValidStoppedFanAndOneFanMachine()
        tests.testTemperatureHysteresisAndHybridDemand()
        try tests.testSettingsLoadKeepsEnabledSwitch()
        try tests.testLegacySettingsMigration()
        tests.testCurveSanitizeAndOnset()
        try tests.testStrictProtocolAndCapabilities()
        tests.testFragmentedOverflowAndNonASCIIFraming()
        try viewModelTests()
        try transportTests()
        print("Swift view-model, policy, framing, and PTY transport tests passed.")
    }
}
