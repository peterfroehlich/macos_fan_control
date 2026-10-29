# Simple circuit: shared PWM, no 12V cutoff

Both Scythe Wonder Tornado fans receive constant 12V. One NPN transistor drives both PWM inputs from GP2, so both follow the same speed command. Each tach output stays separate for individual RPM readings. GP4, GP6 and GP7 are unused in this variant.

**Flash the `simple` firmware variant (`FAN_POWER_CUTOFF=0`, protocol 2).** Use the [shared-cutoff variant](hardware.md) if both fans must lose power when USB is unplugged.

## Parts

- Raspberry Pi Pico RP2040 and a USB data cable to the Mac.
- Two Scythe Wonder Tornado 12V four-pin PWM fans and matching headers.
- Regulated 12V supply sized for both fans' simultaneous startup current. At the stated 2W each, nominal combined load is about 0.33A. Scythe lists 0.15A for WT1225FD20-P and 0.20A for WT1225FD25-P, so budget up to 0.4A running plus startup margin. A 12V 1A supply is a reasonable starting size; the published page does not specify startup current, so verify it with the actual fans. [Scythe specifications](https://www.scytheus.com/wonder-tornado-120).
- **One** 2N3904 NPN transistor, one 2.2kΩ base resistor, one 100kΩ base-to-ground resistor.
- Two 10kΩ tach pull-ups and two 1kΩ tach series resistors.
- 100–470µF, 25V electrolytic and 100nF ceramic across the supply near the headers.
- Input fuse sized for the wiring, supply, and simultaneous startup current; insulated connections and strain relief.

Check the actual transistor package's B/C/E lead order and the keyed fan connector pin numbers. Wire colors are not authoritative.

## Connections

| Connection | Both fans / Pico |
| --- | --- |
| Both fan pin 1, GND | PSU negative and Pico GND, physical pin 38 |
| Both fan pin 2, +12V | Fused PSU +12V |
| Both fan pin 4, PWM | Collector of the **same Q1** |
| Q1 emitter | Common ground |
| Q1 base | GP2, physical pin 4, through one 2.2kΩ resistor |
| Base pull-down | One 100kΩ resistor from Q1 base to ground |
| Fan 1 pin 3, tach | GP3, physical pin 5, through 1kΩ |
| Fan 2 pin 3, tach | GP5, physical pin 7, through a separate 1kΩ |
| Tach pull-ups | One 10kΩ resistor from **each fan-side tach node** to 3V3 OUT, physical pin 36 |

Do not join the tach outputs. Ordinary fan splitters often carry only one tach signal; use separate tach wiring if both RPM readings are required. GP4 and GP7 are unused; do not connect them to GP2 or GP6.

Give each fan its own motor-current return to the PSU/common junction. Do not route that current through the Pico or a thin logic-ground lead. All GND symbols are electrically common.

### Power and ground

![Both fans powered in parallel from fused 12V with shared ground and decoupling](circuits/simple-power.png)

[Zoomable SVG](circuits/simple-power.svg) · [Print PDF](circuits/simple-power.pdf)

### One PWM driver for both fans

![One GP2-controlled NPN transistor drives both fan pin 4 inputs](circuits/shared-pwm.png)

[Zoomable SVG](circuits/shared-pwm.svg) · [Print PDF](circuits/shared-pwm.pdf)

### Two separate tach inputs

![Separate fan tach pull-ups and GP3/GP5 inputs](circuits/tach-inputs.png)

[Zoomable SVG](circuits/tach-inputs.svg) · [Print PDF](circuits/tach-inputs.pdf)

[Download all four schematic sheets as one PDF](circuits/all-circuits.pdf).

The two fans' internal PWM pull-ups are connected in parallel, so the transistor must sink their combined signal current. At the generic interface limit of 5mA per fan, Q1 must sink up to 10mA. The 2.2kΩ base resistor provides approximately 1.1mA base drive from 3.3V; verify the actual transistor's saturation voltage and fan-side waveform. The fan motor current never flows through Q1.

The transistor inverts the signal: firmware writes `255 - duty` at 25kHz. Requested 100% releases the PWM inputs high; requested zero holds them low. Both fans get the same duty, but their actual RPMs can differ. There are no separate fan-speed sliders in the app.

USB powers the Pico only. Never connect 12V to VBUS, VSYS, 3V3, or any GPIO. Do not add a 12V/5V pull-up to a Pico GPIO. Tach inputs assume open-collector fan outputs without external 12V pull-ups. Series resistors alone do not protect against arbitrary 12V wiring faults.

## Power and failure behavior

| Event | PWM-only variant |
| --- | --- |
| Nonzero command | Shared full-speed startup boost, then common requested duty with a 30% minimum |
| Target zero / app disabled | Both PWM pins low; fans may stop or continue at minimum speed |
| One tach disappears | Latch that fan's fault and command **both to 100%**, preserving the healthy fan's cooling |
| Host silent while Pico stays powered | After five seconds, request zero immediately |
| USB unplugged, 12V still connected | Pico loses power, Q1 turns off, and both fans may run at full speed |
| Firmware reset | Quiet behavior is not guaranteed during reset; firmware returns to zero after boot |

Set the shared target to zero to clear stall/tach latches. Host timeout and disconnect override the full-speed fault fallback. The manufacturer's published minimum RPM does not establish that these fans stop at zero PWM; verify that on the bench or use the shared cutoff.

## References

[Intel interface requirements](https://www.intel.com/content/dam/doc/design-guide/core-2-pentium-celeron-dual-core-guide.pdf), [RP2040 GPIO limits](https://datasheets.raspberrypi.org/rp2040/rp2040_datasheet.pdf), and [Noctua's discussion of PWM drive circuits](https://cdn.noctua.at/media/Noctua_PWM_specifications_white_paper.pdf). Manufacturer guidance differs; check the actual Scythe waveforms and behavior before relying on the circuit. See [bench validation](validation.md).
