# USB CDC protocol, version 2

115200 baud configuration, raw 8N1, newline-delimited ASCII. USB CDC ignores physical baud timing. Host asserts DTR/RTS. LF and CRLF input are accepted. Frames are bounded; malformed, non-ASCII, and overlong frames are discarded through the next newline.

## Identify before controlling

```text
Host:        HELLO
Controller:  ID:MacFanController,2,0123456789abcdef,0
```

Identity fields: exact product name, protocol version, 16-digit hexadecimal Pico unique board ID, and power-switch capability (`0` PWM-only, `1` one shared 12V cutoff). This identifies compatible firmware; it is not cryptographic authentication. Only trusted USB devices should be connected.

HELLO immediately requests both fans off and begins a new command session. It preserves stall latches until a zero command clears them. The app sends no SET until identity/version/capability validation and remembered-device matching succeed. The first verified identity is remembered. Other VID/PID devices are not probed; supported VID/PID devices receive only HELLO until identified.

## Command and telemetry

```text
Host:        SET:1,128
Controller:  STAT:1,1200,1800,255,0
```

`SET:<sequence>,<pwm>`: unsigned decimal uint32 sequence, then one shared duty byte 0–255 for both fans. Fields must contain digits only, with no extra fields or trailing text. Values outside their range are rejected. The first sequence in a session is accepted; later ones must advance under signed modular uint32 comparison. Duplicate/out-of-order commands do not refresh the heartbeat. The app increments once per command and starts a fresh session on reconnect. Sequences must not jump forward by 2^31 or more within a session.

`STAT:<sequence>,<rpm1>,<rpm2>,<appliedPwm>,<faults>`: emitted approximately once per second. Sequence echoes the last accepted command. Applied duty includes startup boost, minimum duty, ramping, and stall handling. RPM uses actual elapsed sampling time, two tach pulses/revolution, and unsigned rollover-safe clocks. The app accepts RPM values 0–20000 and matches only recently fully written commands on the current connection. Repeated acknowledgements do not extend the three-second command-progress deadline.

| Fault bit | Meaning |
| --- | --- |
| 0 (1) | Fan 1 stall latched |
| 1 (2) | Fan 2 stall latched |
| 2 (4) | Host heartbeat expired / USB session lost after commands |
| 3 (8) | Firmware booted after a hardware watchdog reset; remains set for that boot |

After five seconds without a newer valid SET, output requests go to zero immediately and a new HELLO is required. A zero command clears both stall/tach latches. While either latch is set and the target is nonzero, the shared PWM output stays at 100% to preserve cooling from the healthy fan. Zero commands, disconnect and host timeout override this fallback. Firmware runs without waiting for a host and never waits for USB telemetry buffer space; telemetry can be dropped under backpressure. The RP2040 hardware watchdog is separate from the host heartbeat.

Protocol 2 identifies shared-PWM/shared-power hardware. The app rejects protocol 1 (the retired independent-output firmware) before sending SET. Protocol 1 SET frames have an extra field and are rejected by this firmware. Flash the revised firmware and rewire GP2/GP6 for the shared circuit before using the new app. GP4 and GP7 are unused.
