#!/usr/bin/env python3
"""Audit the single-layer layout and make a drill-only, all-NPTH KiCad copy.

KiCad uses plated pad objects for electrically connected through-hole lands.
Only B.Cu is fabricated here; no hole plating is required or ordered.
"""
import copy
import json
from pathlib import Path
import re
import sys


def parse(text):
    stack = []
    result = None
    for token in re.findall(r'"(?:\\.|[^"\\])*"|[^\s()]+|[()]', text):
        if token == '(':
            node = []
            if stack:
                stack[-1].append(node)
            stack.append(node)
        elif token == ')':
            result = stack.pop()
        else:
            stack[-1].append(token)
    if stack or not result:
        raise ValueError('Invalid KiCad file')
    return result


def child(node, name):
    return next((item for item in node if isinstance(item, list) and item[0] == name), None)


def emit(node):
    return '(' + ' '.join(emit(item) if isinstance(item, list) else item for item in node) + ')'


def prepare(source, destination, render=False):
    board = parse(source.read_text())
    holes = 0
    smd = 0
    links = 0
    for item in board:
        if not isinstance(item, list):
            continue
        if item[0] == 'via':
            raise ValueError('Single-sided board must not contain vias')
        if item[0] in ('segment', 'arc', 'zone'):
            if child(item, 'layer') != ['layer', '"B.Cu"']:
                raise ValueError('All routed copper must be on B.Cu')
        if item[0] != 'footprint':
            continue
        if 'WireLink_' in item[1]:
            links += 1
        for pad in item:
            if not isinstance(pad, list) or pad[0] != 'pad':
                continue
            if pad[2] == 'smd':
                smd += 1
                layers = child(pad, 'layers')
                if '"B.Cu"' not in layers or '"F.Cu"' in layers:
                    raise ValueError('All SMD lands must be on B.Cu')
            if pad[2] not in ('thru_hole', 'np_thru_hole'):
                continue
            drill = child(pad, 'drill')
            if not drill or len(drill) != 2 or float(drill[1]) <= 0:
                raise ValueError('Expected a round drilled hole')
            holes += 1
            # Preserve center/rotation exactly; discard electrical pad geometry.
            replacement = ['pad', '""', 'np_thru_hole', 'circle',
                           copy.deepcopy(child(pad, 'at')),
                           copy.deepcopy(child(pad, 'size')) if render else ['size', drill[1], drill[1]],
                           copy.deepcopy(drill), ['layers', '"B.Cu"', '"B.Mask"']]
            if child(pad, 'uuid'):
                replacement.append(copy.deepcopy(child(pad, 'uuid')))
            pad[:] = replacement
        item[:] = [part for part in item if not (
            isinstance(part, list) and part[0] in ('jumper_pad_groups',))]
    if not holes or not smd:
        raise ValueError('Expected drilled holes and underside SMD components')
    text = emit(board) + '\n'
    if render:
        # Render the real nonplated bottom lands, without KiCad's front-pad
        # placeholders. Resolve local models for the temporary board directory.
        text = text.replace('${KIPRJMOD}', str(source.resolve().parent))
    destination.write_text(text)
    print(json.dumps({'copper': 'B.Cu only', 'vias': 0, 'smd_pads': smd,
                      'wire_links': links, 'nonplated_holes': holes}))


if __name__ == '__main__':
    if len(sys.argv) not in (3, 4) or (len(sys.argv) == 4 and sys.argv[3] != '--render'):
        raise SystemExit('Usage: prepare-single-sided-drill.py SOURCE.kicad_pcb OUTPUT.kicad_pcb [--render]')
    prepare(Path(sys.argv[1]), Path(sys.argv[2]), render=len(sys.argv) == 4)
