# Example G-code for Candle

Open **[PREVIEW_ONLY-01-isolation.nc](PREVIEW_ONLY-01-isolation.nc)** in Candle using **File → Open** to see the copper isolation toolpath. The other files show all 76 drill locations and the outside-compensated cutout. Load them separately; they use the same origin and copper-side orientation.

**For visual inspection only. Do not send/run these files on the CNC.** Actual tools, stock, workholding, travel clearance, feeds, and surface-height compensation have not been validated. Spindle-enable commands and RPM settings are removed, and each file starts with `M5` and an `M0` pause before motion. These precautions do not prevent motion if the program is sent and resumed.

| Setting | Example used |
| --- | --- |
| Isolation bit | 0.10 mm tip, 30° included angle V-bit |
| Isolation depth / effective width | −0.05 mm / approximately 0.127 mm |
| Isolation feed / plunge | 100 / 30 mm/min |
| Blank thickness | Assumed 1.6 mm; material not confirmed |
| Drilling | Six nominal sizes from the Excellon file; 30 mm/min to −1.8 mm |
| Cutout bit | 1.0 mm end mill |
| Cutout feed / plunge | 80 / 20 mm/min |
| Cutout depth / stepdown | −1.8 mm / 0.3 mm |
| Cutout tabs | Four requested, 3 mm nominal width, 0.4 mm material retained |
| Rapid / tool-change Z | +3 / +10 mm relative to the assumed copper surface |
| Nominal spindle setting | 10,000 RPM supplied to CAM, removed from preview G-code |

Z=0 represents the copper surface. X=0/Y=0 is the lower-left finished board corner viewed copper-side up; the board boundary is 85 × 70 mm. Fan connectors are on the left, Pico sockets on the right. The cutout centerline extends about 0.5 mm outside the board for the 1 mm cutter. No probing, machine homing, work-offset setting, or height-map compensation is included.

The drill preview preserves all nominal diameters (0.8, 1.0, 1.02, 1.1, 1.3, and 3.2 mm), with comments and pauses between tool groups. It illustrates locations and depths; it is not a tooling plan for the available drill set.

Regenerate from the repository root with pcb2gcode 3.1.0 installed:

```sh
python3 scripts/preview-cnc.py
```

[settings.json](settings.json) records example settings, bounds, and source/output hashes. This preview is separate from the production CAM-input ZIP and does not change its pending machine-configuration status.
