#!/usr/bin/env python3
"""Package aligned CAM inputs; deliberately do not generate machine G-code."""
from collections import Counter
from decimal import Decimal
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys
from zipfile import ZipFile, ZIP_DEFLATED


def drill_hits(text):
    tools, hits, active = {}, [], None
    for line in text.splitlines():
        match = re.fullmatch(r'T(\d+)C([\d.]+)', line)
        if match:
            tools[match[1]] = Decimal(match[2])
            continue
        match = re.fullmatch(r'T(\d+)', line)
        if match:
            active = match[1]
            continue
        match = re.fullmatch(r'X(-?[\d.]+)Y(-?[\d.]+)', line)
        if match:
            hits.append((tools[active], Decimal(match[1]), Decimal(match[2])))
    return hits


def main(temp):
    root = Path(__file__).resolve().parents[1]
    folder = root / 'hardware/kicad/cnc'
    folder.mkdir(exist_ok=True)
    files = {
        'copper-bottom.gbr': temp / 'dual-fan-control-B_Cu.gbr',
        'board-outline.gbr': temp / 'dual-fan-control-Edge_Cuts.gbr',
        'drill-all-nonplated.drl': temp / 'drill-source-NPTH.drl',
    }
    drill = files['drill-all-nonplated.drl'].read_text()
    hits = drill_hits(drill)
    if len(hits) != 76 or len(set(hits)) != 76 or 'NonPlated' not in drill:
        raise ValueError('Expected all 76 unique, nonplated holes')
    if any(not (100 <= x <= 185 and -170 <= y <= -100) for _, x, y in hits):
        raise ValueError('Drill coordinates do not match the board frame')
    outline = files['board-outline.gbr'].read_text()
    corners = {(int(x) / 1e6, int(y) / 1e6) for x, y in
               re.findall(r'X(-?\d+)Y(-?\d+)D0[12]', outline)}
    if corners != {(100, -100), (185, -100), (100, -170), (185, -170)}:
        raise ValueError('Unexpected board outline or Gerber coordinate format')
    if len(re.findall(r'D01\*', outline)) != 4:
        raise ValueError('Expected four sides of the rectangular outline')
    for name, source in files.items():
        shutil.copyfile(source, folder / name)
    board = root / 'hardware/kicad/dual-fan-control.kicad_pcb'
    manifest = {
        'status': 'CAM inputs only; machine and cutting-tool compatibility pending',
        'gcode_included': False,
        'machine_configured': False,
        'units': 'mm',
        'copper_layer': 'B.Cu',
        'copper_layers': 1,
        'vias': 0,
        'holes': len(hits),
        'holes_plated': False,
        'hole_diameter_counts': {str(size): count for size, count in
                                 sorted(Counter(size for size, _, _ in hits).items())},
        'board_size_mm': [85, 70],
        'source_bounds_mm': {'x': [100, 185], 'y': [-170, -100]},
        'orientation': 'Original KiCad Gerber/Excellon frame; no CAM mirroring or zero shift applied',
        'possible_copper_up_local_transform_mm': {'x': '185 - source_x', 'y': 'source_y + 170'},
        'tool_compensation_applied': False,
        'nominal_design_clearance_floor_mm': 0.20,
        'ground_zone_clearance_mm': 0.25,
        'signal_track_width_mm': 0.30,
        'power_track_width_mm': 0.60,
        'source_board_sha256': hashlib.sha256(board.read_bytes()).hexdigest(),
        'file_sha256': {name: hashlib.sha256((folder / name).read_bytes()).hexdigest()
                        for name in files},
    }
    (folder / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
    names = [*files, 'README.md', 'manifest.json']
    destination = root / 'hardware/kicad/dual-fan-control-cnc.zip'
    with ZipFile(destination, 'w', ZIP_DEFLATED) as archive:
        for name in names:
            archive.write(folder / name, name)
    print(f'CNC CAM bundle: {destination}; no machine G-code generated')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('Usage: package-cnc.py KICAD_EXPORT_DIRECTORY')
    main(Path(sys.argv[1]))
