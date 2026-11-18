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
python3 scripts/prepare-single-sided-drill.py "$pcb_file" \
    "$pcb_temp/dual-fan-control-drill-only.kicad_pcb"
python3 scripts/prepare-single-sided-drill.py "$pcb_file" \
    "$pcb_temp/dual-fan-control-render.kicad_pcb" --render
"$pcb_cli" pcb export gerbers \
    --layers B.Cu,B.Mask,F.Silkscreen,B.Silkscreen,B.Paste,Edge.Cuts \
    --no-protel-ext --subtract-soldermask -o "$pcb_temp/" "$pcb_file"
"$pcb_cli" pcb export drill --excellon-separate-th --excellon-units mm \
    --generate-map --map-format pdf \
    --generate-report --report-path "$pcb_temp/drill-report.txt" \
    -o "$pcb_temp/" "$pcb_temp/dual-fan-control-drill-only.kicad_pcb"
mv "$pcb_temp/dual-fan-control-drill-only-NPTH.drl" "$pcb_temp/dual-fan-control-NPTH.drl"
cat > "$pcb_temp/FABRICATION.txt" <<'EOF'
SINGLE-SIDED PCB: 85 x 70 mm, 1.6 mm FR-4, 1 oz copper.
ONE copper layer: B.Cu only. NO front copper. NO vias. ALL holes NONPLATED.
SMD parts on bottom/copper side; Pico, connectors, C1 and insulated wire links on top.
Fit all nine wire links; fit them before installing the 8.5 mm Pico socket strips.
Gerbers and Excellon use the same absolute coordinates, in millimeters.
KiCad's two-layer project/pad placeholders do not specify the manufactured stackup.
Do not add a front copper layer or plated holes based on those placeholders.
Prototype: confirm purchased part fit and validate the circuit before service.
EOF
(
    cd "$pcb_temp"
    zip -q "$pcb_temp/dual-fan-control-fabrication.zip" ./*.gbr dual-fan-control-NPTH.drl FABRICATION.txt
)
cp "$pcb_temp/dual-fan-control-fabrication.zip" "$pcb_dir/"
cp "$pcb_temp/dual-fan-control-drill-only-NPTH-drl_map.pdf" "$pcb_dir/dual-fan-control-drill-map.pdf"
cp "$pcb_temp/drill-report.txt" "$pcb_dir/dual-fan-control-drill-report.txt"
"$pcb_cli" pcb export pdf --layers B.Cu,F.Silkscreen,B.Silkscreen \
    --common-layers Edge.Cuts --mode-multipage --scale 2 --bg-color '#FFFFFF' \
    -o "$pcb_dir/dual-fan-control-pcb-layers.pdf" "$pcb_file"
"$pcb_cli" pcb export pdf --layers F.Fab,F.Silkscreen,Edge.Cuts \
    --mode-single --scale 2 --black-and-white --bg-color '#FFFFFF' \
    -o "$pcb_dir/dual-fan-control-assembly.pdf" "$pcb_file"
"$pcb_cli" pcb export pdf --layers B.Fab,B.Silkscreen,Edge.Cuts \
    --mode-single --mirror --scale 2 --black-and-white --bg-color '#FFFFFF' \
    -o "$pcb_dir/dual-fan-control-assembly-bottom.pdf" "$pcb_file"
"$pcb_cli" pcb export pdf --layers B.Cu,Edge.Cuts \
    --mode-single --mirror --scale 1 --black-and-white --bg-color '#FFFFFF' \
    -o "$pcb_dir/dual-fan-control-copper-bottom.pdf" "$pcb_file"
"$pcb_cli" pcb render --width 1800 --height 1400 --quality basic \
    --background opaque -o "$pcb_dir/dual-fan-control-pcb-top.png" "$pcb_temp/dual-fan-control-render.kicad_pcb"
"$pcb_cli" pcb render --width 1800 --height 1400 --quality basic --side bottom \
    --background opaque -o "$pcb_dir/dual-fan-control-pcb-bottom.png" "$pcb_temp/dual-fan-control-render.kicad_pcb"
"$pcb_cli" pcb render --width 1800 --height 1400 --quality basic \
    --background opaque --rotate 30,0,25 \
    -o "$pcb_dir/dual-fan-control-pcb-3d.png" "$pcb_temp/dual-fan-control-render.kicad_pcb"
