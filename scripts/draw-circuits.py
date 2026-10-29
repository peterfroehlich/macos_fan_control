#!/usr/bin/env python3
"""Render the electrical schematics; see docs/circuits/README.md for regeneration."""
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.backends.backend_pdf import PdfPages
import schemdraw
import schemdraw.elements as elm

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "circuits"
OUT.mkdir(parents=True, exist_ok=True)
matplotlib.rcParams.update({"svg.fonttype": "none", "font.family": "DejaVu Sans"})
schemdraw.config(inches_per_unit=0.65, fontsize=17, lw=2, color="#192b3c", bgcolor="white")


def text(d, x, y, value, size=17, align="left", color="#192b3c"):
    d.add(elm.Label().at((x, y)).label(value, fontsize=size, halign=align, color=color))


def line(d, start, end):
    d.add(elm.Line().at(start).to(end))


def dot(d, xy):
    d.add(elm.Dot(radius=0.065).at(xy))


def terminal(d, xy, label, side="left"):
    d.add(elm.Dot(open=True, radius=0.075).at(xy))
    text(d, xy[0] + (0.2 if side == "right" else -0.2), xy[1] + (-0.75 if side == "right" else 0.55),
         label, align="left" if side == "right" else "right")


def ground(d, xy):
    d.add(elm.Ground().at(xy))
    text(d, xy[0], xy[1] - 0.85, "GND", 14, "center")


def heading(d, title, subtitle, y):
    text(d, 0, y, title, 23)
    text(d, 0, y - 0.7, subtitle, 14, color="#465569")


def resistor(d, start, end, value, side="top"):
    d.add(elm.ResistorIEC().at(start).to(end))
    x, y = (start[0] + end[0]) / 2, (start[1] + end[1]) / 2
    if start[0] == end[0]:
        text(d, x + (-0.6 if side == "left" else 0.6), y, value,
             align="right" if side == "left" else "left")
    else:
        text(d, x, y + 0.6, value, align="center")


def shared_pwm():
    d = schemdraw.Drawing(canvas="matplotlib", show=False)
    heading(d, "Both fans · one PWM driver", "One GP2 output controls both fan PWM inputs. Keep the tachometer signals separate.", 13.5)
    text(d, 0, 12.0, "SHARED PWM DRIVER", 16, color="#17669a")
    terminal(d, (1, 8), "Pico GP2\nphysical pin 4", "right")
    resistor(d, (1, 8), (4, 8), "2.2 kΩ")
    line(d, (4, 8), (6.5, 8))
    dot(d, (4.7, 8))
    line(d, (4.7, 8), (4.7, 7))
    resistor(d, (4.7, 7), (4.7, 5.8), "100 kΩ", "left")
    ground(d, (4.7, 5.8))
    q = d.add(elm.BjtNpn().right().at((6.5, 8)).anchor("base"))
    text(d, 8.2, 7.9, "Q1\n2N3904", 17)
    text(d, 6.1, 7.6, "B", 13)
    text(d, q.collector.x + 0.2, q.collector.y, "C", 13)
    text(d, q.emitter.x + 0.2, q.emitter.y, "E", 13)
    line(d, q.collector, (q.collector.x, 11))
    line(d, (q.collector.x, 11), (11.5, 11))
    terminal(d, (11.5, 11), "Fan 1 pin 4 · PWM")
    dot(d, (q.collector.x, 9.5))
    line(d, (q.collector.x, 9.5), (11.5, 9.5))
    terminal(d, (11.5, 9.5), "Fan 2 pin 4 · PWM")
    line(d, q.emitter, (q.emitter.x, 5.8))
    ground(d, (q.emitter.x, 5.8))
    text(d, 0, 3.7, "Both fans receive the same PWM duty; their measured RPMs can still differ.", 15)
    text(d, 0, 2.9, "B / C / E are electrical terminals. Check the transistor package lead order.", 14)
    text(d, 0, 2.1, "All GND symbols connect to common ground. GP4 is unused.", 14)
    return d


def tach_inputs():
    d = schemdraw.Drawing(canvas="matplotlib", show=False)
    heading(d, "Both fans · separate tachometer inputs", "Two RPM measurements. Never join fan pin 3 outputs together.", 13.5)
    for channel, gpio, physical, y in [(1, 3, 5, 8), (2, 5, 7, 1.4)]:
        text(d, 0, y + 2.1, f"FAN {channel} TACH", 16, color="#17669a")
        terminal(d, (1, y), f"Pico GP{gpio}\nphysical pin {physical}", "right")
        resistor(d, (1, y), (4, y), "1 kΩ")
        line(d, (4, y), (11.5, y))
        dot(d, (7, y))
        resistor(d, (7, y), (7, y + 2.4), "10 kΩ", "right")
        d.add(elm.Dot(open=True, radius=0.075).at((7, y + 2.4)))
        text(d, 7, y + 3.0, "Pico 3V3 OUT · physical pin 36")
        terminal(d, (11.5, y), f"Fan {channel} pin 3 · TACH")
    text(d, 0, -0.8, "Each fan has its own 10 kΩ pull-up to 3.3 V and its own 1 kΩ series resistor.", 14)
    return d


def power():
    d = schemdraw.Drawing(canvas="matplotlib", show=False)
    heading(d, "Simple circuit · power and ground", "Both fans always receive 12 V. PWM and tach wiring are on separate sheets.", 10.5)
    terminal(d, (0.5, 7.5), "PSU +12 V", "right")
    d.add(elm.FuseUS().at((0.5, 7.5)).to((3.5, 7.5)).label("F1 · input fuse"))
    line(d, (3.5, 7.5), (11.5, 7.5))
    terminal(d, (11.5, 7.5), "Fan 1 pin 2 · +12 V")
    dot(d, (7.2, 7.5))
    line(d, (7.2, 7.5), (7.2, 6.1))
    line(d, (7.2, 6.1), (11.5, 6.1))
    terminal(d, (11.5, 6.1), "Fan 2 pin 2 · +12 V")
    dot(d, (4.4, 7.5)); dot(d, (6.7, 7.5))
    d.add(elm.Capacitor(polar=True).at((4.4, 7.5)).to((4.4, 4)))
    text(d, 3.65, 5.75, "C1\n100–470 µF\n25 V", align="right")
    d.add(elm.Capacitor().at((6.7, 7.5)).to((6.7, 4)))
    text(d, 7.4, 5, "C2\n100 nF")
    line(d, (4.4, 4), (6.7, 4)); dot(d, (4.4, 4)); dot(d, (6.7, 4))
    line(d, (4.4, 4), (4.4, 2.5))
    d.add(elm.Dot(open=True, radius=0.075).at((0.5, 2.5)))
    text(d, 0.5, 3.15, "PSU negative")
    line(d, (0.5, 2.5), (4.4, 2.5)); dot(d, (4.4, 2.5))
    ground(d, (4.4, 2.5))
    line(d, (4.4, 2.5), (11.5, 2.5))
    terminal(d, (11.5, 2.5), "Fan 1 pin 1 · GND")
    line(d, (4.4, 2.5), (6.7, 1.1))
    line(d, (6.7, 1.1), (11.5, 1.1))
    terminal(d, (11.5, 1.1), "Fan 2 pin 1 · GND")
    dot(d, (2.5, 2.5))
    line(d, (2.5, 2.5), (2.5, 0))
    line(d, (2.5, 0), (0.5, 0))
    terminal(d, (0.5, 0), "Pico GND · physical pin 38", "right")
    text(d, 0, -1.7, "USB powers the Pico. Never connect 12 V to a Pico supply or GPIO.", 15)
    text(d, 0, -2.45, "Run each fan ground directly to the PSU junction; keep motor current out of Pico wiring.", 14)
    return d


def shared_cutoff():
    d = schemdraw.Drawing(canvas="matplotlib", show=False)
    heading(d, "Both fans · one optional 12 V cutoff", "One switch powers both fans in parallel. PWM and tach circuits stay unchanged.", 13.5)
    q = d.add(elm.PFet().right().at((6, 10)).anchor("source"))
    text(d, 4.8, 9.25, "Q2\nP-channel\nMOSFET", 17, "right")
    text(d, 5.6, 10, "S", 13)
    text(d, 5.6, 8.5, "D", 13)
    text(d, 7.1, 8.85, "G", 13)
    d.add(elm.Dot(open=True, radius=0.075).at((6, 11.7)))
    text(d, 6, 12.25, "Fused PSU +12 V")
    line(d, (6, 11.7), q.source)
    dot(d, (6, 10.8)); line(d, (6, 10.8), (9.5, 10.8))
    resistor(d, (9.5, 10.8), (9.5, 9.25), "100 kΩ", "right")
    line(d, q.gate, (9.5, 9.25)); dot(d, (9.5, 9.25))
    line(d, q.drain, (1, 8.5))
    terminal(d, (1, 8.5), "Both fans pin 2 · switched +12 V", "right")
    resistor(d, (9.5, 9.25), (9.5, 6.5), "1 kΩ", "right")
    driver = d.add(elm.BjtNpn().right().at((8.748333333333333, 5.2)).anchor("base"))
    line(d, (9.5, 6.5), driver.collector)
    text(d, 10.3, 5.2, "Q3\n2N3904", 17)
    text(d, 8.35, 4.8, "B", 13)
    text(d, 9.7, driver.collector.y, "C", 13)
    text(d, 9.7, driver.emitter.y, "E", 13)
    terminal(d, (1, 5.2), "Pico GP6\nphysical pin 9", "right")
    resistor(d, (1, 5.2), (4.5, 5.2), "10 kΩ")
    line(d, (4.5, 5.2), driver.base); dot(d, (6.5, 5.2))
    resistor(d, (6.5, 5.2), (6.5, 2.8), "100 kΩ", "left")
    ground(d, (6.5, 2.8))
    line(d, driver.emitter, (driver.emitter.x, 2.8)); ground(d, (driver.emitter.x, 2.8))
    text(d, 0, 0.5, "GP6 HIGH → both fans ON. GP6 LOW / unpowered → both fans OFF.", 15)
    text(d, 0, -0.25, "P-channel ratings: ≥30 V drain–source, ≥±20 V gate–source; size for startup current.", 14)
    text(d, 0, -1, "Both pin 1 grounds stay connected. C1/C2 stay before the switch. GP7 is unused.", 14)
    return d


def main():
    sheets = [("simple-power", power()), ("shared-pwm", shared_pwm()),
              ("tach-inputs", tach_inputs()), ("shared-cutoff", shared_cutoff())]
    with PdfPages(OUT / "all-circuits.pdf") as pdf:
        for name, drawing in sheets:
            drawing.draw(show=False)
            for extension in ("svg", "png", "pdf"):
                target = OUT / f"{name}.{extension}"
                drawing.save(str(target), transparent=False, dpi=180)
                if extension == "svg":
                    target.write_text("\n".join(line.rstrip() for line in target.read_text().splitlines()) + "\n")
            pdf.savefig(drawing.fig.fig, bbox_inches="tight", facecolor="white")
            plt.close(drawing.fig.fig)
            print(name)


if __name__ == "__main__":
    main()
