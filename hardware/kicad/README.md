# Complete dual-fan SMD schematic

[Full vector PDF](dual-fan-control.pdf) · [Zoomable SVG](dual-fan-control.svg) · [Parts list CSV](dual-fan-control-bom.csv)

Open **dual-fan-control.kicad_pro** in KiCad, then open its schematic. The editable `.kicad_sch`, project-local `FanControl.kicad_sym`, and `sym-lib-table` are included. Created and checked with KiCad 10.0.8. This is a complete schematic with assigned footprints; a routed PCB layout is not included.

The A3 sheet includes the Pico module, fused 12 V input, input capacitors, shared high-side power switch, shared PWM driver, both fan connectors, and two separate tach inputs. Matching net labels connect electrically across the sheet. It retains the existing **shared** control arrangement: both fans receive the same PWM duty and switch on/off together. Flash the **switched** firmware; no firmware change is needed.

## Transistors and Pico pins

| Reference | Device / package | Physical pads | Function |
| --- | --- | --- | --- |
| Q1 | BC848C, SOT-23 | 1 base, 2 emitter, 3 collector | Shared open-collector PWM driver |
| Q2 | TSM3401, SOT-23 | 1 gate, 2 source, 3 drain | Shared high-side 12 V switch |
| Q3 | BC848C, SOT-23 | 1 base, 2 emitter, 3 collector | Pulls Q2 gate low to enable power |

| Pico signal | Physical pin | Net |
| --- | --- | --- |
| GP2 | 4 | PWM_DRIVE |
| GP3 | 5 | TACH1_GPIO |
| GP5 | 7 | TACH2_GPIO |
| GP6 | 9 | POWER_ENABLE |
| 3V3 OUT | 36 | +3V3 |
| GND | 38, or another module GND | GND |

GP4 and GP7 are unused. The library symbol stacks the Pico's common ground pins and displays pin 3; all seven ground pad numbers are present in the netlist. The Pico's onboard USB connector supplies its power and data. VBUS/VSYS are intentionally unused as external connections. Never connect the 12 V supply to a Pico supply or GPIO pin.

## Parts and assembly

- Two BC848C SOT-23 NPN transistors and one TSM3401 SOT-23 P-channel MOSFET. Q2 source is on fused +12 V; drain feeds both fan pin 2 connections. Do not interchange source and drain.
- R1 2.2 kΩ; R2/R3/R6 100 kΩ; R4/R7/R9 1 kΩ; R5/R8/R10 10 kΩ. All resistor footprints are 0805, suitable for hand assembly; 0.125 W or greater is sufficient here.
- C1 220 µF / 25 V, radial 8 mm body / 3.5 mm lead pitch; C2 100 nF / 50 V, 0805. Match the purchased capacitor to the assigned footprint. Keep both capacitors on the **unswitched** input.
- F1 uses a 1206 fuse footprint, with **1 A time-lag as a provisional value**. Select the actual fuse using simultaneous startup current, wiring capacity, voltage rating, and breaking capacity. An external inline fuse can serve the same electrical role when wiring a prototype; do not duplicate it unnecessarily.
- J1 uses a 2-position 5.08 mm Phoenix MKDS-style terminal footprint. J2/J3 are ordinary 1×4, 2.54 mm headers for labeled fan pigtails. They are **not keyed PC fan connector footprints**; select the correct keyed footprint before laying out a PCB if you want direct fan mating.
- Both fan connectors: **1 GND, 2 switched +12 V, 3 tach, 4 PWM**. Keep tach lines separate. Route both motor ground returns directly to the PSU/common junction, rather than through the Pico or its logic-ground lead.

At 12 V and the stated 2 W per fan, the nominal combined load is about 0.33 A. Verify startup current and switch temperature on the actual assembly. Q1 carries only the combined PWM input current, up to 10 mA at the generic interface limit; it does not carry motor current. GP6 HIGH enables power; LOW, floating, or an unpowered Pico leaves the switch off. The firmware accounts for Q1's inverted PWM signal.

The TSM3401 data lists −30 V drain–source and ±20 V gate–source limits, with 60 mΩ maximum on-resistance at −10 V gate drive. This circuit provides approximately −12 V gate drive when on and is intended for a regulated 12 V supply. Manufacturer documents: [TSM3401](https://lomex.hu/pdf/%28tsc%29_tsm3401_b07.pdf), [BC848C](https://www.diodes.com/part/view/BC848C). Confirm the exact orderable part and package before assembly.

## Validation and exports

KiCad ERC passed with **0 errors and 0 warnings**. The exported netlist was checked for MOSFET pin orientation, the shared fan supply/PWM nets, both independent tach paths, pull-up rails, and Pico pin assignments. PDF/SVG exports were visually checked for legible labels. This checks the drawing; the hardware still requires the existing [bench validation](../../docs/validation.md), including 25 kHz PWM edges and startup/off behavior.

The native schematic is the source of truth. After editing it, regenerate the vector drawings, BOM, and validation outputs with:

```sh
./scripts/export-kicad.sh
```

Set `KICAD_CLI` if KiCad is installed elsewhere. ERC report and XML netlist are written under `.build/checks/`. The script stops on ERC violations. Print the PDF at A3 size or zoom the vector drawing for individual connections.
