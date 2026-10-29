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
    for (const char *bad : {"SET:0,0", "SET:1,256,0", "SET:1,-1,0", "SET:1,0,",
            "SET:1,0,0junk", "SET:4294967296,0,0", "SET:1,nan,0", "SET:+1,0,0"})
        assert(!fan::parse(bad, parsed));
    assert(fan::parse("SET:4294967295,0,255", parsed));
    fan::Lines lines;
    for (int i = 0; i < 10000; ++i) assert(!lines.feed('x', parsed));
    for (char c : std::string("HELLO\n")) assert(!lines.feed(c, parsed));
    bool received = false;
    for (char c : std::string("HELLO\r\n")) received = lines.feed(c, parsed) || received;
    assert(received && parsed.hello);

    fan::Controller controller;
    assert(!controller.accept(command("SET:1,100,200"), 0));
    assert(controller.accept(command("HELLO"), 0));
    assert(controller.accept(command("SET:4294967295,1,200"), 10));
    assert(controller.channels[0].target == 77 && controller.channels[0].applied == 255);
    assert(!controller.accept(command("SET:4294967295,1,200"), 1000));
    assert(!controller.accept(command("SET:4294967294,1,200"), 1000));
    assert(controller.lastHost == 10);
    assert(controller.accept(command("SET:0,100,200"), 1000)); // Wrap is newer.
    controller.channels[0].motion = controller.channels[1].motion = 1000;
    controller.update(1000, true);
    assert(controller.channels[0].applied == 252);
    controller.update(5010, true);
    assert(controller.channels[0].stalled && !controller.channels[0].enabled);
    assert(controller.accept(command("SET:1,100,200"), 5010));
    assert(!controller.channels[0].enabled); // Fault is latched.
    assert(controller.accept(command("SET:2,0,0"), 5020));
    assert(controller.faults() == 0);
    assert(controller.accept(command("SET:3,255,255"), 5030));
    controller.update(5031, false);
    assert(!controller.channels[0].enabled && !controller.identified);

    fan::Controller heartbeat;
    heartbeat.accept(command("HELLO"), UINT32_MAX - 2000);
    heartbeat.accept(command("SET:1,255,255"), UINT32_MAX - 2000);
    heartbeat.channels[0].motion = heartbeat.channels[1].motion = 2999;
    heartbeat.update(2999, true); // 5000ms across millis() wrap.
    assert(heartbeat.timedOut && !heartbeat.channels[0].enabled);
    assert(!heartbeat.accept(command("SET:2,255,255"), 3000)); // New handshake required.
    assert(fan::rpm(100, 1250) == 2400);
    assert(fan::rpm(10, 0) == 0);

    // Exercise arbitrary framing under sanitizers, including embedded NULs and overlong input.
    std::mt19937 random(42);
    for (int i = 0; i < 200000; ++i) lines.feed(char(random() & 255), parsed);
    puts("Firmware parser, timing, startup, stall, sequence, and shutdown tests passed.");
}
