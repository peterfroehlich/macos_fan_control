import Foundation

final class ControlTests {
    private var sensors: Sensors {
        Sensors(sampledAt: 10, fanCount: 2, fans: [
            InternalFan(rpm: 3000, minimum: 1000, maximum: 5000),
            InternalFan(rpm: 3000, minimum: 2000, maximum: 4000)
        ], cpu: 60, gpu: 55)
    }
    func testIndependentFanNormalizationAndRatios() {
        var policy = Policy(), settings = Settings()
        settings.enabled = true; settings.ratio1 = 2; settings.ratio2 = 0.5
        let output = policy.target(settings: settings, sensors: sensors, now: 11)
        expectEqual(output.first, 255); expectEqual(output.second, 64)
        var input = sensors
        input.fans[1].rpm = 3500
        expectEqual(input.fanDemand, 0.75)
    }
    func testMissingAndStaleSensorsAreNotZero() {
        var policy = Policy(), settings = Settings()
        settings.enabled = true; settings.ratio1 = 0
        let missing = policy.target(settings: settings, sensors: Sensors(), now: 10)
        expectEqual(missing.first, 255); expectTrue(missing.reason.hasPrefix("Fallback:"))
        expectEqual(policy.target(settings: settings, sensors: sensors, now: 14).second, 255)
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
        settings.manual1 = 200; settings.manual2 = .nan
        let output = policy.target(settings: settings, sensors: Sensors(), now: 100)
        expectEqual(output.first, 255); expectEqual(output.second, 128)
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
        expectEqual(policy.target(settings: settings, sensors: input, now: 11).first, 0)
        input.cpu = 51
        expectGreater(policy.target(settings: settings, sensors: input, now: 11).first, 0)
        input.cpu = 49
        expectGreater(policy.target(settings: settings, sensors: input, now: 11).first, 0)
        input.cpu = 47
        expectEqual(policy.target(settings: settings, sensors: input, now: 11).first, 0)
        settings.mode = .hybrid
        expectEqual(policy.target(settings: settings, sensors: input, now: 11).first, 128)
        input.gpu = nil
        expectEqual(policy.target(settings: settings, sensors: input, now: 11).first, 255)
    }
    func testSettingsLoadNeverAutomaticallyEnablesFans() throws {
        let name = "MacFanBar.tests.\(UUID().uuidString)"
        let defaults = try unwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var settings = Settings(); settings.enabled = true; settings.ratio1 = 9
        defaults.set(try JSONEncoder().encode(settings), forKey: "settings")
        let restored = Settings.load(defaults)
        expectFalse(restored.enabled); expectEqual(restored.ratio1, 2)
    }
    func testStrictProtocolAndCapabilities() throws {
        let report = try unwrap(Telemetry.parse("STAT:4294967295,1200,900,77,255,8"))
        expectEqual(report.sequence, .max); expectEqual(report.pwm1, 77)
        for invalid in ["STAT:1,2,3,4,5", "STAT:1,2,3,256,0,0", "STAT:1,2,3,0,0,16",
                        "STAT:1,2,30000,0,0,0", "STAT:1,-2,3,0,0,0", "STAT:1,2,3,0,0,0junk",
                        "STAT:1,,3,0,0,0", "STAT:+1,2,3,0,0,0"] {
            expectNil(Telemetry.parse(invalid), invalid)
        }
        expectEqual(Identity("ID:MacFanController,1,0123456789ABCDEF,0")?.powerSwitches, false)
        expectEqual(Identity("ID:MacFanController,1,0123456789ABCDEF,1")?.id, "0123456789abcdef")
        expectNil(Identity("ID:MacFanController,2,0123456789abcdef,1"))
        expectNil(Identity("ID:MacFanController,1,wrong,1"))
    }
    func testFragmentedOverflowAndNonASCIIFraming() {
        var buffer = LineBuffer()
        expectTrue(buffer.feed(Array("STAT:1,12".utf8)).isEmpty)
        expectEqual(buffer.feed(Array("00,0,77,0,0\r\nHELLO\n".utf8)), ["STAT:1,1200,0,77,0,0", "HELLO"])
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
    static func main() throws {
        let tests = ControlTests()
        tests.testIndependentFanNormalizationAndRatios()
        tests.testMissingAndStaleSensorsAreNotZero()
        tests.testManualClampsNonfiniteAndDoesNotNeedSensors()
        tests.testValidStoppedFanAndOneFanMachine()
        tests.testTemperatureHysteresisAndHybridDemand()
        try tests.testSettingsLoadNeverAutomaticallyEnablesFans()
        try tests.testStrictProtocolAndCapabilities()
        tests.testFragmentedOverflowAndNonASCIIFraming()
        try transportTests()
        print("Swift policy, framing, and PTY transport tests passed.")
    }
}
