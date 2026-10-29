#pragma once
#include <stdint.h>
#include <stddef.h>
#include <string.h>

namespace fan {
constexpr uint32_t hostTimeoutMs = 5000;
constexpr uint8_t minimumDuty = 77; // 30%; calibrate for the selected fan.
constexpr uint32_t startupMs = 750, stallMs = 3000;

struct Command { bool hello = false; uint32_t sequence = 0; uint8_t duty = 0; };
inline bool number(const char *&p, uint32_t maximum, uint32_t &value) {
    if (*p < '0' || *p > '9') return false;
    value = 0;
    do {
        const uint32_t digit = uint32_t(*p++ - '0');
        if (value > maximum / 10 || (value == maximum / 10 && digit > maximum % 10)) return false;
        value = value * 10 + digit;
    } while (*p >= '0' && *p <= '9');
    return true;
}
inline bool parse(const char *line, Command &out) {
    Command command;
    if (strcmp(line, "HELLO") == 0) { command.hello = true; out = command; return true; }
    if (strncmp(line, "SET:", 4) != 0) return false;
    const char *p = line + 4;
    uint32_t duty;
    if (!number(p, UINT32_MAX, command.sequence) || *p++ != ',') return false;
    if (!number(p, 255, duty) || *p != '\0') return false;
    command.duty = uint8_t(duty);
    out = command;
    return true;
}

// Discard an overflowing or non-ASCII line in its entirety; never parse its suffix.
struct Lines {
    char buffer[80] = {};
    size_t length = 0;
    bool discard = false;
    bool feed(char byte, Command &command) {
        if (byte == '\n') {
            if (length && buffer[length - 1] == '\r') --length;
            buffer[length] = 0;
            bool valid = !discard && parse(buffer, command);
            length = 0; discard = false;
            return valid;
        }
        if ((byte < 32 && byte != '\r') || byte > 126 || length >= sizeof(buffer) - 1) discard = true;
        if (!discard) buffer[length++] = byte;
        return false;
    }
};
struct Channel {
    uint8_t target = 0, applied = 0;
    bool enabled = false;
    uint32_t started = 0;
    void stop() {
        target = applied = 0; enabled = false;
    }
    void request(uint8_t duty, uint32_t now) {
        if (!duty) { stop(); return; }
        target = duty < minimumDuty ? minimumDuty : duty;
        if (!enabled) { enabled = true; started = now; applied = 255; }
    }
    void update(uint32_t now, bool forceFullSpeed) {
        if (!enabled) return;
        if (forceFullSpeed || uint32_t(now - started) < startupMs) { applied = 255; return; }
        if (applied < target) applied = uint8_t(target - applied <= 3 ? target : applied + 3);
        else if (applied > target) applied = uint8_t(applied - target <= 3 ? target : applied - 3);
    }
};
struct Controller {
    Channel output; // Both fans share this PWM and (optionally) this power switch.
    bool stalled[2] = {};
    uint32_t motion[2] = {};
    bool identified = false, hasCommand = false, timedOut = false;
    uint32_t sequence = 0, lastHost = 0, lastRamp = 0;
    void stop() { output.stop(); }
    void observeMotion(unsigned index, uint32_t now) {
        if (index < 2 && output.enabled) motion[index] = now;
    }
    bool accept(const Command &command, uint32_t now) {
        if (command.hello) {
            stop(); identified = true; hasCommand = false; sequence = 0;
            return true;
        }
        if (!identified || (hasCommand && (int32_t)(command.sequence - sequence) <= 0)) return false;
        sequence = command.sequence; hasCommand = true; lastHost = now; timedOut = false;
        if (!command.duty) stalled[0] = stalled[1] = false;
        if (command.duty && !output.enabled) motion[0] = motion[1] = now;
        output.request(command.duty, now);
        return true;
    }
    void update(uint32_t now, bool usbConnected) {
        if (!usbConnected || (hasCommand && uint32_t(now - lastHost) >= hostTimeoutMs)) {
            if (hasCommand) timedOut = true;
            stop(); hasCommand = false; identified = false;
        }
        if (uint32_t(now - lastRamp) >= 25) {
            lastRamp = now;
            if (output.enabled)
                for (unsigned i = 0; i < 2; ++i)
                    if (uint32_t(now - motion[i]) >= stallMs) stalled[i] = true;
            // Preserve cooling from the healthy fan; a shared switch cannot isolate a stalled fan.
            output.update(now, stalled[0] || stalled[1]);
        }
    }
    uint8_t faults() const {
        return (stalled[0] ? 1 : 0) | (stalled[1] ? 2 : 0) | (timedOut ? 4 : 0);
    }
};
inline uint32_t rpm(uint32_t pulses, uint32_t elapsedMs, uint32_t pulsesPerRevolution = 2) {
    return elapsedMs && pulsesPerRevolution ? uint32_t(uint64_t(pulses) * 60000 / elapsedMs / pulsesPerRevolution) : 0;
}
} // namespace fan
