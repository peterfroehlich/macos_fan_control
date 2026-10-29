# Circuit with independent 12V cutoffs

Start with all PWM, tach, USB, and ground connections from the [simple circuit](hardware-simple.md). Replace each fan's direct +12V connection with its own high-side switch. Flash `switched` firmware (`FAN_POWER_SWITCHES=1`, the checked-in default).

| Channel | Enable GPIO | Pico physical pin |
| --- | --- | --- |
| Fan 1 power | GP6 | 9 |
| Fan 2 power | GP7 | 10 |

## One switch per fan

A discrete implementation uses a P-channel MOSFET and a separate NPN gate driver:

```text
Fused +12V ───────────── source, P-channel MOSFET
             │                  drain ───────── fan pin 2, +12V
            100kΩ
             │
             ├───────── gate
             │
             1kΩ
             │
             collector, NPN
             emitter ───────────────────────── common GND

GP6/GP7 ── 10kΩ ──┬── base, NPN
                   │
                 100kΩ
                   │
                  GND
```

Use a P-channel MOSFET rated for at least 30V drain-source, at least ±20V gate-source, and the actual fan startup current. Its on-resistance must be specified at approximately -10V gate drive and low enough for acceptable heating. Check the selected device's source/drain/body-diode orientation and pinout: the source goes to the supply. This circuit is for a regulated 12V system, not 24V. Verify supply transient limits against the chosen MOSFET; add an appropriately selected clamp if needed.

The driver NPN can be a 2N3904 with its actual pinout checked. GP high pulls the PMOS gate down and enables fan power. With GP low, floating, or unpowered, the gate-source resistor turns it off. The 100kΩ NPN base pull-down ensures an unpowered Pico cannot enable the switch.

An integrated high-side load switch can replace this circuit if it tolerates the 12V supply and transients, supports 3.3V active-high enable, defaults off with an unpowered host, and handles the fan's startup/inrush current. A relay coil must not be driven directly from GPIO; a relay needs its own driver and flyback suppression.

Keep the main 100–470µF decoupling capacitor across the unswitched 12V input near the fan headers. Any additional capacitance after a switch contributes to inrush and must be included in switch/PSU sizing. Keep fan grounds permanently connected; switch +12V only.

## Power behavior

- Each fan's power is removed immediately for target zero, USB CDC disconnect, a latched stall on that channel, or heartbeat expiry. Startup boost/ramping applies only when running; stop does not ramp.
- Removing USB power or resetting the Pico releases the enable GPIOs and the hardware pull-downs turn both switches off independently of firmware.
- The watchdog covers firmware hangs by resetting the Pico after two seconds. An output stuck high before watchdog recovery can keep a fan powered during that interval.
- Changing one fan's target to zero does not interrupt the other fan's power.
- Removing power permits mechanical coast-down; “off” does not mean the rotor stops instantaneously.

This is supplemental cooling equipment, not a safety-rated shutdown system. MOSFET shorts, wiring faults, and a failed PSU are outside the software timeout guarantee. Complete the [bench checks](validation.md).
