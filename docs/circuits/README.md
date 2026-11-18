# Circuit schematics

[Complete native KiCad SMD schematic, TSM3401 + BC848C](../../hardware/kicad/README.md) · [Full single-sheet vector PDF](../../hardware/kicad/dual-fan-control.pdf) · [SVG](../../hardware/kicad/dual-fan-control.svg). This combines the power cutoff, shared PWM, both tach inputs, Pico module, supply, and connectors in one editable drawing.

One speed command controls both Scythe Wonder Tornado fans. Both fans share one PWM driver and, in the switched variant, one high-side 12V cutoff. Each fan keeps a separate tach input.

[Download all four sheets as one printable vector PDF](all-circuits.pdf).

| Sheet | Preview | Zoomable vector | Printable |
| --- | --- | --- | --- |
| Simple power and common ground | [PNG](simple-power.png) | [SVG](simple-power.svg) | [PDF](simple-power.pdf) |
| Shared PWM driver, GP2 | [PNG](shared-pwm.png) | [SVG](shared-pwm.svg) | [PDF](shared-pwm.pdf) |
| Separate tach inputs, GP3/GP5 | [PNG](tach-inputs.png) | [SVG](tach-inputs.svg) | [PDF](tach-inputs.pdf) |
| Optional shared power cutoff, GP6 | [PNG](shared-cutoff.png) | [SVG](shared-cutoff.svg) | [PDF](shared-cutoff.pdf) |

Simple wiring uses the first three sheets. Switched wiring adds the fourth sheet: insert its one cutoff between the fused supply and **both** fan +12V branches. Keep C1/C2 before the switch and leave grounds unchanged. GP4 and GP7 are unused.

Drawn with Schemdraw using standard electrical symbols. Filled dots mark junctions; open circles mark wire terminals. Connector terminal numbers are electrical pin numbers, not a mechanical connector view. See the complete [simple](../hardware-simple.md) and [switched](../hardware.md) wiring guides for ratings and behavior.

## Regenerate

From the repository root:

```sh
python3 -m venv .build/diagram-tools
.build/diagram-tools/bin/pip install -r scripts/diagram-requirements.txt
.build/diagram-tools/bin/python scripts/draw-circuits.py
```

The generator exports PNG, SVG, and PDF files. Review rendered output after layout changes. Diagram dependencies are separate from app/firmware dependencies.
