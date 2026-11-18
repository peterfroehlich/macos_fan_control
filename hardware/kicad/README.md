# Dual-fan controller: schematic and PCB

[Full vector PDF](dual-fan-control.pdf) · [Zoomable SVG](dual-fan-control.svg) · [Parts list CSV](dual-fan-control-bom.csv)

[Top preview](dual-fan-control-pcb-top.png) · [Copper/SMD side](dual-fan-control-pcb-bottom.png) · [3D preview](dual-fan-control-pcb-3d.png) · [Gerber/drill ZIP](dual-fan-control-fabrication.zip)

Open **dual-fan-control.kicad_pro** in KiCad, then open its schematic or **dual-fan-control.kicad_pcb**. Revision **1.1 is single-sided**: one bottom copper layer, no vias, through-hole parts on top, and SMD parts on the copper side underneath. The local symbols, footprints, library tables, and wire-link 3D models are included. Created and checked with KiCad 10.0.8.

The A3 main sheet includes the Pico module, fused 12 V input, input capacitors, shared high-side power switch, shared PWM driver, both fan connectors, and two separate tach inputs. A second A4 sheet shows all nine required top-side wire links ([SVG](wire-links.svg)). Matching net labels connect electrically across each sheet; the sheet pins connect the wire-link sheet to the main circuit. Both fans still receive the same PWM duty and switch on/off together. Flash the **switched** firmware; no firmware change is needed.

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
- Q1/Q2/Q3, R1–R10, C2, and F1 mount **underneath**, on the copper side. The Pico sockets, J1/J2/J3, C1, and JP1–JP9 mount **on top**. Every solder joint is made from the bottom.
- Use standoffs so the underside components and solder joints clear the enclosure.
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
| Stack | **One copper layer, B.Cu only**, 1.6 mm FR-4, 1 oz copper |
| Mounting | Four 3.2 mm nonplated M3 holes, centers 4 mm from adjacent edges |
| Pico mounting | Two rows of 20 through-hole pads, 2.54 mm pitch, 17.78 mm between rows |
| Power traces | 0.60 mm on the 12 V supply and shared fan power nets |
| Signal traces | 0.30 mm; configured minimum 0.25 mm |
| Copper clearance | Configured minimum 0.20 mm; board-edge clearance 0.50 mm |
| Vias / plated holes | **None**; all 76 drilled holes are unplated |
| Ground | Bottom copper pour; top-side insulated links join the ground regions |
| Assembly | Pico and through-hole parts on top; 0805, 1206, and SOT-23 parts underneath |
| Crossovers | Nine insulated through-hole wire links on top |

Use **two 1×20 female socket strips, 2.54 mm pitch and approximately 8.5 mm tall**, plus a Pico H or matching male headers on a bare Pico. JP6 sits between the socket rows beneath the Pico; fit all wire links **before** fitting the sockets and Pico. The 3D model includes these sockets and the raised Pico. The custom Pico courtyards describe the two socket strips, leaving the verified space below the elevated module available for JP6. Socket/header strips are assembly hardware, not separately enumerated in the schematic BOM. USB faces the board's top edge.

### Required wire links

Fit **every** link with insulated wire, approximately **0.5 mm conductor diameter**, through the 0.8 mm holes. Strip only the ends and solder underneath. The spans below are hole-to-hole distances, not cut lengths; leave extra wire for bends and solder tails. The links carry real connections, including the fans' power and ground returns.

| Link | Net | Span |
| --- | --- | --- |
| JP1 | FAN_12V | 4.0 mm |
| JP2 | TACH2_RAW | 3.0 mm |
| JP3 | PWM_FANS | 15.0 mm |
| JP4, JP5 | PWM_FANS | 3.0 mm each |
| JP6, JP7 | GND | 3.0 mm each |
| JP8, JP9 | GND | 4.5 mm each |

Wire links are actual assembly components, represented by KiCad 10's internally connected jumper pins/pads. They do not add top-side PCB copper. Their orange bodies are visible in the 3D preview.

### CNC milling from a blank

Use the [CNC CAM inputs and setup notes](cnc/README.md) or [CNC ZIP](dual-fan-control-cnc.zip) for isolation milling. That bundle contains only bottom copper, all-nonplated drilling, the board outline, and their common coordinate/orientation manifest. Mask, paste, and silkscreen are not machining operations.

The machine, cutter, and actual blank material/thickness still need confirming. Current design clearances are 0.20 mm minimum, with a 0.25 mm ground-pour gap; a cutter must fit those features with room for machine error. Electrical DRC passing does not establish CNC toolpath feasibility. The CNC notes explain copper-side orientation, shared origins, V-bit cutting width, and the CAM sequence. No machine G-code, cutting depth, feed, or spindle speed has been selected.

Regenerate the CNC bundle with `./scripts/export-cnc.sh`. It checks the source and exports geometry without changing the layout.

### Board-house fabrication package

Order **one copper layer**. The ZIP contains six Gerbers: bottom copper, bottom solder mask, bottom paste, top/bottom silkscreens, and the closed outline; plus **one all-nonplated Excellon file** and `FABRICATION.txt`. There is no front copper Gerber, no via drilling, no plated drill file, and no two-layer Gerber job file.

KiCad retains its two-layer editor scaffold and plated-pad objects for through-hole electrical connectivity. Those are CAD placeholders: **only B.Cu is fabricated**. The export script audits bottom-only routing/SMD lands and zero vias, then creates a temporary drill-only copy with all holes marked NPTH. Its drill coordinates and diameters are checked against the source board. This avoids ordering unwanted hole plating or a second copper layer.

- [Top assembly PDF](dual-fan-control-assembly.pdf) and [bottom assembly PDF](dual-fan-control-assembly-bottom.pdf), plotted at 2×; the bottom view is mirrored to show the actual underside. Use the BOM for component values.
- [Bottom copper and both silkscreens](dual-fan-control-pcb-layers.pdf), plotted at 2×.
- [Bottom copper artwork](dual-fan-control-copper-bottom.pdf), at **1:1**, viewed from the copper side. Print at 100%; choose the mirroring required by your transfer process.
- [All-nonplated drill map](dual-fan-control-drill-map.pdf) and [drill report](dual-fan-control-drill-report.txt).

The final PCB passed KiCad DRC with **0 violations, 0 unconnected items, and 0 schematic parity issues**, with filled zones and no added exclusions. The fabrication package was checked for a closed 85 × 70 mm outline and **76 nonplated holes, 0 plated holes**. This remains an **unbuilt prototype**; confirm actual part fit and complete the electrical bench checks before relying on it.

## Regenerate outputs

The native schematic and PCB are the editable sources. After schematic changes, update the PCB from the schematic in KiCad and reroute as needed. Regenerate all schematic/PCB review and fabrication files with:

```sh
./scripts/export-pcb.sh
```

For schematic-only exports:

```sh
./scripts/export-kicad.sh
```

Set `KICAD_CLI` if KiCad is installed elsewhere. ERC/DRC reports and the XML netlist are written under `.build/checks/`. The scripts stop on rule violations; PCB export also checks schematic parity and the single-layer restrictions. Print the main schematic at A3 and wire-link sheet at A4, or zoom the vector PDF.
