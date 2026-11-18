#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
pcb_root="$PWD"
if [ -n "${KICAD_CLI:-}" ]; then
    pcb_cli="$KICAD_CLI"
elif command -v kicad-cli >/dev/null 2>&1; then
    pcb_cli="$(command -v kicad-cli)"
else
    pcb_cli="/Applications/KiCad/KiCad.app/Contents/MacOS/kicad-cli"
fi

./scripts/export-kicad.sh
pcb_dir=hardware/kicad
pcb_file="$pcb_dir/dual-fan-control.kicad_pcb"
"$pcb_cli" pcb drc --refill-zones --save-board --schematic-parity \
    --exit-code-violations -o .build/checks/fan-control-pcb-drc.rpt "$pcb_file"

pcb_temp="$(mktemp -d "$pcb_root/.build/pcb-export.XXXXXX")"
trap 'rm -rf "$pcb_temp"' EXIT HUP INT TERM
"$pcb_cli" pcb export gerbers \
    --layers F.Cu,B.Cu,F.Mask,B.Mask,F.Silkscreen,B.Silkscreen,F.Paste,Edge.Cuts \
    --no-protel-ext --subtract-soldermask -o "$pcb_temp/" "$pcb_file"
"$pcb_cli" pcb export drill --excellon-separate-th --excellon-units mm \
    --generate-map --map-format pdf \
    --generate-report --report-path "$pcb_temp/drill-report.txt" \
    -o "$pcb_temp/" "$pcb_file"
(
    cd "$pcb_temp"
    zip -q "$pcb_temp/dual-fan-control-fabrication.zip" ./*.gbr ./*.gbrjob ./*.drl
)
cp "$pcb_temp/dual-fan-control-fabrication.zip" "$pcb_dir/"
cp "$pcb_temp/dual-fan-control-PTH-drl_map.pdf" "$pcb_dir/dual-fan-control-drill-plated.pdf"
cp "$pcb_temp/dual-fan-control-NPTH-drl_map.pdf" "$pcb_dir/dual-fan-control-drill-nonplated.pdf"
cp "$pcb_temp/drill-report.txt" "$pcb_dir/dual-fan-control-drill-report.txt"
"$pcb_cli" pcb export pdf --layers F.Cu,B.Cu,F.Silkscreen \
    --common-layers Edge.Cuts --mode-multipage --scale 2 --bg-color '#FFFFFF' \
    -o "$pcb_dir/dual-fan-control-pcb-layers.pdf" "$pcb_file"
"$pcb_cli" pcb export pdf --layers F.Fab,F.Silkscreen,Edge.Cuts \
    --mode-single --scale 2 --black-and-white --bg-color '#FFFFFF' \
    -o "$pcb_dir/dual-fan-control-assembly.pdf" "$pcb_file"
"$pcb_cli" pcb render --width 1800 --height 1400 --quality basic \
    --background opaque -o "$pcb_dir/dual-fan-control-pcb-top.png" "$pcb_file"
"$pcb_cli" pcb render --width 1800 --height 1400 --quality basic \
    --background opaque --rotate 30,0,25 \
    -o "$pcb_dir/dual-fan-control-pcb-3d.png" "$pcb_file"
