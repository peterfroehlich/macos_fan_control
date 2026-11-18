#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
if [ -n "${KICAD_CLI:-}" ]; then
    schematic_cli="$KICAD_CLI"
elif command -v kicad-cli >/dev/null 2>&1; then
    schematic_cli="$(command -v kicad-cli)"
else
    schematic_cli="/Applications/KiCad/KiCad.app/Contents/MacOS/kicad-cli"
fi

schematic_dir=hardware/kicad
schematic_file="$schematic_dir/dual-fan-control.kicad_sch"
mkdir -p .build/checks
"$schematic_cli" sch erc --exit-code-violations \
    -o .build/checks/fan-control-erc.rpt "$schematic_file"
"$schematic_cli" sch export pdf -o "$schematic_dir/dual-fan-control.pdf" "$schematic_file"
"$schematic_cli" sch export svg -o "$schematic_dir/" "$schematic_file"
if [ -f "$schematic_dir/dual-fan-control-Top-side wire links.svg" ]; then
    mv "$schematic_dir/dual-fan-control-Top-side wire links.svg" "$schematic_dir/wire-links.svg"
fi
# KiCad emits trailing spaces; normalize the generated SVG for clean diffs.
for schematic_svg in "$schematic_dir/dual-fan-control.svg" "$schematic_dir/wire-links.svg"; do
    if [ -f "$schematic_svg" ]; then
        sed 's/[[:blank:]]*$//' "$schematic_svg" > "$schematic_svg.tmp"
        mv "$schematic_svg.tmp" "$schematic_svg"
    fi
done
"$schematic_cli" sch export bom --group-by Value,Footprint \
    -o "$schematic_dir/dual-fan-control-bom.csv" "$schematic_file"
"$schematic_cli" sch export netlist --format kicadxml \
    -o .build/checks/fan-control.net.xml "$schematic_file"
