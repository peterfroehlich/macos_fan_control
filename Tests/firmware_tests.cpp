#include "../firmware/dual_fan_controller/Controller.h"
#include <assert.h>
#include <stdio.h>
#include <string>
#include <random>

fan::Command command(const char *line) {
    fan::Command value;
    assert(fan::parse(line, value));
    return value;
}
int main() {
    fan::Command parsed;
    for (const char *bad : {"SET:0", "SET:1,256", "SET:1,-1", "SET:1,",
            "SET:1,0junk", "SET:4294967296,0", "SET:1,nan", "SET:+1,0"})
        assert(!fan::parse(bad, parsed));
    assert(fan::parse("SET:4294967295,255", parsed));
    fan::Lines lines;
    for (int i = 0; i < 10000; ++i) assert(!lines.feed('x', parsed));
    for (char c : std::string("HELLO\n")) assert(!lines.feed(c, parsed));
    bool received = false;
    for (char c : std::string("HELLO\r\n")) received = lines.feed(c, parsed) || received;
    assert(received && parsed.hello);

    fan::Controller controller;
    assert(!controller.accept(command("SET:1,100"), 0));
    assert(controller.accept(command("HELLO"), 0));
    assert(controller.accept(command("SET:4294967295,1"), 10));
    assert(controller.output.target == 77 && controller.output.applied == 255);
    assert(!controller.accept(command("SET:4294967295,1"), 1000));
    assert(!controller.accept(command("SET:4294967294,1"), 1000));
    assert(controller.lastHost == 10);
    assert(controller.accept(command("SET:0,100"), 1000)); // Wrap is newer.
    controller.observeMotion(0, 1000); controller.observeMotion(1, 1000);
    controller.update(1000, true);
    assert(controller.output.applied == 252);
    // Only fan 1 stalls. Shared power must preserve cooling from the healthy fan.
    controller.observeMotion(1, 4010);
    controller.update(4010, true);
    assert(controller.stalled[0] && !controller.stalled[1]);
    assert(controller.output.enabled && controller.output.applied == 255);
    assert(controller.faults() == 1);
    assert(controller.accept(command("SET:1,100"), 4020));
    controller.observeMotion(0, 4020); controller.observeMotion(1, 4020);
    controller.update(4050, true);
    assert(controller.output.applied == 255 && controller.stalled[0]); // Latch survives restored tach.
    assert(controller.accept(command("SET:2,0"), 4060));
    assert(controller.faults() == 0 && !controller.output.enabled && controller.output.applied == 0);
    assert(controller.accept(command("SET:3,255"), 4070));
    controller.update(4071, false);
    assert(!controller.output.enabled && !controller.identified);

    fan::Controller heartbeat;
    heartbeat.accept(command("HELLO"), UINT32_MAX - 2000);
    heartbeat.accept(command("SET:1,255"), UINT32_MAX - 2000);
    heartbeat.observeMotion(0, 2999); heartbeat.observeMotion(1, 2999);
    heartbeat.update(2999, true); // 5000ms across millis() wrap.
    assert(heartbeat.timedOut && !heartbeat.output.enabled);
    assert(!heartbeat.accept(command("SET:2,255"), 3000)); // New handshake required.

    fan::Controller stalled;
    stalled.accept(command("HELLO"), 0); stalled.accept(command("SET:1,50"), 1);
    stalled.update(3001, true);
    assert(stalled.faults() == 3 && stalled.output.applied == 255);
    stalled.update(5001, true); // Host timeout overrides even a latched full-speed fallback.
    assert(!stalled.output.enabled && stalled.output.applied == 0);
    stalled.accept(command("HELLO"), 5002);
    stalled.accept(command("SET:1,0"), 5003);
    assert(stalled.faults() == 0);
    assert(!fan::parse("SET:1,100,200", parsed)); // Retired independent-output protocol.
    assert(fan::rpm(100, 1250) == 2400);
    assert(fan::rpm(10, 0) == 0);

    // Exercise arbitrary framing under sanitizers, including embedded NULs and overlong input.
    std::mt19937 random(42);
    for (int i = 0; i < 200000; ++i) lines.feed(char(random() & 255), parsed);
    puts("Firmware shared PWM/power, stall fallback, heartbeat, sequence, framing, and RPM tests passed.");
}
