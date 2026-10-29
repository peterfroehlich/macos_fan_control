#include <Arduino.h>
#include <hardware/watchdog.h>
#include <pico/unique_id.h>
#include "Controller.h"

// Set to 0 for docs/hardware-simple.md (no 12V cutoff).
#ifndef FAN_POWER_CUTOFF
#define FAN_POWER_CUTOFF 1
#endif
static_assert(FAN_POWER_CUTOFF == 0 || FAN_POWER_CUTOFF == 1, "Cutoff must be 0 or 1");
// One transistor drives both PWM pins. One optional cutoff powers both fans.
constexpr uint8_t pwmPin = 2, enablePin = 6, tachPins[] = {3, 5};
volatile uint32_t pulses[2] = {}, lastEdge[2] = {};
uint32_t observedEdge[2] = {};
fan::Controller controller;
fan::Lines lines;
char deviceID[2 * PICO_UNIQUE_BOARD_ID_SIZE_BYTES + 1];
uint32_t lastTelemetry = 0;
bool watchdogReset = false;

void edge(int index) {
    uint32_t now = micros();
    if (uint32_t(now - lastEdge[index]) >= 250) { ++pulses[index]; lastEdge[index] = now; }
}
void tach1() { edge(0); }
void tach2() { edge(1); }

// Never wait for a host to drain USB. Dropped identity replies are retried by the host.
void sendLine(const char *line) {
    size_t length = strlen(line);
    if (Serial && Serial.availableForWrite() >= int(length)) Serial.write((const uint8_t *)line, length);
}
void setup() {
#if FAN_POWER_CUTOFF
    digitalWrite(enablePin, LOW); pinMode(enablePin, OUTPUT);
#endif
    digitalWrite(pwmPin, HIGH); pinMode(pwmPin, OUTPUT);
    for (int i = 0; i < 2; ++i) {
        pinMode(tachPins[i], INPUT); // External 10k pull-ups to 3V3.
    }
    analogWriteFreq(25000); analogWriteRange(255);
    attachInterrupt(digitalPinToInterrupt(tachPins[0]), tach1, FALLING);
    attachInterrupt(digitalPinToInterrupt(tachPins[1]), tach2, FALLING);
    pico_get_unique_board_id_string(deviceID, sizeof(deviceID));
    watchdogReset = watchdog_caused_reboot();
    watchdog_enable(2000, true);
    Serial.begin(115200);
    lastTelemetry = millis();
}
void loop() {
    uint32_t now = millis();
    fan::Command command;
    // Bounded work even if a host floods USB with malformed data.
    for (unsigned budget = 0; budget < 64 && Serial.available(); ++budget) {
        if (lines.feed(char(Serial.read()), command) && controller.accept(command, now) && command.hello) {
            char reply[64];
            snprintf(reply, sizeof(reply), "ID:MacFanController,2,%s,%u\n", deviceID, FAN_POWER_CUTOFF ? 1 : 0);
            sendLine(reply);
        }
    }
    // Observe motion continuously, independently of the telemetry interval.
    noInterrupts();
    uint32_t edges[2] = {lastEdge[0], lastEdge[1]};
    interrupts();
    for (int i = 0; i < 2; ++i)
        if (edges[i] != observedEdge[i]) {
            controller.observeMotion(i, now);
            observedEdge[i] = edges[i];
        }
    controller.update(now, bool(Serial));
    // Set PWM before enabling shared power; remove power immediately on stop.
#if FAN_POWER_CUTOFF
    if (!controller.output.enabled) digitalWrite(enablePin, LOW);
#endif
    analogWrite(pwmPin, 255 - controller.output.applied); // Common-emitter driver inverts.
#if FAN_POWER_CUTOFF
    if (controller.output.enabled) digitalWrite(enablePin, HIGH);
#endif
    uint32_t elapsed = now - lastTelemetry;
    if (elapsed >= 1000) {
        noInterrupts();
        uint32_t first = pulses[0], second = pulses[1]; pulses[0] = pulses[1] = 0;
        interrupts();
        lastTelemetry = now;
        char reply[96];
        uint32_t rpm1 = fan::rpm(first, elapsed), rpm2 = fan::rpm(second, elapsed);
        snprintf(reply, sizeof(reply), "STAT:%lu,%lu,%lu,%u,%u\n",
            (unsigned long)controller.sequence, (unsigned long)rpm1, (unsigned long)rpm2,
            controller.output.applied,
            controller.faults() | (watchdogReset ? 8 : 0));
        sendLine(reply);
    }
    watchdog_update();
}
