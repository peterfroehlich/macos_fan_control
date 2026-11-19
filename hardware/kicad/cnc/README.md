# CNC isolation-milling inputs

This board is intended to be cut from a **single-sided copper-clad blank**: copper and all SMD parts underneath, through-hole parts and nine insulated wire links on top. The CAM inputs preserve the 85 × 70 mm layout and all 76 unplated holes.

**Machine/tool compatibility is pending. These are geometry inputs, not machine G-code.** The current electrical DRC passes, but the machine, effective cutter width, blank material/thickness, and CAM setup must be confirmed before generating machining-ready toolpaths. The drawing's 1.6 mm board thickness is a design assumption, not a measured stock thickness.

For a visual demonstration in Candle, see the separate **[example G-code previews](preview/README.md)**. These use sample values and are not validated for machining.

## Files to import into CAM

| File | Purpose |
| --- | --- |
| [copper-bottom.gbr](copper-bottom.gbr) | Copper **to retain**; generate isolation cuts around it |
| [drill-all-nonplated.drl](drill-all-nonplated.drl) | All 76 hole centers and nominal diameters, in mm |
| [board-outline.gbr](board-outline.gbr) | Finished board boundary; generate an outside-compensated cutout |
| [manifest.json](manifest.json) | Source hash, hole counts, dimensions, orientation, and preparation status |

Solder-mask, paste, and silkscreen Gerbers are deliberately excluded: they are not milling operations. Use the repository's assembly PDFs and BOM to place components on the bare board. Retain the ground copper; it is part of the electrical circuit.

## Orientation and a common datum

All three geometry files share **the same unmodified KiCad coordinate frame**: X = 100…185 mm and Y = −170…−100 mm. No cutter compensation, mirroring, machine work offset, feeds, depths, or safe-Z values have been applied.

Machine the board **copper-side up**. Orient/mirror the **entire CAM job together**, including copper, drills, and outline, to match the copper-side assembly drawing. If your CAM software already flips a bottom layer, account for that automatic transformation rather than adding another flip. Do not mix the already mirrored copper-side PDF with the raw Gerber and drill coordinates.

For reference, one valid copper-side local frame is:

```text
X_local = 185 − X_source
Y_local = Y_source + 170
```

Apply that transform once to all inputs, only if CAM has not already oriented the bottom side. The resulting board bounds are X = 0…85 mm and Y = 0…70 mm. This is a geometric reference frame, not a prescribed machine work offset. Viewed from the copper side, the fan connectors are on the left and the Pico socket rows on the right. Check the asymmetric connector pattern, not just the symmetric mounting holes.

## Features the cutter must resolve

| Feature | Current drawing |
| --- | --- |
| Nominal design clearance floor | 0.20 mm; this is a rule, not a measured CAM minimum |
| Clearance around the ground pour | 0.25 mm |
| Signal / power trace widths | 0.30 / 0.60 mm |
| Ground-pour minimum thickness | 0.20 mm |
| Smallest nominal through-hole annular ring | 0.30 mm, on the Pico socket pads |
| Holes | 20 × 0.8 mm, 40 × 1.0 mm, 8 × 1.02 mm, 2 × 1.1 mm, 2 × 1.3 mm, 4 × 3.2 mm |

The cutting width, plus the machine's positioning/runout margin, must fit the isolation gaps. A 0.4 mm end mill cannot cut the existing 0.20–0.25 mm gaps. SOT-23 pads and the copper near them also need a detailed CAM check. Wider clearances may require rerouting and changes to the ground links; simply selecting a wider cutter is insufficient. [Manufacturer guidance on trace/pad spacing](https://support.bantamtools.com/hc/en-us/articles/115003453943-Design-Considerations-for-the-Bantam-Tools-Desktop-PCB-Milling-Machine).

For a flat-tipped V-bit with included angle θ, the idealized cutting width at depth z is:

```text
width = tip_diameter + 2 × z × tan(θ / 2)
```

For example, a 0.10 mm tip / 30° bit at 0.05 mm depth cuts approximately 0.127 mm wide before runout or surface-height errors. This illustrates the geometry; it is **not a selected machining depth**. Use the actual bit specification and surface-height control. A V-bit's width changes with depth, and it is not the tool for drilling holes or cutting out the board. [Manufacturer explanation of engraving-bit isolation milling](https://support.bantamtools.com/hc/en-us/articles/115001656913-Engraving-Bit-Isolation-Milling).

## CAM sequence

1. Enter the actual stock material/thickness and tool data. Establish a flat, secured surface and the machine's probing/height-map procedure.
2. Import all three geometry files with a common origin and copper-side orientation. Confirm their alignment and the 85 × 70 mm outline.
3. Simulate isolation milling. Confirm that every intended gap is opened and every trace, SMD pad, socket annulus, and ground connection remains intact. The Gerber marks retained copper, not the cutter's centerline. Extra copper clearing near SMD pads may help assembly without solder mask, but must preserve the intended ground geometry.
4. Generate drilling or hole-milling operations using the available tools. Preserve nominal hole sizes; do not silently round the 1.02 mm fan-header holes. Confirm the fit of the actual purchased connectors if changing a hole size.
5. Generate the compensated outline cut last, with suitable workholding/tabs so the board stays secure during isolation and drilling. Keep clamps clear of all planned operations.
6. Inspect the cut board for burrs and check isolation/continuity before assembly. Fit the nine top-side wire links before the 8.5 mm Pico sockets, and solder SMD parts on the copper side.

Do not infer feeds, spindle speed, cutting depth, safe travel height, or controller dialect from these files. They need the actual machine, tool, and material configuration. Follow the machine's material-handling and extraction requirements, particularly for fiberglass stock.

## Regenerate

From the repository root:

```sh
./scripts/export-cnc.sh
```

The script checks ERC/DRC and the single-layer restrictions, exports fresh aligned geometry, and builds `hardware/kicad/dual-fan-control-cnc.zip`. It does not modify the layout, choose a cutter, or generate executable toolpaths.
