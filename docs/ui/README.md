# Dashboard and configuration

Version 0.3.0 implements the selected compact two-row plate layout. The dashboard is 560 × 548 points in its normal state; a visible sensor/stall warning can increase its height. Primary metric numbers are 40 points, with 16–18 point supporting text.

![Two-row dashboard](dashboard.png)

The footer gear opens a separate 360 × 560 point configuration popover. It contains all four control modes, the shared manual PWM slider, automatic ratio and temperature settings, sensor/connection details, controller reset, and Quit. Expanded sections scroll; the footer actions stay visible. The dashboard remains open while configuration is used.

![Configuration menu](configuration.png)

These images were rendered from the actual SwiftUI views with isolated sample data and no hardware service running. Control colors can vary with system appearance and window activation. Offline values display as unavailable, and active cooling fallback/stall notices remain on the main dashboard.
