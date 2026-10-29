import Foundation
import Darwin

private final class FakeController {
    let master: Int32
    let path: String
    let queue = DispatchQueue(label: "test.fakeController")
    var timer: DispatchSourceTimer?
    var lines = LineBuffer()
    var allowIdentity = false
    var sawEarlySet = false
    var hasCommand = false
    var sequence: UInt32 = 0
    var pwm1 = 0, pwm2 = 0
    var lastSequence: UInt32?
    var stopReplies = false
    var transmit: [UInt8] = []
    let stopped = DispatchSemaphore(value: 0)
    init() throws {
        var master: Int32 = -1, slave: Int32 = -1
        var name = [CChar](repeating: 0, count: 256)
        guard openpty(&master, &slave, &name, nil, nil) == 0 else { throw NSError(domain: "openpty", code: Int(errno)) }
        self.master = master; path = String(cString: name)
        _ = fcntl(master, F_SETFL, O_NONBLOCK)
        close(slave)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(20))
        timer.setEventHandler { [weak self] in self?.poll() }
        self.timer = timer; timer.resume()
    }
    func shutdown() {
        queue.sync { timer?.cancel(); timer = nil; close(master) }
    }
    private func poll() {
        var bytes = [UInt8](repeating: 0, count: 256)
        let length = read(master, &bytes, bytes.count)
        if length > 0 {
            for line in lines.feed(Array(bytes.prefix(length))) {
                if line == "HELLO", allowIdentity, !stopReplies {
                    transmit += Array("ID:MacFanController,1,0123456789abcdef,0\n".utf8)
                    hasCommand = false
                } else if line.hasPrefix("SET:") {
                    if !allowIdentity { sawEarlySet = true }
                    let parts = line.dropFirst(4).split(separator: ",")
                    if parts.count == 3, let sequence = UInt32(parts[0]), let first = Int(parts[1]), let second = Int(parts[2]) {
                        self.sequence = sequence; pwm1 = first; pwm2 = second; hasCommand = true
                        if first == 0 && second == 0 { stopped.signal() }
                    }
                }
            }
        }
        if hasCommand, !stopReplies, lastSequence != sequence, transmit.isEmpty {
            // Include malformed data before the real response, and fragment every write.
            transmit += Array("STAT:bad\nSTAT:\(sequence),1200,900,\(pwm1),\(pwm2),0\n".utf8)
            lastSequence = sequence
        }
        if !transmit.isEmpty {
            let written = transmit.prefix(7).withUnsafeBytes { write(master, $0.baseAddress, $0.count) }
            if written > 0 { transmit.removeFirst(written) }
        }
    }
}

func transportTests() throws {
    let fake = try FakeController()
    defer { fake.shutdown() }
    var settings = Settings(); settings.enabled = true; settings.mode = .rpm
    var writes = 0
    let service = ControllerService(settings: settings, candidates: { [Candidate(path: fake.path)] },
        writePort: { fd, bytes in
            writes += 1
            if writes % 4 == 0 { errno = EAGAIN; return -1 }
            return bytes.prefix(8).withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        }, readSensors: {
            Sensors(sampledAt: ProcessInfo.processInfo.systemUptime, fanCount: 1,
                    fans: [InternalFan(rpm: 3000, minimum: 1000, maximum: 5000)])
        })
    defer { service.shutdown() }
    let online = DispatchSemaphore(value: 0), stale = DispatchSemaphore(value: 0)
    let lock = NSLock()
    var didConnect = false, didExpire = false
    service.onUpdate = { state in
        lock.lock(); defer { lock.unlock() }
        if state.online && !didConnect {
            expectEqual(state.powerSwitches, false)
            expectEqual(state.telemetry?.pwm1, 128)
            didConnect = true; online.signal()
        }
        if didConnect && !state.online && !didExpire && state.status.contains("timed out") {
            expectNil(state.telemetry)
            didExpire = true; stale.signal()
        }
    }
    service.start()
    // Allow several HELLO probes to pass without an identity. SET must remain absent.
    Thread.sleep(forTimeInterval: 0.7)
    fake.queue.sync { expectFalse(fake.sawEarlySet); fake.allowIdentity = true }
    expectEqual(online.wait(timeout: .now() + 5), .success)
    fake.queue.sync { fake.stopReplies = true }
    expectEqual(stale.wait(timeout: .now() + 5), .success)

    // A remembered identity mismatch must never receive actuator commands.
    let wrong = try FakeController()
    defer { wrong.shutdown() }
    wrong.queue.sync { wrong.allowIdentity = true }
    settings.rememberedDevice = "ffffffffffffffff"
    let other = ControllerService(settings: settings, candidates: { [Candidate(path: wrong.path)] },
                                  readSensors: { Sensors() })
    let rejected = DispatchSemaphore(value: 0)
    other.onUpdate = { state in if state.status.hasPrefix("Different controller") { rejected.signal() } }
    other.start()
    expectEqual(rejected.wait(timeout: .now() + 4), .success)
    other.shutdown()
    wrong.queue.sync { expectFalse(wrong.hasCommand) }
}
