# Simple circuit: no 12V cutoff

Both fans receive constant 12V from an external supply. The Pico controls only their PWM lines and reads tach signals. This is the simpler build, with no relay or power MOSFETs.

**Flash the `simple` firmware variant (`FAN_POWER_SWITCHES=0`).** GP6 and GP7 are unused. The app displays a PWM-only wiring notice after identification.

## Parts

- Raspberry Pi Pico RP2040 and a USB data cable to the Mac.
- Two 12V four-pin PWM fans and matching keyed headers.
- Regulated 12V PSU sized for the fans' combined rated and startup current.
- Two 2N3904 NPN transistors (or equivalent with adequate voltage/current rating).
- Two 2.2kΩ base resistors, two 100kΩ base-to-ground resistors.
- Two 10kΩ tach pull-ups and two 1kΩ tach series resistors.
- 100–470µF, 25V electrolytic across the fan supply near the headers, positive to +12V; add 100nF ceramic nearby.
- An input fuse selected for the PSU, fan startup current, wiring and connector ratings; insulated connections and strain relief.

Verify the transistor's E/B/C lead order against its specific manufacturer/package datasheet. Do not infer it from another transistor's pinout. Confirm fan pin numbers from the keyed connector drawing; wire colors are not authoritative.

## Connections

| Connection | Fan 1 | Fan 2 |
| --- | --- | --- |
| Pin 1, GND | PSU negative / common ground | PSU negative / common ground |
| Pin 2, +12V | Fused PSU +12V | Fused PSU +12V |
| Pin 3, tach | GP3, Pico physical pin 5, through 1kΩ | GP5, Pico physical pin 7, through 1kΩ |
| Tach pull-up | 10kΩ from fan-side tach node to Pico 3V3 OUT, physical pin 36 | Same, separate resistor |
| Pin 4, PWM | Collector of Q1 | Collector of Q2 |
| PWM transistor base | GP2, physical pin 4, through 2.2kΩ | GP4, physical pin 6, through 2.2kΩ |
| PWM transistor emitter | Common ground | Common ground |
| Base pull-down | 100kΩ from Q1 base to ground | 100kΩ from Q2 base to ground |

Tie Pico GND (physical pin 38) to PSU negative. Give each fan a separate motor-current return to the PSU/common junction; do not route motor current through the Pico or a thin logic-ground lead. The ground connection also carries PWM/tach signal currents; it is not restricted to microamps.

### Power and ground — both fans

![Simple circuit power distribution, input fuse, decoupling capacitors, and shared ground](circuits/simple-power.png)

[Zoomable SVG](circuits/simple-power.svg) · [Print PDF](circuits/simple-power.pdf)

### Fan 1 — PWM and tach

![Fan 1 PWM transistor driver on GP2 and tachometer input on GP3](circuits/fan-1-signals.png)

[Zoomable SVG](circuits/fan-1-signals.svg) · [Print PDF](circuits/fan-1-signals.pdf)

### Fan 2 — PWM and tach

![Fan 2 PWM transistor driver on GP4 and tachometer input on GP5](circuits/fan-2-signals.png)

[Zoomable SVG](circuits/fan-2-signals.svg) · [Print PDF](circuits/fan-2-signals.pdf)

Filled dots mark electrical junctions; open circles mark wire terminals. All GND symbols refer to the same common ground. Transistor terminal labels B/C/E are electrical identities, not the package's physical lead order. The two signal sheets also apply to the switched circuit.

[Download all five schematic sheets as one PDF](circuits/all-circuits.pdf).


The fan supplies its PWM pull-up. Do not add a 12V or 5V pull-up to a Pico GPIO. The transistor isolates the PWM GPIO from that fan-side voltage. It inverts the signal, so firmware writes `255 - requestedDuty` at 25kHz. At requested 100%, the transistor is off and the fan's PWM pin stays high; at 0%, it holds the PWM pin low.

USB powers the Pico only. Never connect 12V to VBUS, VSYS, 3V3, or any GPIO. A 1kΩ series resistor does not make a GPIO tolerant of 12V faults. Tach wiring assumes a genuine open-collector fan output without an external pull-up to 12V.

## Expected behavior

| Event | Simple circuit behavior |
| --- | --- |
| Enable with nonzero target | 750ms full-speed boost, then requested duty with a 30% minimum |
| Target zero / app disabled | Constant low on fan PWM; fan may stop or run at its minimum speed |
| Host silent, Pico still powered | After 5 seconds, firmware requests 0% PWM |
| USB unplugged, PSU still on | Pico loses power; transistor turns off; fan PWM is released and fans may run at full speed |
| Firmware hangs / watchdog reset | Output during the fault/reset is not guaranteed quiet; firmware returns to 0% after boot |
| PSU unplugged | Fans stop; Pico can remain powered from USB |

If you need guaranteed shutdown on USB removal, use the [switched circuit](hardware.md).

## Electrical references

[Intel fan electrical requirements](https://www.intel.com/content/dam/doc/design-guide/core-2-pentium-celeron-dual-core-guide.pdf) allow fan-side PWM pull-ups up to 5.25V. [RP2040 GPIO limits](https://datasheets.raspberrypi.org/rp2040/rp2040_datasheet.pdf) do not permit connecting those directly to its 3.3V pins. [Noctua's PWM guidance](https://cdn.noctua.at/media/Noctua_PWM_specifications_white_paper.pdf) prefers CMOS drive and cautions about open-collector waveforms. The transistor circuit therefore needs waveform and compatibility checks with the chosen fan/cable; use a suitable isolated/level-safe push-pull driver instead if required by that fan.
