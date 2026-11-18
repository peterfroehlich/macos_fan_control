#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
cnc_root="$PWD"
if [ -n "${KICAD_CLI:-}" ]; then
    cnc_cli="$KICAD_CLI"
elif command -v kicad-cli >/dev/null 2>&1; then
    cnc_cli="$(command -v kicad-cli)"
else
    cnc_cli="/Applications/KiCad/KiCad.app/Contents/MacOS/kicad-cli"
fi

cnc_board=hardware/kicad/dual-fan-control.kicad_pcb
mkdir -p .build/checks
"$cnc_cli" sch erc --exit-code-violations \
    -o .build/checks/cnc-erc.rpt hardware/kicad/dual-fan-control.kicad_sch
"$cnc_cli" pcb drc --refill-zones --schematic-parity --exit-code-violations \
    -o .build/checks/cnc-drc.rpt "$cnc_board"
cnc_temp="$(mktemp -d "$cnc_root/.build/cnc-export.XXXXXX")"
trap 'rm -rf "$cnc_temp"' EXIT HUP INT TERM
"$cnc_cli" pcb export gerbers --layers B.Cu,Edge.Cuts --check-zones \
    --no-protel-ext -o "$cnc_temp/" "$cnc_board"
python3 scripts/prepare-single-sided-drill.py "$cnc_board" \
    "$cnc_temp/drill-source.kicad_pcb"
"$cnc_cli" pcb export drill --excellon-separate-th --excellon-units mm \
    -o "$cnc_temp/" "$cnc_temp/drill-source.kicad_pcb"
python3 scripts/package-cnc.py "$cnc_temp"
