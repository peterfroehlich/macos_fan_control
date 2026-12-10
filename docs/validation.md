# Validation

## Automated checks

Run `sh scripts/test.sh`. Swift tests exercise production control policy, invalid settings, sensor validity, temperature hysteresis, strict identity/telemetry parsing, and overflow recovery. PTY integration tests use a fake USB controller, not physical hardware, to check identification before actuation, fragmented frames, partial writes, EAGAIN retry, stale acknowledgement expiry, and rejection of a different remembered device. The Swift test runner uses Foundation/Darwin directly so Command Line Tools installations do not need XCTest.

View-model regression tests exercise the first connected-controller snapshot, identity persistence, repeated telemetry updates, and nested settings edits from UI bindings. Settings are sanitized before publishing; validation must never mutate a published property from its own observer. This covers the stack overflow that previously occurred when the controller was first remembered.

The dashboard was rendered from the production SwiftUI views in connected, offline, and cooling-fallback states to check text sizing and layout. A native NSPopover interaction check opened the footer gear with a mouse event, verified the dashboard stayed open, and selected a control mode through the configuration view; the real view model updated. The configuration footer remains visible while expanded sections scroll. See [UI previews](ui/README.md).

C++ tests compile the production firmware parser/controller with address and undefined-behavior sanitizers. They cover malformed/overlong input, sequence ordering and wrap, heartbeat timing across millis wrap, shared startup boost, duty floor, independent tach/stall latches, full-speed fault fallback, latch reset, immediate shared disconnect stop, elapsed-time RPM, and random byte streams.

Run `sh scripts/build-app.sh` and compile both firmware profiles with `sh scripts/build-firmware.sh simple` and `sh scripts/build-firmware.sh switched`. Building and tests do not flash hardware or start the fan-control app.

The initial protocol-1 local verification used Swift 6.4 / macOS SDK 27, Arduino CLI 1.5.1, and Arduino-Pico 6.3.1. The release app builds and passes bundle/signature validation. Read-only diagnostics on the development Mac returned two fans with distinct maximum RPM values and candidate CPU/GPU temperatures; the temperature key meanings have not been independently bench-validated.

Arduino CLI's bundled `ctags` 5.8-arduino11 was Intel-only on this Apple Silicon Mac without Rosetta. For local verification, the same [Arduino ctags source tag](https://github.com/arduino/ctags/tree/5.8-arduino11) was compiled natively inside `.build/tools/`, with its `__unused__` macro renamed to `CTAGS_UNUSED` to avoid a current macOS system-header collision. Only the isolated `.build/arduino/` installation's helper was replaced. No system tools or user Arduino installation were changed. If your CLI reports “bad CPU type” for ctags, it needs a compatible native helper or an environment able to run its bundled helper before firmware compilation can proceed.

## Bench checklist (requires the built hardware)

1. With all power removed, check connector orientation, polarity, resistor values, transistor pinouts, and continuity. Confirm 12V cannot reach any Pico supply or GPIO pin. Confirm the PSU/fuse/wires can handle the actual fans' simultaneous startup current.
2. Power the Pico over USB without fan power. Inspect PWM GPIO and transistor collector waveforms with a scope. Then power the fans and verify the actual fan-side frequency (25kHz), low voltage, rise/fall edges, and correct inversion at 0%, 30%, 50%, and 100%, with both fans connected to the shared driver.
3. For switched wiring, measure the fan +12V rail with USB absent, during BOOTSEL/reset, and with each channel disabled. Both fan supplies must turn off together. Enable fans and confirm the one switch powers both, while GP4 and GP7 remain unused. Inspect gate voltage, switch heating, startup current, and supply droop.
4. For simple wiring, measure and record each fan's behavior at 0% and with USB unplugged while 12V remains connected. Verify that the behavior is acceptable; shutdown is not guaranteed.
5. Confirm startup at the 30% minimum from a stationary rotor. Adjust `minimumDuty`, `startupMs`, and the stall timeout in `Controller.h` to the selected fans if necessary. Compare reported RPM with a reference and verify pulses/revolution.
6. Disconnect a tach lead to simulate missing motion. Check the correct per-fan stall latch, shared output at 100% so the healthy fan keeps running, and reset by a shared zero command. Repeat for each tach input; do not join them. Confirm host silence still turns shared power off despite a latched stall. Avoid physically obstructing a live rotor. Reconnect tach and restart.
7. Test host silence while leaving USB power present, sleep/wake, quit/relaunch, unplug/replug, firmware reset, and Mac restart. Check the five-second firmware deadline and that the app clears stale applied PWM/RPM. Verify the enable switch keeps its last state after app relaunch.
8. Feed incomplete, malformed, overlong and continuous no-newline serial data. The firmware must still stop on heartbeat expiry. Stop reading telemetry; controller output handling and watchdog servicing must continue.
9. Plug in an unrelated serial device and a second Pico. Confirm no SET is sent to an unidentified or differently remembered controller. Confirm firmware version mismatches stay offline.
10. Run read-only diagnostics on the actual Mac. Verify internal fan min/max and temperature key meanings against an independent trusted sensor tool before enabling temperature-based control. Test unavailable readings and the explicit 100% automatic fallback.

Automated tests cannot validate wiring, fan compatibility, SMC sensor identity, real USB driver behavior, or mechanical cooling performance. These checks remain a bench task.

## Continuous integration

`.github/workflows/build.yml` runs the same tests and app packaging on macOS and compiles the `simple` and `switched` profiles on Linux. Dependencies/actions are pinned to versions or commit SHAs. It uploads the signed app ZIP and each UF2 as separate artifacts, fails if an expected artifact is absent, uses read-only repository permissions, and never flashes hardware. Workflow syntax can be checked with `actionlint`.

Protocol 2 verification includes migration of old two-slider settings, rejection of protocol-1 identities/commands, one shared PWM target/applied duty, separate RPM fields, and shared-power timeout/stall behavior. Schematics now contain four sheets; the old independent GPIO/output drawings are retired.

Version 0.3.1 was checked at 70% scale: the dashboard measures 392 × 384 points and configuration 252 × 392 points. The same native gear/menu interaction check passes after scaling, including mode selection. Scaling adjusts the layout footprint as well as the drawing so the popover does not retain empty space at its original size.
