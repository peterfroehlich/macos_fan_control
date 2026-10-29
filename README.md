# MacFanBar

Native macOS menu bar control of two external 12V four-pin PWM fans through a Raspberry Pi Pico. Reads internal Mac fan speeds and candidate CPU/GPU temperature sensors without changing the Mac's internal fan controls.

Choose a circuit before flashing:

[View all circuit schematics](docs/circuits/README.md) · [Download the complete schematic PDF](docs/circuits/all-circuits.pdf)

| Circuit | Wiring | Behavior at 0% / loss of USB |
| --- | --- | --- |
| [Simple, no 12V cutoff](docs/hardware-simple.md) | Two PWM transistors and two tach inputs; fans always receive 12V | 0% depends on the fan. Removing USB can make fans run at full speed. |
| [With independent 12V cutoffs](docs/hardware.md) | Adds one default-off high-side switch per fan | Removes fan power at 0%, controller reset, and loss of Pico power. |

## Build and run

Requires macOS 13+ and a Swift 6 toolchain (Xcode or Command Line Tools). No external app dependencies.

```sh
sh scripts/test.sh
sh scripts/build-app.sh
open dist/MacFanBar.app
```

The app starts with **Fans enabled off** on every launch. Select a control mode and enable fans in its menu bar popover. Manual values, automatic ratios, temperature thresholds, and the first verified controller identity are remembered. “Forget controller” allows selecting another controller. With multiple controllers attached, the first supported device in USB serial/path order is selected; disconnect the others to choose a specific one.

Read-only sensor diagnostics, without opening a serial port:

```sh
swift run MacFanBar --diagnostics
```

The bundle is locally ad-hoc signed. It is not notarized or installed into Applications automatically. Copy it there yourself if desired, then add it through macOS Login Items.

## Firmware

Install [Arduino CLI](https://arduino.github.io/arduino-cli/latest/installation/) or Arduino IDE, and the [Earle Philhower Arduino-Pico core](https://arduino-pico.readthedocs.io/en/latest/install.html). Select **Raspberry Pi Pico**, with the default Pico SDK USB stack and USB CDC enabled. The app allowlists USB VID/PID **2e8a:000a**; other boards require an explicit change in `Sources/SMCBridge/SMCBridge.c` after verifying their identity.

```sh
arduino-cli core update-index --additional-urls https://github.com/earlephilhower/arduino-pico/releases/download/global/package_rp2040_index.json
arduino-cli core install rp2040:rp2040@6.3.1 --additional-urls https://github.com/earlephilhower/arduino-pico/releases/download/global/package_rp2040_index.json
sh scripts/build-firmware.sh simple
# Or: sh scripts/build-firmware.sh switched
```

The script emits UF2 files under `dist/firmware/<variant>/`. Hold BOOTSEL while connecting the Pico, then copy the chosen UF2 to its RPI-RP2 drive. No script uploads or flashes hardware automatically. In Arduino IDE, edit `FAN_POWER_SWITCHES` at the top of the sketch: **0 for simple wiring, 1 for switched wiring**. The checked-in default is 1.

## Control behavior

- **Internal fans:** independently normalizes each internal fan from its own minimum to maximum RPM, then uses the larger demand. At or below the minimum, demand is zero. This measures fan demand, not CPU load.
- **Temperature:** uses the hotter of the two candidate CPU/GPU readings, a configurable linear curve, and 3°C start/stop hysteresis. Verify the displayed SMC keys on your Mac first.
- **Fans + temperature:** uses the larger of internal fan demand and temperature demand.
- **Manual:** directly requests independent PWM percentages.
- Automatic ratios range from 0–200%. Missing, invalid, or stale required automatic inputs request **100% on both fans, overriding ratios**. The master enable switch still requests zero. Manual mode does not require sensors.
- Firmware enforces a configurable 30% minimum on nonzero requests, applies a 750ms full-speed startup boost, and ramps toward the target. Applied PWM can therefore differ from the app target.
- No detected tach motion for approximately 3–4 seconds latches a per-fan stall fault and requests that channel off. Set its target to zero to clear it. Missing tach wiring also triggers this fault; the controller expects two pulses per revolution.
- Commands are sent at least once per second while connected. No fresh command acknowledgements for three seconds clears online telemetry and reconnects. Five seconds without a newer valid command requests both channels off immediately. The hardware watchdog resets a hung firmware loop after two seconds.
- Sleep and quit send a best-effort zero command before closing serial. If the write cannot complete, the firmware timeout remains the backup. With simple wiring, all “off” behavior means **0% PWM**, not guaranteed stopped rotation.

## Compatibility and limits

SMC is an undocumented interface. Candidate temperature keys are exposed in the UI, not claimed to identify the correct sensor on every Intel or Apple Silicon Mac. Failed reads display as unavailable. Automatic RPM control requires valid ranges for every reported fan and supports one or two internal fans; unsupported counts use the full-speed fallback. External fans provide supplemental cooling; Apple's internal thermal management stays in control.

The PWM drivers are generic transistor interfaces. Check waveform edges and fan behavior with your actual fans; manufacturer guidance can differ. Hardware has not been bench-validated. See the [bench checklist](docs/validation.md) before relying on a built circuit.

## Project files

- `Sources/MacFanBar/`: SwiftUI/AppKit UI, control policy, serial transport.
- `Sources/SMCBridge/`: read-only SMC access and USB serial enumeration/configuration.
- `firmware/dual_fan_controller/`: Arduino sketch and portable controller logic.
- `Tests/`: production-policy, PTY serial integration, firmware state-machine and framing tests. The test script works with Command Line Tools alone, without XCTest.
- [Protocol](docs/protocol.md), [validation](docs/validation.md), and [original supplied design](docs/original-design.md). The original is retained as historical input; use the current wiring guides and source files to build.
