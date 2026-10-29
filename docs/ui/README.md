# Dashboard and configuration

Version 0.3.1 uses the selected compact two-row plate layout at **70% scale**. The dashboard is approximately **392 × 384 points** in its normal state; a visible sensor/stall warning can increase its height. The original 560 × 548 point layout, including text, controls, icons, and spacing, is scaled uniformly. Primary metric numbers render at 28 points.

![Two-row dashboard](dashboard.png)

The footer gear opens a separate 252 × 392 point configuration popover. It contains all four control modes, the shared manual PWM slider, automatic ratio and temperature settings, sensor/connection details, controller reset, and Quit. Expanded sections scroll; the footer actions stay visible. The dashboard remains open while configuration is used.

![Configuration menu](configuration.png)

These images were rendered from the actual SwiftUI views with isolated sample data and no hardware service running. Control colors can vary with system appearance and window activation. Offline values display as unavailable, and active cooling fallback/stall notices remain on the main dashboard.
