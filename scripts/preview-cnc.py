#!/usr/bin/env python3
"""Generate example CNC toolpaths for viewing only; never send them to a machine."""
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
INPUT = ROOT / "hardware/kicad/cnc"
OUTPUT = INPUT / "preview"


def main():
    OUTPUT.mkdir(exist_ok=True)
    diameter = 0.1 + 2 * 0.05 * math.tan(math.radians(15))
    with tempfile.TemporaryDirectory(prefix="fan-cnc-preview-") as temporary:
        command = [
            "pcb2gcode", "--noconfigfile", "--metric", "--metricoutput",
            "--back", str(INPUT / "copper-bottom.gbr"),
            "--outline", str(INPUT / "board-outline.gbr"),
            "--drill", str(INPUT / "drill-all-nonplated.drl"),
            # Common datum: X = 185 - source X; Y = source Y + 170.
            "--mirror-axis", "92.5", "--y-offset", "170",
            "--mill-diameters", str(diameter), "--zwork=-0.05",
            "--zsafe", "3", "--zchange", "10",
            "--mill-feed", "100", "--mill-vertfeed", "30", "--mill-speed", "10000",
            "--nog64", "--nog81", "--nom6", "--nog91-1", "--tolerance", "0.005",
            "--drill-side", "back", "--zdrill=-1.8", "--drill-feed", "30",
            "--drill-speed", "10000", "--cutter-diameter", "1", "--zcut=-1.8",
            "--cut-feed", "80", "--cut-vertfeed", "20", "--cut-speed", "10000",
            "--cut-infeed", "0.3", "--cut-side", "back", "--bridges", "3",
            "--bridgesnum", "4", "--zbridges=-1.2", "--output-dir", temporary,
        ]
        subprocess.run(command, check=True, cwd=ROOT)
        results = {}
        for source, name in [("back.ngc", "01-isolation"), ("drill.ngc", "02-drilling"),
                             ("outline.ngc", "03-cutout")]:
            lines = [
                "(PREVIEW ONLY - DO NOT SEND OR RUN ON A MACHINE)",
                "(Example tools and stock. No height compensation. Spindle disabled.)",
                "(Units mm. Copper side up. Board boundary X0..85 Y0..70.)",
                "M5", "M0 (PREVIEW ONLY - stop before any motion)",
            ]
            for line in (Path(temporary) / source).read_text().splitlines():
                code = re.sub(r"\([^)]*\)", "", line).strip()
                # Remove spindle enables, nominal RPM, and tool selection words.
                if re.search(r"\bM0?[34]\b|\bT\d+\b", code):
                    continue
                line = re.sub(r"\bS\d+(?:\.\d+)?\b", "", line)
                lines.append(line)
            output = OUTPUT / f"PREVIEW_ONLY-{name}.nc"
            output.write_text("\n".join(lines) + "\n")
            code = re.sub(r"\([^)]*\)", "", output.read_text())
            if re.search(r"\b(?:M0?[346]|G64|G81|G91\.1|T\d+|S\d+)\b", code):
                raise RuntimeError(f"Unexpected controller command in {output}")
            coordinates = {axis: [float(v) for v in re.findall(
                rf"\b{axis}(-?\d+(?:\.\d+)?)", code)] for axis in "XYZ"}
            bounds = {axis: [min(values), max(values)] for axis, values in coordinates.items()}
            if not (-0.6 <= bounds["X"][0] < bounds["X"][1] <= 85.6
                    and -0.6 <= bounds["Y"][0] < bounds["Y"][1] <= 70.6):
                raise RuntimeError(f"Unexpected mirrored bounds: {bounds}")
            results[output.name] = {"bounds_mm": bounds,
                "sha256": hashlib.sha256(output.read_bytes()).hexdigest()}
        manifest = {
            "preview_only": True, "validated_for_machining": False,
            "generator": subprocess.check_output(["pcb2gcode", "--version"], text=True).strip(),
            "source_sha256": {name: hashlib.sha256((INPUT / name).read_bytes()).hexdigest()
                for name in ["copper-bottom.gbr", "board-outline.gbr", "drill-all-nonplated.drl"]},
            "example_settings": {"v_bit_tip_mm": 0.1, "v_bit_included_angle_deg": 30,
                "effective_width_mm": diameter, "isolation_z_mm": -0.05,
                "isolation_feed_mm_min": 100, "isolation_plunge_mm_min": 30,
                "stock_thickness_mm": 1.6, "cutout_endmill_mm": 1,
                "cutout_z_mm": -1.8, "cutout_stepdown_mm": 0.3,
                "cutout_feed_mm_min": 80, "cutout_plunge_mm_min": 20,
                "drill_feed_mm_min": 30, "drill_z_mm": -1.8,
                "rapid_z_mm": 3, "tool_change_z_mm": 10,
                "nominal_rpm_removed_from_preview": 10000},
            "files": results,
        }
        (OUTPUT / "settings.json").write_text(json.dumps(manifest, indent=2) + "\n")
        print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
