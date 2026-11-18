# Dual-fan controller: schematic and PCB

[Full vector PDF](dual-fan-control.pdf) · [Zoomable SVG](dual-fan-control.svg) · [Parts list CSV](dual-fan-control-bom.csv)

[PCB preview](dual-fan-control-pcb-top.png) · [3D preview](dual-fan-control-pcb-3d.png) · [Assembly drawing](dual-fan-control-assembly.pdf) · [Gerber/drill ZIP](dual-fan-control-fabrication.zip)

Open **dual-fan-control.kicad_pro** in KiCad, then open its schematic or **dual-fan-control.kicad_pcb**. The editable schematic, fully routed two-layer board, project-local `FanControl.kicad_sym`, and `sym-lib-table` are included. Created and checked with KiCad 10.0.8.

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
- J1 uses a 2-position 5.08 mm Phoenix MKDS-style terminal footprint. J2/J3 now use **keyed four-pin PC fan header footprints**, 2.54 mm pitch, including the locating peg hole (KiCad `Connector:FanPinHeader_1x04_P2.54mm_Vertical`, e.g. Molex 47053-1000). Match the purchased connector's mechanical drawing to the footprint; the earlier generic pigtail headers have been replaced in both schematic and PCB.
- Both fan connectors: **1 GND, 2 switched +12 V, 3 tach, 4 PWM**. Keep tach lines separate. Route both motor ground returns directly to the PSU/common junction, rather than through the Pico or its logic-ground lead.

At 12 V and the stated 2 W per fan, the nominal combined load is about 0.33 A. Verify startup current and switch temperature on the actual assembly. Q1 carries only the combined PWM input current, up to 10 mA at the generic interface limit; it does not carry motor current. GP6 HIGH enables power; LOW, floating, or an unpowered Pico leaves the switch off. The firmware accounts for Q1's inverted PWM signal.

The TSM3401 data lists −30 V drain–source and ±20 V gate–source limits, with 60 mΩ maximum on-resistance at −10 V gate drive. This circuit provides approximately −12 V gate drive when on and is intended for a regulated 12 V supply. Manufacturer documents: [TSM3401](https://lomex.hu/pdf/%28tsc%29_tsm3401_b07.pdf), [BC848C](https://www.diodes.com/part/view/BC848C). Confirm the exact orderable part and package before assembly.

## Validation and exports

KiCad ERC passed with **0 errors and 0 warnings**. The exported netlist was checked for MOSFET pin orientation, the shared fan supply/PWM nets, both independent tach paths, pull-up rails, and Pico pin assignments. PDF/SVG exports were visually checked for legible labels. This checks the drawing; the hardware still requires the existing [bench validation](../../docs/validation.md), including 25 kHz PWM edges and startup/off behavior.

## PCB and fabrication

![Top view of the routed controller PCB](dual-fan-control-pcb-top.png)

| Property | Design |
| --- | --- |
| Board outline | 85 × 70 mm, rectangular |
| Stack | Two copper layers, 1.6 mm FR-4; specify 1 oz copper |
| Mounting | Four 3.2 mm nonplated M3 holes, centers 4 mm from adjacent edges |
| Pico mounting | Two rows of 20 through-hole pads, 2.54 mm pitch, 17.78 mm between rows |
| Power traces | 0.60 mm on the 12 V supply and shared fan power nets |
| Signal traces | 0.30 mm; configured minimum 0.25 mm |
| Copper clearance | Configured minimum 0.20 mm; board-edge clearance 0.50 mm |
| Vias | 0.70 mm diameter / 0.30 mm plated drill, tented |
| Ground | Copper pours on both layers, with stitching at SMD ground connections |
| Assembly | All components on top; 0805 resistors/ceramic capacitor and SOT-23 transistors |

For a removable Pico, add **two 1×20 female socket strips**, 2.54 mm pitch, and use a Pico H or fit two matching male header strips to a bare Pico. These socket/header strips are assembly hardware and are not separately enumerated in the schematic BOM. They occupy the A1 footprint; keep its orientation with USB toward the board's top edge. The stock 3D model depicts a header-equipped Pico; actual enclosure height depends on the chosen sockets.

The fabrication ZIP contains both copper layers, both solder masks, both silkscreens, top solder paste, the closed board outline, a Gerber job file, and **separate plated and nonplated Excellon drill files**. The nonplated file includes the four mounting holes and both fan-header locating holes. Additional review outputs:

- [Copper layers and top silkscreen PDF](dual-fan-control-pcb-layers.pdf), plotted at 2×.
- [Assembly PDF](dual-fan-control-assembly.pdf), plotted at 2×; use the BOM for component values.
- [Plated drill map](dual-fan-control-drill-plated.pdf), [nonplated drill map](dual-fan-control-drill-nonplated.pdf), and [drill report](dual-fan-control-drill-report.txt).

The final PCB passed KiCad DRC with **0 violations, 0 unconnected items, and 0 schematic parity issues**, with filled zones and no added exclusions. The Gerber package was checked for matching board outline and drill counts: 68 plated holes and 6 nonplated holes. This is an **unbuilt prototype**: confirm the purchased connectors, capacitor dimensions, socket fit, fuse choice, and the existing electrical bench checks before treating it as a validated assembly.

## Regenerate outputs

The native schematic and PCB are the editable sources. After schematic changes, update the PCB from the schematic in KiCad and reroute as needed. Regenerate all schematic/PCB review and fabrication files with:

```sh
./scripts/export-pcb.sh
```

For schematic-only exports:

```sh
./scripts/export-kicad.sh
```

Set `KICAD_CLI` if KiCad is installed elsewhere. ERC/DRC reports and the XML netlist are written under `.build/checks/`. The scripts stop on rule violations; PCB export also checks schematic parity. Print the schematic PDF at A3 size or zoom the vector drawing for individual connections.
