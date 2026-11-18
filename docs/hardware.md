# Shared 12V cutoff for both fans

For the complete **TSM3401 + BC848C SMD implementation**, use the [editable KiCad project and parts list](../hardware/kicad/README.md) or [full single-sheet PDF](../hardware/kicad/dual-fan-control.pdf). It includes all power, PWM, tach, and Pico connections. The sectional drawings below show the same topology with generic transistor choices.

Build the [shared PWM driver and two tach inputs](hardware-simple.md), then add **one** high-side power switch. Its output feeds pin 2 of **both fans in parallel**. This replaces both direct +12V wires; all grounds stay connected.

Flash `switched` firmware (`FAN_POWER_CUTOFF=1`, protocol 2). **GP6, physical pin 9**, controls the one shared switch. GP4 and GP7 are unused. Do not connect GPIO outputs together.

## One power circuit

![One GP6-controlled high-side MOSFET switches the 12V supply to both fans](circuits/shared-cutoff.png)

[Zoomable SVG](circuits/shared-cutoff.svg) · [Print PDF](circuits/shared-cutoff.pdf) · [All four sheets](circuits/all-circuits.pdf)

Q2 is a P-channel MOSFET: source to fused 12V, drain to both fan pin 2 connections. Its gate has a 100kΩ resistor to source and a 1kΩ connection to Q3's collector. Q3 is a 2N3904 NPN: emitter to common ground, base from GP6 through 10kΩ, and 100kΩ from base to ground.

GP6 HIGH pulls Q2's gate low and powers both fans. With GP6 LOW, floating, or unpowered, the resistors return Q2 to off. The one switch carries the **combined motor current**; the PWM transistor Q1 carries only the small PWM signal current.

## Ratings and wiring

For two stated 12V, 2W fans, nominal load is about 4W / 12V = 0.33A. The published Wonder Tornado models reach 0.4A combined running current. Allow additional margin for simultaneous startup and any downstream capacitance; startup current is not specified on the published [Scythe page](https://www.scytheus.com/wonder-tornado-120).

Select Q2 with at least 30V drain-source rating, at least ±20V gate-source rating, and sufficient continuous/pulsed current and thermal capacity for both fans together. A device capable of at least 2A continuous under the actual board conditions provides running-current margin; verify its startup capability rather than assuming that its headline current rating is sufficient. Its on-resistance must be specified around -10V gate drive. Check source/drain/body-diode orientation and actual package pinout.

This discrete gate circuit is for regulated 12V, not 24V. Check transients against the chosen device limits. Keep the main 100–470µF and 100nF capacitors on the **unswitched** 12V input. Additional downstream capacitance adds switch inrush. Size the fuse and wiring for the real startup current.

An integrated high-side load switch can replace Q2/Q3 if it accepts 12V and transients, supports 3.3V active-high enable, defaults off when the Pico is unpowered, and handles the combined fan load. A relay requires its own coil driver and flyback suppression.

## Behavior

- A nonzero shared command prepares PWM, then enables the one switch. Both fans receive the same startup boost and PWM duty.
- A zero command removes both fans' power immediately; stop does not ramp. Mechanical coast-down still takes time.
- Closing USB CDC, five-second host timeout, Pico reset, or loss of Pico power requests/removes shared power. The hardware pull-downs enforce off during reset and unplugging.
- A latched tach/stall fault requests **100% PWM with power still enabled**, so the healthy fan continues cooling. Disable both fans to clear the latch. A shared switch cannot isolate one stalled fan.
- Host timeout and disconnect still turn both off even if a stall fallback was active. A firmware hang can retain output until the two-second watchdog resets the Pico.

This replaces the earlier independent-cutoff design. Do not wire this version using the retired GP7 enable or GP4 PWM outputs. Complete the [bench checks](validation.md) before relying on the assembled circuit.
