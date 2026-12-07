import Foundation
import Darwin
import SMCBridge

struct Candidate {
    var path: String
    var usbSerial: String = ""
}
struct Snapshot {
    var sensors = Sensors()
    var target = Target()
    var telemetry: Telemetry? = nil
    var status = "Disconnected"
    var path = ""
    var deviceID: String? = nil
    var powerCutoff: Bool? = nil
    var online = false
    var lastTelemetry: Double? = nil

    func sameDisplayState(as other: Snapshot) -> Bool {
        online == other.online &&
        status == other.status &&
        path == other.path &&
        deviceID == other.deviceID &&
        powerCutoff == other.powerCutoff &&
        target == other.target &&
        telemetry == other.telemetry &&
        sensors.sameReadings(as: other.sensors)
    }
}

// All mutable transport, SMC, and policy state is confined to this queue.
final class ControllerService {
    private let queue = DispatchQueue(label: "MacFanBar.hardware", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var fastPolling = false
    private var settings: Settings
    private var policy = Policy()
    private var state = Snapshot()
    private var lastEmitted: Snapshot?
    private var fd: Int32 = -1
    private var lines = LineBuffer()
    private var outgoing: [UInt8] = []
    private var pendingSequence: UInt32?
    private var sent: [UInt32: Double] = [:]
    private var sequence: UInt32 = 0
    private var acknowledged: UInt32?
    private var verified = false, suspended = false, terminated = false
    private var openedAt = 0.0, lastHello = -Double.infinity, lastCommand = -Double.infinity
    private var lastProgress = 0.0, lastSensors = -Double.infinity, nextDiscovery = 0.0
    private var rejectedUntil: [String: Double] = [:]
    private let candidates: () -> [Candidate]
    private let openPort: (String) -> Int32
    private let readSensors: () -> Sensors
    private let writePort: (Int32, [UInt8]) -> Int
    var onUpdate: ((Snapshot) -> Void)?

    init(settings: Settings, candidates: @escaping () -> [Candidate] = ControllerService.discover,
         openPort: @escaping (String) -> Int32 = { serial_open_path($0) },
         writePort: @escaping (Int32, [UInt8]) -> Int = { fd, bytes in
             bytes.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
         },
         readSensors: @escaping () -> Sensors = ControllerService.sample) {
        self.settings = settings; self.candidates = candidates; self.openPort = openPort
        self.writePort = writePort; self.readSensors = readSensors
    }
    func start() {
        queue.async { [self] in
            guard self.timer == nil, !self.terminated else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            self.timer = timer
            self.fastPolling = false
            timer.schedule(deadline: .now(), repeating: .milliseconds(1000), leeway: .milliseconds(200))
            timer.setEventHandler { [weak self] in self?.poll() }
            timer.resume()
        }
    }
    func configure(_ settings: Settings) {
        queue.async {
            self.settings = settings
            self.lastCommand = -.infinity // Apply slider and enable changes promptly.
            if !self.suspended && !self.terminated { self.poll() }
        }
    }
    func forgetDevice() {
        queue.async {
            self.settings.rememberedDevice = nil
            self.rejectedUntil.removeAll()
            self.disconnect("Device selection cleared")
            self.emit()
        }
    }
    func sleep() {
        queue.sync {
            self.suspended = true; self.stopAndClose("Sleeping")
        }
    }
    func wake() {
        queue.async {
            self.suspended = false; self.nextDiscovery = 0
            self.lastSensors = -.infinity; self.lastCommand = -.infinity
            self.updateTimerInterval(immediate: true)
        }
    }
    func shutdown() {
        queue.sync {
            guard !self.terminated else { return }
            self.terminated = true
            self.timer?.cancel(); self.timer = nil
            self.stopAndClose("Stopped"); smc_close()
        }
    }
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private func emit(force: Bool = false) {
        if !force, let lastEmitted, state.sameDisplayState(as: lastEmitted) { return }
        lastEmitted = state
        onUpdate?(state)
    }
    private func updateTimerInterval(immediate: Bool = false) {
        guard let timer else { return }
        let wantFast = fd >= 0
        guard wantFast != fastPolling || immediate else { return }
        fastPolling = wantFast
        if wantFast {
            timer.schedule(deadline: immediate ? .now() : .now() + .milliseconds(100),
                           repeating: .milliseconds(100), leeway: .milliseconds(20))
        } else {
            timer.schedule(deadline: immediate ? .now() : .now() + .milliseconds(1000),
                           repeating: .milliseconds(1000), leeway: .milliseconds(200))
        }
    }

    private func poll() {
        guard !suspended, !terminated else { return }
        var time = now
        if time - lastSensors >= 1 {
            state.sensors = readSensors()
            time = now // Sampling can take time; compare freshness against its completion.
            lastSensors = time
        }
        state.target = policy.target(settings: settings, sensors: state.sensors, now: time)
        defer { emit() }
        if fd < 0 {
            guard time >= nextDiscovery else { return }
            nextDiscovery = time + 1
            // USB serial gives stable enumeration order; protocol identity enforces remembered selection.
            let available = candidates().sorted { ($0.usbSerial, $0.path) < ($1.usbSerial, $1.path) }
            guard let candidate = available.first(where: { (rejectedUntil[$0.path] ?? 0) <= time }) else {
                state.status = settings.rememberedDevice == nil ? "No supported controller" : "Waiting for remembered controller"
                return
            }
            fd = openPort(candidate.path)
            guard fd >= 0 else { rejectedUntil[candidate.path] = time + 5; return }
            updateTimerInterval()
            state.path = candidate.path; state.status = "Identifying controller"
            openedAt = time; lastHello = -.infinity
        }
        var descriptor = pollfd(fd: fd, events: Int16(POLLIN | POLLOUT), revents: 0)
        if Darwin.poll(&descriptor, 1, 0) < 0 {
            if errno != EINTR { disconnect("Serial polling failed") }
            return
        }
        if descriptor.revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0 {
            disconnect("USB disconnected"); return
        }
        readAvailable(time)
        guard fd >= 0 else { return }
        if !verified {
            if time - openedAt > 3 { reject("Identity handshake timed out"); return }
            if time - lastHello >= 0.5 && outgoing.isEmpty {
                outgoing = Array("HELLO\n".utf8); lastHello = time
            }
        } else {
            if time - lastProgress > 3 { disconnect("Controller acknowledgement timed out"); return }
            if time - lastCommand >= 1 && outgoing.isEmpty {
                sequence &+= 1
                outgoing = Array("SET:\(sequence),\(state.target.pwm)\n".utf8)
                pendingSequence = sequence; lastCommand = time
            }
        }
        flush(time)
    }
    private func readAvailable(_ time: Double) {
        for _ in 0..<8 { // Bound work per poll under a noisy device.
            var buffer = [UInt8](repeating: 0, count: 256)
            let length = Darwin.read(fd, &buffer, buffer.count)
            if length < 0 {
                if errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR { disconnect("Serial read failed") }
                return
            }
            if length == 0 { return } // VMIN=0 permits an empty read without EOF.
            for line in lines.feed(Array(buffer.prefix(length))) {
                if !verified, let identity = Identity(line) {
                    guard settings.rememberedDevice == nil || settings.rememberedDevice == identity.id else {
                        reject("Different controller; waiting for remembered device"); return
                    }
                    verified = true; state.deviceID = identity.id
                    state.powerCutoff = identity.powerCutoff
                    settings.rememberedDevice = identity.id
                    lastProgress = time; lastCommand = -.infinity
                    state.status = "Waiting for command acknowledgement"
                } else if verified, let telemetry = Telemetry.parse(line), let sentAt = sent[telemetry.sequence], time - sentAt <= 3 {
                    // Only commands actually written on this connection can be acknowledged.
                    if let acknowledged, Int32(bitPattern: telemetry.sequence &- acknowledged) < 0 { continue }
                    if acknowledged != telemetry.sequence { acknowledged = telemetry.sequence; lastProgress = time }
                    if telemetry.faults & 4 != 0 { disconnect("Controller heartbeat expired"); return }
                    state.telemetry = telemetry; state.lastTelemetry = time; state.online = true
                    state.status = telemetry.faults & 3 == 0 ? "Connected" : "Tach/stall fault; both fans requested at 100%"
                }
            }
        }
    }
    private func flush(_ time: Double) {
        guard !outgoing.isEmpty else { return }
        let length = writePort(fd, outgoing)
        if length < 0 {
            if errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR { disconnect("Serial write failed") }
            return
        }
        outgoing.removeFirst(length)
        if outgoing.isEmpty, let pendingSequence {
            sent = sent.filter { time - $0.value <= 3 }
            sent[pendingSequence] = time
            self.pendingSequence = nil
        }
    }
    private func reject(_ reason: String) {
        rejectedUntil[state.path] = now + 10
        disconnect(reason)
    }
    private func disconnect(_ reason: String) {
        if fd >= 0 { Darwin.close(fd) }; fd = -1
        outgoing.removeAll(); lines = LineBuffer(); pendingSequence = nil; sent.removeAll()
        sequence = 0; acknowledged = nil; verified = false
        state.online = false; state.telemetry = nil; state.lastTelemetry = nil; state.deviceID = nil; state.path = ""
        state.status = reason; nextDiscovery = now + 1
        state.powerCutoff = nil
        updateTimerInterval()
    }
    private func stopAndClose(_ reason: String) {
        if fd >= 0 && verified {
            // Finish any partial frame before the stop frame. No blocking drain during sleep/quit.
            sequence &+= 1
            outgoing.append(contentsOf: "SET:\(sequence),0\n".utf8)
            flush(now)
        }
        disconnect(reason); emit(force: true)
    }
    static func discover() -> [Candidate] {
        var values = [SerialCandidate](repeating: SerialCandidate(), count: 16)
        let count = serial_candidates(&values, Int32(values.count))
        return values.prefix(Int(count)).map { value in
            var value = value
            let path = withUnsafePointer(to: &value.path) { String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self)) }
            let serial = withUnsafePointer(to: &value.serial) { String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self)) }
            return Candidate(path: path, usbSerial: serial)
        }
    }
    static func sample() -> Sensors {
        var metrics = smc_read_metrics()
        func optional(_ value: Float) -> Double? { value.isFinite ? Double(value) : nil }
        let fans = withUnsafePointer(to: &metrics.fans) { pointer -> [InternalFan] in
            let values = UnsafeRawPointer(pointer).assumingMemoryBound(to: FanMetrics.self)
            return (0..<2).map { InternalFan(rpm: optional(values[$0].rpm), minimum: optional(values[$0].minimum), maximum: optional(values[$0].maximum)) }
        }
        let cpuKey = withUnsafePointer(to: &metrics.cpuKey) { String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self)) }
        let gpuKey = withUnsafePointer(to: &metrics.gpuKey) { String(cString: UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self)) }
        return Sensors(sampledAt: ProcessInfo.processInfo.systemUptime, fanCount: metrics.fanCount >= 0 ? Int(metrics.fanCount) : nil,
                       fans: fans, cpu: optional(metrics.cpuTemp), gpu: optional(metrics.gpuTemp), cpuKey: cpuKey, gpuKey: gpuKey)
    }
}
