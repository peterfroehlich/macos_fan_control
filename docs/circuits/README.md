# Circuit schematics

Drawn with Schemdraw using standard resistor, capacitor, NPN, and P-channel MOSFET symbols. Filled dots are junctions; open circles are wire terminals. The layouts avoid wire crossings. Connector terminal labels give electrical pin numbers, not a physical connector view.

[Download all five sheets as one printable vector PDF](all-circuits.pdf).

| Sheet | Preview | Zoomable vector | Printable |
| --- | --- | --- | --- |
| Simple power and ground, both fans | [PNG](simple-power.png) | [SVG](simple-power.svg) | [PDF](simple-power.pdf) |
| Fan 1 PWM/tach, GP2/GP3 | [PNG](fan-1-signals.png) | [SVG](fan-1-signals.svg) | [PDF](fan-1-signals.pdf) |
| Fan 2 PWM/tach, GP4/GP5 | [PNG](fan-2-signals.png) | [SVG](fan-2-signals.svg) | [PDF](fan-2-signals.pdf) |
| Fan 1 optional power cutoff, GP6 | [PNG](fan-1-cutoff.png) | [SVG](fan-1-cutoff.svg) | [PDF](fan-1-cutoff.pdf) |
| Fan 2 optional power cutoff, GP7 | [PNG](fan-2-cutoff.png) | [SVG](fan-2-cutoff.svg) | [PDF](fan-2-cutoff.pdf) |

For simple wiring, use the first three sheets. For switched wiring, add the last two sheets and replace each direct fan +12V branch with its own power switch. The main supply capacitors remain before the switches. Use the full [simple](../hardware-simple.md) and [switched](../hardware.md) guides for component ratings, power behavior, and firmware selection.

## Regenerate

The generator and its optional documentation-only dependencies are separate from the app and firmware:

```sh
python3 -m venv .build/diagram-tools
.build/diagram-tools/bin/pip install -r scripts/diagram-requirements.txt
.build/diagram-tools/bin/python scripts/draw-circuits.py
```

Run these from the repository root. The generator exports all PNG, SVG, and PDF files in this directory. Review the rendered output after layout changes.
