# MacFanBar

Native macOS menu bar control of two Scythe Wonder Tornado 12V PWM fans through a Raspberry Pi Pico. Both fans share one PWM driver and one optional power cutoff; RPM feedback remains separate. Reads internal Mac fan speeds and candidate CPU/GPU temperature sensors without changing the Mac's internal fan controls.

Choose a circuit before flashing:

[View all circuit schematics](docs/circuits/README.md) · [Download the complete schematic PDF](docs/circuits/all-circuits.pdf)

[Complete KiCad SMD design: TSM3401 + BC848C](hardware/kicad/README.md) · [Full single-sheet PDF](hardware/kicad/dual-fan-control.pdf)

[Single-sided PCB and assembly notes](hardware/kicad/README.md#pcb-and-fabrication) · [Top](hardware/kicad/dual-fan-control-pcb-top.png) / [copper side](hardware/kicad/dual-fan-control-pcb-bottom.png) · [Gerber/drill ZIP](hardware/kicad/dual-fan-control-fabrication.zip)

[CNC isolation-milling inputs and setup](hardware/kicad/cnc/README.md) · [CNC CAM ZIP](hardware/kicad/dual-fan-control-cnc.zip)

| Circuit | Wiring | Behavior at 0% / loss of USB |
| --- | --- | --- |
| [Simple, no 12V cutoff](docs/hardware-simple.md) | One shared PWM transistor and two tach inputs; fans always receive 12V | 0% depends on the fan. Removing USB can make fans run at full speed. |
| [With one shared 12V cutoff](docs/hardware.md) | Adds one default-off high-side switch for both fans | Removes fan power at 0%, controller reset, and loss of Pico power. |

## Build and run

Requires macOS 13+ and a Swift 6 toolchain (Xcode or Command Line Tools). No external app dependencies.

```sh
sh scripts/test.sh
sh scripts/build-app.sh
open dist/MacFanBar.app
```

**Fans enabled** is on for a new install and keeps its last state across launches. The dashboard uses two rows of large CPU/GPU and external-fan plates, with internal RPMs, shared target/applied output, and the master fan switch below. Click the **gear in the bottom-right corner** to open the Configuration window: select a control mode, adjust the shared manual speed, or edit the internal-fan and temperature curves. Drag a curve point, or select it and use the arrow keys; double-click adds a point (up to six), right-click removes one, and Quiet/Balanced/Cool presets replace the curve. An orange marker shows the current input. Sensor keys, connection information, “Forget controller,” and Quit are also in Configuration.

The shared manual value, both curves, and the first verified controller identity are remembered. “Forget controller” allows selecting another controller. With multiple controllers attached, the first supported device in USB serial/path order is selected; disconnect the others to choose a specific one.

Read-only sensor diagnostics, without opening a serial port:

```sh
swift run MacFanBar --diagnostics
```

The bundle is locally ad-hoc signed. It is not notarized or installed into Applications automatically. Copy it there yourself if desired, then add it through macOS Login Items.

## GitHub Actions builds

[Build app and firmware](https://github.com/peterfroehlich/macos_fan_control/actions/workflows/build.yml) runs on pushes to `main`, pull requests, and manual dispatch. It tests the Swift policy, PTY serial transport, and portable firmware logic on macOS, builds and verifies the release `.app`, and compiles both Pico variants on Linux using Arduino CLI 1.5.1 and Arduino-Pico 6.3.1.

Download `MacFanBar-macos-<architecture>`, `Pico-firmware-simple`, and `Pico-firmware-switched` from a successful run's **Artifacts** section. The app artifact contains a ZIP preserving the bundle and executable permissions; extract it to get `MacFanBar.app`. Firmware artifacts contain UF2 files. These are build artifacts, not notarized releases, and remain available for 30 days. Nothing is flashed or deployed by CI.

## Firmware

Install [Arduino CLI](https://arduino.github.io/arduino-cli/latest/installation/) or Arduino IDE, and the [Earle Philhower Arduino-Pico core](https://arduino-pico.readthedocs.io/en/latest/install.html). Select **Raspberry Pi Pico**, with the default Pico SDK USB stack and USB CDC enabled. The app allowlists USB VID/PID **2e8a:000a**; other boards require an explicit change in `Sources/SMCBridge/SMCBridge.c` after verifying their identity.

```sh
arduino-cli core update-index --additional-urls https://github.com/earlephilhower/arduino-pico/releases/download/global/package_rp2040_index.json
arduino-cli core install rp2040:rp2040@6.3.1 --additional-urls https://github.com/earlephilhower/arduino-pico/releases/download/global/package_rp2040_index.json
sh scripts/build-firmware.sh simple
# Or: sh scripts/build-firmware.sh switched
```

The script emits UF2 files under `dist/firmware/<variant>/`. Hold BOOTSEL while connecting the Pico, then copy the chosen UF2 to its RPI-RP2 drive. No script uploads or flashes hardware automatically. In Arduino IDE, edit `FAN_POWER_CUTOFF` at the top of the sketch: **0 for simple wiring, 1 for switched wiring**. The checked-in default is 1.

## Control behavior

- **Internal fans:** independently normalizes each internal fan from its own minimum to maximum RPM, then maps the larger demand through the internal-fan curve. At or below the minimum, demand is zero. This measures fan demand, not CPU load.
- **Temperature:** uses the hotter of the two candidate CPU/GPU readings, its curve, and 3°C start/stop hysteresis below the curve’s first nonzero point. Verify the displayed SMC keys on your Mac first.
- **Fans + temperature:** uses the larger of both curve outputs.
- **Manual:** directly requests one shared PWM percentage.
- Curves map input to 30–100% output with 2–6 points, linear between points; output never decreases as input rises. Left of the first point both fans are off, so the first point sets where they start, at no less than the firmware minimum. Missing, invalid, or stale required automatic inputs request **100% on both fans, overriding the curves**. The master enable switch still requests zero. Manual mode does not require sensors.
- Firmware enforces a configurable 30% minimum on nonzero requests, applies a 750ms full-speed startup boost, and ramps toward the target. Applied PWM can therefore differ from the app target.
- No detected tach motion for approximately 3–4 seconds latches the affected fan's tach/stall fault and forces the shared output to **100%**, preserving the healthy fan's cooling. Set the shared target to zero to clear both latches. Missing tach wiring also triggers this fault; the controller expects two pulses per revolution.
- Commands are sent at least once per second while connected. No fresh command acknowledgements for three seconds clears online telemetry and reconnects. Five seconds without a newer valid command requests the shared output off immediately. The hardware watchdog resets a hung firmware loop after two seconds.
- Sleep and quit send a best-effort zero command before closing serial. If the write cannot complete, the firmware timeout remains the backup. With simple wiring, all “off” behavior means **0% PWM**, not guaranteed stopped rotation.

## Compatibility and limits

SMC is an undocumented interface. Candidate temperature keys are exposed in the UI, not claimed to identify the correct sensor on every Intel or Apple Silicon Mac. Failed reads display as unavailable. Automatic RPM control requires valid ranges for every reported fan and supports one or two internal fans; unsupported counts use the full-speed fallback. External fans provide supplemental cooling; Apple's internal thermal management stays in control.

The shared PWM driver is a generic transistor interface. Check waveform edges and fan behavior with your actual fans; manufacturer guidance can differ. Hardware has not been bench-validated. See the [bench checklist](docs/validation.md) before relying on a built circuit.

## Project files

- `Sources/MacFanBar/`: SwiftUI/AppKit UI, control policy, serial transport.
- `Sources/SMCBridge/`: read-only SMC access and USB serial enumeration/configuration.
- `firmware/dual_fan_controller/`: Arduino sketch and portable controller logic.
- `Tests/`: production-policy, PTY serial integration, firmware state-machine and framing tests. The test script works with Command Line Tools alone, without XCTest.
- [Protocol](docs/protocol.md), [validation](docs/validation.md), and [original supplied design](docs/original-design.md). The original is retained as historical input; use the current wiring guides and source files to build. Protocol 2 and the current schematics replace the earlier independent-output design. Existing two-slider settings migrate to the larger previous ratio/manual value; a saved ratio and temperature thresholds become equivalent curves.
