# MacBook Pro USB-C Dual 4-Pin PWM Fan Controller & macOS Menu Bar App

Complete hardware, firmware, and native macOS Menu Bar application (`NSStatusItem` + SwiftUI) to drive **two external 4-pin PWM fans** over USB-C based on your MacBook Pro's internal SMC fan speeds and CPU/GPU temperatures.

---

## 1. System Features

* **Dual 4-Pin PWM Fan Support**: Independent 25 kHz hardware PWM control (`PWM1`, `PWM2`) and independent RPM tachometer feedback (`TACH1`, `TACH2`) for Fan 1 and Fan 2.
* **Native macOS Menu Bar App** (lives next to the clock, no Dock icon):
  * **Live Telemetry**: Displays CPU Temperature (°C), GPU Temperature (°C), MacBook internal fan RPMs (`F0Ac`, `F1Ac`), and both external fans' current PWM % and actual RPM.
  * **Auto-Sync Mode (with Ratio Sliders)**: Separate sliders for External Fan 1 and Fan 2 to scale their target speed relative to the MacBook's internal fan curve (`0%` to `200%` multiplier).
  * **Manual Override Mode**: Toggle switch to override automatic sync and manually set Fan 1 and Fan 2 PWM (`0%–100%`) via sliders.
* **Hardware Watchdog**: Automatically spins down external fans if the Mac goes to sleep or USB-C is unplugged.

---

## 2. Hardware & Circuit Diagram (Raspberry Pi Pico RP2040 + Dual 12V 4-Pin PWM Fans + External 12V PSU)

### Microcontroller: **Raspberry Pi Pico (RP2040)**
* Connected to the MacBook Pro via USB-C (using a USB-C to Micro-USB cable, or direct USB-C on a Pico-compatible RP2040 board). `VBUS` (5V) from the Mac powers **only** the Raspberry Pi Pico — **never** connect the 12V supply to the Pico's `VBUS`, `VSYS`, or `3V3` pins.
* **Star-Grounded Common `GND`**:
  * Tie the negative (`-` / `GND`) terminal of the dedicated 12V power supply to a **star ground point** shared by Fan 1 `GND` (Pin 1), Fan 2 `GND` (Pin 1), and the Raspberry Pi Pico `GND` (Physical Pin 38).
  * **Why Star Grounding**: Keeps the 12V motor return current flowing directly between the fans and the 12V PSU, so only microamps of signal reference current flow through the Pico's ground pin.
* **3.3V Logic & Fault Protection on 12V Fans**:
  * **Pin 4 (PWM)**: Driven by `GP2` (Fan 1) and `GP4` (Fan 2) through `1kΩ` series protection resistors.
  * **Pin 3 (TACH)**: Open-collector output inside the fan. Pull up to the Pico's **`3V3(OUT)` (Physical Pin 36)** via `10kΩ` resistors, and place `1kΩ` series resistors inline to `GP3` (Fan 1) and `GP5` (Fan 2). **Never** pull TACH up to 12V.
  * **Decoupling Capacitor**: Place a `100 µF – 470 µF` (25V) electrolytic capacitor across `+12V` and `GND` near the fan headers to absorb motor switching spikes.

### Raspberry Pi Pico Pinout Table

| Connection | Pico Pin (GPIO / Physical Pin) | Fan / PSU Destination | Description |
| :--- | :--- | :--- | :--- |
| **12V PSU `+12V`** | *(Do NOT connect to Pico)* | **Fan 1 & Fan 2 Pin 2 (+12V)** | Dedicated 12V power directly to both fans |
| **12V PSU `GND` (`-`)** | **`GND` (Physical Pin 38)** | **Fan 1 & Fan 2 Pin 1 (GND)** | **Star Ground**: shared reference between 12V PSU, Pico, and fans |
| **Pico `3V3(OUT)`** | **`3V3(OUT)` (Physical Pin 36)** | **Two `10kΩ` pull-up resistors** | Pulls Fan 1 & Fan 2 `TACH` lines up to safe 3.3V logic |
| **Fan 1 PWM** | **`GP2` (Physical Pin 4)** | **Fan 1 Pin 4 (PWM)** *(via `1kΩ`)* | 25 kHz hardware PWM control signal for Fan 1 |
| **Fan 1 TACH** | **`GP3` (Physical Pin 5)** | **Fan 1 Pin 3 (TACH)** *(via `1kΩ`)* | Tachometer RPM input from Fan 1 (2 pulses/rev) |
| **Fan 2 PWM** | **`GP4` (Physical Pin 6)** | **Fan 2 Pin 4 (PWM)** *(via `1kΩ`)* | 25 kHz hardware PWM control signal for Fan 2 |
| **Fan 2 TACH** | **`GP5` (Physical Pin 7)** | **Fan 2 Pin 3 (TACH)** *(via `1kΩ`)* | Tachometer RPM input from Fan 2 (2 pulses/rev) |
| **PSU Enable (Opt.)** | **`GP6` (Physical Pin 9)** | *(Optional 12V Relay / High-Side Switch)* | `HIGH` when either fan duty > 0%, `LOW` at 0% |

### Circuit Schematic

```text
MacBook Pro (USB-C)                                           Dedicated 12V Power Supply
  │                                                             │                    │
  ╠═══ VBUS (5V: powers Pico only) ══╗                          ╠══ +12V ══╦═════════╬════════════════════════════╗
  ╠═══ D+ / D- (USB CDC Serial) ══╗  ║                          ║          ║   ┌───┐ ║                            ║
  ╚═══ GND ════════════════════╦══╬══╬══════════════════════════╩══ GND ═══╬═══╣ C ╠═╬═╦═══════════════════════╗  ║
                               ║  ║  ║        (STAR GROUND JUNCTION)       ║   └───┘ ║ ║  C = 100µF-470µF 25V  ║  ║
                        ┌──────╨──╨──╨───────────┐                         ║         ║ ║                       ║  ║
                        │      USB Port          │                         ║         ║ ║   ┌────────────────┐  ║  ║
                        │   Raspberry Pi Pico    │                         ║         ╚═╬═══► Pin 2 (+12V)   │  ║  ║
                        │       (RP2040)         │                         ║           ╠═══► Pin 1 (GND)    │  ║  ║
                        │                        │                         ║           ║   │                │  ║  ║
                        │  Pin 36 (3V3 OUT) ─────┼───┬───[10kΩ]───┐        ║           ║   │  12V 4-Pin PWM │  ║  ║
                        │                        │   │            │        ║           ║   │  FAN 1         │  ║  ║
                        │  Pin 4  (GP2 - PWM1) ──┼───┼───[1kΩ]────┼────────╫───────────╫───► Pin 4 (PWM)    │  ║  ║
                        │  Pin 5  (GP3 - TACH1) ─┼───┼───[1kΩ]────┴────────╫───────────╫───◄ Pin 3 (TACH)   │  ║  ║
                        │                        │   │                     ║           ║   └────────────────┘  ║  ║
                        │                        │   └───[10kΩ]───┐        ║           ║                       ║  ║
                        │                        │                │        ║           ║   ┌────────────────┐  ║  ║
                        │  Pin 6  (GP4 - PWM2) ──┼───────[1kΩ]────┼────────╫───────────╫───► Pin 4 (PWM)    │  ║  ║
                        │  Pin 7  (GP5 - TACH2) ─┼───────[1kΩ]────┴────────╫───────────╫───◄ Pin 3 (TACH)   │  ║  ║
                        │                        │                         ║           ║   │                │  ║  ║
                        │  Pin 9  (GP6 - EN)    ─┼──► (Opt. 12V Switch)    ║           ║   │  12V 4-Pin PWM │  ║  ║
                        │  Pin 38 (GND)         ─┼─────────────────────────╜           ║   │  FAN 2         │  ║  ║
                        └────────────────────────┘                                     ║   │                │  ║  ║
                                                                                       ╚═══► Pin 1 (GND)    ├──╝  ║
                                                                                           ► Pin 2 (+12V)   ├─────╝
                                                                                           └────────────────┘
```

---

## 3. Raspberry Pi Pico RP2040 Firmware (`dual_fan_controller.ino`)

### Serial Protocol
* **Mac → Pico**: `SET:<pwm1_0_to_255>,<pwm2_0_to_255>\n` (sent every second by the Menu Bar app)
* **Pico → Mac**: `STAT:<rpm1>,<rpm2>,<pwm1>,<pwm2>\n` (sent every second back to the Menu Bar app)

### Arduino Sketch (Earle Philhower `arduino-pico` core — Board: *Raspberry Pi Pico*)

```cpp
#include <Arduino.h>

// Pin Definitions (Raspberry Pi Pico RP2040 GPIO numbers)
const int PIN_PWM1  = 2; // GP2 (Physical Pin 4) -> Fan 1 PWM (Pin 4)
const int PIN_TACH1 = 3; // GP3 (Physical Pin 5) -> Fan 1 Tachometer (Pin 3)
const int PIN_PWM2  = 4; // GP4 (Physical Pin 6) -> Fan 2 PWM (Pin 4)
const int PIN_TACH2 = 5; // GP5 (Physical Pin 7) -> Fan 2 Tachometer (Pin 3)
const int PIN_EN    = 6; // GP6 (Physical Pin 9) -> Optional 12V relay/switch enable
const int PIN_LED   = LED_BUILTIN; // GP25 onboard status LED

volatile uint32_t pulses1 = 0;
volatile uint32_t pulses2 = 0;

int targetPwm1 = 0, targetPwm2 = 0;
int currentPwm1 = 0, currentPwm2 = 0;

unsigned long lastHostMsg = 0;
unsigned long lastTelemetry = 0;
unsigned long lastRamp = 0;

void isrTach1() { pulses1++; }
void isrTach2() { pulses2++; }

void setup() {
  Serial.begin(115200);

  pinMode(PIN_EN, OUTPUT);
  digitalWrite(PIN_EN, LOW);

  pinMode(PIN_TACH1, INPUT_PULLUP);
  pinMode(PIN_TACH2, INPUT_PULLUP);
  attachInterrupt(digitalPinToInterrupt(PIN_TACH1), isrTach1, FALLING);
  attachInterrupt(digitalPinToInterrupt(PIN_TACH2), isrTach2, FALLING);

  // 25 kHz Intel 4-pin PWM specification
  analogWriteFreq(25000);
  analogWriteRange(255);

  pinMode(PIN_PWM1, OUTPUT);
  pinMode(PIN_PWM2, OUTPUT);
  analogWrite(PIN_PWM1, 0);
  analogWrite(PIN_PWM2, 0);
}

void loop() {
  // 1. Read commands from macOS Menu Bar app: "SET:<pwm1>,<pwm2>\n"
  while (Serial.available() > 0) {
    String line = Serial.readStringUntil('
');
    line.trim();
    if (line.startsWith("SET:")) {
      int commaIdx = line.indexOf(',', 4);
      if (commaIdx > 4) {
        int p1 = line.substring(4, commaIdx).toInt();
        int p2 = line.substring(commaIdx + 1).toInt();
        targetPwm1 = constrain(p1, 0, 255);
        targetPwm2 = constrain(p2, 0, 255);
        lastHostMsg = millis();
      }
    }
  }

  // 2. Safety Watchdog: shut off if Mac sleeps/disconnects (>5s without message)
  if (millis() - lastHostMsg > 5000) {
    targetPwm1 = 0;
    targetPwm2 = 0;
  }

  // 3. Smooth ramping (every 25ms)
  if (millis() - lastRamp >= 25) {
    lastRamp = millis();
    if (currentPwm1 < targetPwm1) currentPwm1 = min(currentPwm1 + 3, targetPwm1);
    else if (currentPwm1 > targetPwm1) currentPwm1 = max(currentPwm1 - 3, targetPwm1);

    if (currentPwm2 < targetPwm2) currentPwm2 = min(currentPwm2 + 3, targetPwm2);
    else if (currentPwm2 > targetPwm2) currentPwm2 = max(currentPwm2 - 3, targetPwm2);

    analogWrite(PIN_PWM1, currentPwm1);
    analogWrite(PIN_PWM2, currentPwm2);
    digitalWrite(PIN_EN, (currentPwm1 > 0 || currentPwm2 > 0) ? HIGH : LOW);
  }

  // 4. Send telemetry every 1000ms: "STAT:<rpm1>,<rpm2>,<pwm1>,<pwm2>\n"
  if (millis() - lastTelemetry >= 1000) {
    noInterrupts();
    uint32_t p1 = pulses1; pulses1 = 0;
    uint32_t p2 = pulses2; pulses2 = 0;
    interrupts();
    lastTelemetry = millis();

    // 2 pulses per revolution over 1s => RPM = pulses * 30
    uint32_t rpm1 = p1 * 30;
    uint32_t rpm2 = p2 * 30;

    if (Serial) {
      Serial.printf("STAT:%lu,%lu,%d,%d\n", rpm1, rpm2, currentPwm1, currentPwm2);
    }
  }
}
```

---

## 4. Native macOS Menu Bar App

The macOS application consists of two small files that compile into a standalone native binary (`MacFanBar`) with zero external dependencies:
1. **`smc_bridge.c` / `smc_bridge.h`**: Direct `IOKit` C bridge for `AppleSMC` (reads internal MacBook fan RPMs, CPU temperature, GPU temperature, and auto-discovers the RP2040 USB-C serial port).
2. **`MacFanBar.swift`**: SwiftUI + AppKit Menu Bar app (`NSStatusItem`) providing live temperature/RPM/PWM readouts, ratio sliders for Fan 1 & Fan 2, and a Manual Override mode.

### File 1: `smc_bridge.h`

```c
#ifndef SMC_BRIDGE_H
#define SMC_BRIDGE_H

#include <stdint.h>

typedef struct {
    int fanCount;
    int fan0Rpm;
    int fan1Rpm;
    int fanMinRpm;
    int fanMaxRpm;
    float cpuTemp;
    float gpuTemp;
} MacMetrics;

int smc_init(void);
void smc_close(void);
MacMetrics smc_read_metrics(void);
int serial_open_controller(char *pathOut, int maxLen);

#endif
```

### File 2: `smc_bridge.c`

```c
#include "smc_bridge.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <termios.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/serial/IOSerialKeys.h>
#include <IOKit/usb/USBSpec.h>
#include <CoreFoundation/CoreFoundation.h>

#define KERNEL_INDEX_SMC 2
#define SMC_CMD_READ_BYTES 5
#define SMC_CMD_READ_KEYINFO 9

typedef struct { char major; char minor; char build; char reserved[1]; uint16_t release; } SMCKeyData_vers_t;
typedef struct { uint16_t version; uint16_t length; uint32_t cpuPLimit; uint32_t gpuPLimit; uint32_t memPLimit; } SMCKeyData_pLimitData_t;
typedef struct { uint32_t dataSize; uint32_t dataType; char dataAttributes; } SMCKeyData_keyInfo_t;
typedef unsigned char SMCBytes_t[32];

typedef struct {
    uint32_t key;
    SMCKeyData_vers_t vers;
    SMCKeyData_pLimitData_t pLimitData;
    SMCKeyData_keyInfo_t keyInfo;
    char result;
    char status;
    char data8;
    uint32_t data32;
    SMCBytes_t bytes;
} SMCKeyData_t;

static io_connect_t g_smcConn = 0;

static uint32_t fourCC(const char *s) {
    return ((uint32_t)s[0] << 24) | ((uint32_t)s[1] << 16) | ((uint32_t)s[2] << 8) | (uint32_t)s[3];
}

int smc_init(void) {
    if (g_smcConn) return 1;
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) return 0;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &g_smcConn);
    IOObjectRelease(svc);
    return (kr == kIOReturnSuccess && g_smcConn != 0) ? 1 : 0;
}

void smc_close(void) {
    if (g_smcConn) {
        IOServiceClose(g_smcConn);
        g_smcConn = 0;
    }
}

static int smc_read_float(const char *keyStr, float *outVal) {
    if (!g_smcConn && !smc_init()) return 0;
    SMCKeyData_t in, out;
    memset(&in, 0, sizeof(in));
    memset(&out, 0, sizeof(out));
    in.key = fourCC(keyStr);
    in.data8 = SMC_CMD_READ_KEYINFO;

    size_t outSize = sizeof(out);
    if (IOConnectCallStructMethod(g_smcConn, KERNEL_INDEX_SMC, &in, sizeof(in), &out, &outSize) != kIOReturnSuccess || out.result != 0)
        return 0;

    uint32_t dType = out.keyInfo.dataType;
    uint32_t dSize = out.keyInfo.dataSize;
    in.keyInfo.dataSize = dSize;
    in.data8 = SMC_CMD_READ_BYTES;

    if (IOConnectCallStructMethod(g_smcConn, KERNEL_INDEX_SMC, &in, sizeof(in), &out, &outSize) != kIOReturnSuccess || out.result != 0)
        return 0;

    if (dType == fourCC("flt ") && dSize == 4) {
        float v = 0.0f;
        memcpy(&v, out.bytes, 4);
        *outVal = v;
        return 1;
    } else if (dType == fourCC("sp78") && dSize == 2) {
        int16_t raw = (int16_t)((out.bytes[0] << 8) | out.bytes[1]);
        *outVal = (float)raw / 256.0f;
        return 1;
    } else if (dType == fourCC("fpe2") && dSize == 2) {
        uint16_t raw = ((uint16_t)out.bytes[0] << 8) | out.bytes[1];
        *outVal = (float)raw / 4.0f;
        return 1;
    } else if (dType == fourCC("ui8 ") && dSize == 1) {
        *outVal = (float)out.bytes[0];
        return 1;
    }
    return 0;
}

static float first_valid_temp(const char **keys) {
    for (int i = 0; keys[i] != NULL; i++) {
        float v = 0.0f;
        if (smc_read_float(keys[i], &v) && v > 15.0f && v < 125.0f) {
            return v;
        }
    }
    return 0.0f;
}

MacMetrics smc_read_metrics(void) {
    MacMetrics m = {0, 0, 0, 1200, 5500, 0.0f, 0.0f};
    float fnum = 0.0f;
    if (smc_read_float("FNum", &fnum)) m.fanCount = (int)fnum;

    float v = 0.0f;
    if (smc_read_float("F0Ac", &v)) m.fan0Rpm = (int)v;
    if (smc_read_float("F1Ac", &v)) m.fan1Rpm = (int)v;
    if (smc_read_float("F0Mn", &v) && v > 500) m.fanMinRpm = (int)v;
    if (smc_read_float("F0Mx", &v) && v > 2000) m.fanMaxRpm = (int)v;

    // Apple Silicon (M1/M2/M3/M4) & Intel SMC CPU temperature keys
    const char *cpuKeys[] = {"Tp09", "Tp0T", "Tp01", "Tp05", "TC0P", "TC0E", "TC0D", NULL};
    // Apple Silicon & Intel SMC GPU temperature keys
    const char *gpuKeys[] = {"Tg05", "Tg0D", "Tg0f", "Tg0P", "TG0P", "TG0D", "TG0E", NULL};

    m.cpuTemp = first_valid_temp(cpuKeys);
    m.gpuTemp = first_valid_temp(gpuKeys);
    return m;
}

int serial_open_controller(char *pathOut, int maxLen) {
    CFMutableDictionaryRef classes = IOServiceMatching(kIOSerialBSDServiceValue);
    if (!classes) return -1;

    io_iterator_t iter;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, classes, &iter) != KERN_SUCCESS) return -1;

    io_object_t modem;
    int fd = -1;
    while ((modem = IOIteratorNext(iter))) {
        CFTypeRef callout = IORegistryEntryCreateCFProperty(modem, CFSTR(kIOCalloutDeviceKey), kCFAllocatorDefault, 0);
        if (callout) {
            char path[256] = {0};
            CFStringGetCString((CFStringRef)callout, path, sizeof(path), kCFStringEncodingUTF8);
            CFRelease(callout);

            CFTypeRef vidRef = IORegistryEntrySearchCFProperty(
                modem, kIOServicePlane, CFSTR(kUSBVendorID), kCFAllocatorDefault,
                kIORegistryIterateRecursively | kIORegistryIterateParents);
            int vid = 0;
            if (vidRef) {
                CFNumberGetValue((CFNumberRef)vidRef, kCFNumberIntType, &vid);
                CFRelease(vidRef);
            }

            if (vid == 0x2886 || vid == 0x2E8A || strstr(path, "cu.usbmodem") != NULL) {
                fd = open(path, O_RDWR | O_NOCTTY | O_NONBLOCK);
                if (fd >= 0) {
                    struct termios tty;
                    tcgetattr(fd, &tty);
                    cfsetospeed(&tty, B115200);
                    cfsetispeed(&tty, B115200);
                    cfmakeraw(&tty);
                    tty.c_cflag |= (CLOCAL | CREAD);
                    tcsetattr(fd, TCSANOW, &tty);
                    strncpy(pathOut, path, maxLen - 1);
                    IOObjectRelease(modem);
                    break;
                }
            }
        }
        IOObjectRelease(modem);
    }
    IOObjectRelease(iter);
    return fd;
}
```

### File 3: `MacFanBar.swift` (Menu Bar UI + Controller Logic)

```swift
import Cocoa
import SwiftUI

final class FanViewModel: ObservableObject {
    // Mac Telemetry
    @Published var cpuTemp: Double = 0.0
    @Published var gpuTemp: Double = 0.0
    @Published var macFan0Rpm: Int = 0
    @Published var macFan1Rpm: Int = 0
    @Published var macFanMinRpm: Int = 1200
    @Published var macFanMaxRpm: Int = 5500

    // External Fans Telemetry
    @Published var extFan1Rpm: Int = 0
    @Published var extFan2Rpm: Int = 0
    @Published var extFan1PwmPct: Int = 0
    @Published var extFan2PwmPct: Int = 0
    @Published var isConnected: Bool = false
    @Published var serialPortName: String = "Disconnected"

    // User Controls (Persisted in UserDefaults)
    @Published var manualOverride: Bool = UserDefaults.standard.bool(forKey: "manualOverride") {
        didSet { UserDefaults.standard.set(manualOverride, forKey: "manualOverride") }
    }
    // Ratio sliders: 0.0x to 2.0x of MacBook normalized fan percentage (default 1.0 = 100%)
    @Published var fan1Ratio: Double = (UserDefaults.standard.object(forKey: "fan1Ratio") as? Double) ?? 1.0 {
        didSet { UserDefaults.standard.set(fan1Ratio, forKey: "fan1Ratio") }
    }
    @Published var fan2Ratio: Double = (UserDefaults.standard.object(forKey: "fan2Ratio") as? Double) ?? 1.0 {
        didSet { UserDefaults.standard.set(fan2Ratio, forKey: "fan2Ratio") }
    }
    // Manual Override PWM % (0 - 100%)
    @Published var manualFan1Pct: Double = (UserDefaults.standard.object(forKey: "manualFan1Pct") as? Double) ?? 50.0 {
        didSet { UserDefaults.standard.set(manualFan1Pct, forKey: "manualFan1Pct") }
    }
    @Published var manualFan2Pct: Double = (UserDefaults.standard.object(forKey: "manualFan2Pct") as? Double) ?? 50.0 {
        didSet { UserDefaults.standard.set(manualFan2Pct, forKey: "manualFan2Pct") }
    }

    private var serialFd: Int32 = -1
    private var rxBuffer: String = ""
    private var timer: Timer?
    var onStatusTitleUpdate: ((String) -> Void)?

    init() {
        _ = smc_init()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        tick()
    }

    deinit {
        if serialFd >= 0 { close(serialFd) }
        smc_close()
    }

    var macNormalizedPct: Double {
        let maxMacRpm = max(macFan0Rpm, macFan1Rpm)
        if maxMacRpm < macFanMinRpm { return 0.0 }
        let span = max(1, macFanMaxRpm - macFanMinRpm)
        let norm = Double(maxMacRpm - macFanMinRpm) / Double(span)
        return min(max(norm * 100.0, 0.0), 100.0)
    }

    private func tick() {
        // 1. Read AppleSMC sensors
        let m = smc_read_metrics()
        cpuTemp = Double(m.cpuTemp)
        gpuTemp = Double(m.gpuTemp)
        macFan0Rpm = Int(m.fan0Rpm)
        macFan1Rpm = Int(m.fan1Rpm)
        macFanMinRpm = Int(m.fanMinRpm)
        macFanMaxRpm = Int(m.fanMaxRpm)

        // 2. Calculate Target PWM % for Fan 1 & Fan 2
        let targetPct1: Double
        let targetPct2: Double
        if manualOverride {
            targetPct1 = manualFan1Pct
            targetPct2 = manualFan2Pct
        } else {
            let basePct = macNormalizedPct
            targetPct1 = min(max(basePct * fan1Ratio, 0.0), 100.0)
            targetPct2 = min(max(basePct * fan2Ratio, 0.0), 100.0)
        }

        let pwm1Byte = Int((targetPct1 / 100.0) * 255.0)
        let pwm2Byte = Int((targetPct2 / 100.0) * 255.0)

        // 3. Connect & communicate with RP2040 over USB-C
        if serialFd < 0 {
            var cPath = [CChar](repeating: 0, count: 256)
            serialFd = serial_open_controller(&cPath, 256)
            if serialFd >= 0 {
                isConnected = true
                serialPortName = String(cString: cPath)
            } else {
                isConnected = false
                serialPortName = "Disconnected"
                extFan1PwmPct = Int(targetPct1.rounded())
                extFan2PwmPct = Int(targetPct2.rounded())
            }
        }

        if serialFd >= 0 {
            let cmd = "SET:\(pwm1Byte),\(pwm2Byte)\n"
            let written = cmd.withCString { ptr in
                write(serialFd, ptr, strlen(ptr))
            }
            if written < 0 {
                close(serialFd)
                serialFd = -1
                isConnected = false
                serialPortName = "Disconnected"
            } else {
                readSerialTelemetry()
            }
        }

        let menuText = String(format: "%.0f°C | %d%%", cpuTemp, extFan1PwmPct)
        onStatusTitleUpdate?(menuText)
    }

    private func readSerialTelemetry() {
        var buf = [UInt8](repeating: 0, count: 256)
        let n = read(serialFd, &buf, buf.count)
        if n > 0, let chunk = String(bytes: buf[0..<n], encoding: .utf8) {
            rxBuffer.append(chunk)
            let lines = rxBuffer.components(separatedBy: "\n")
            rxBuffer = lines.last ?? ""
            for line in lines.dropLast() {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                // Format: STAT:<rpm1>,<rpm2>,<pwm1>,<pwm2>
                if trimmed.hasPrefix("STAT:") {
                    let parts = trimmed.dropFirst(5).split(separator: ",")
                    if parts.count == 4 {
                        extFan1Rpm = Int(parts[0]) ?? 0
                        extFan2Rpm = Int(parts[1]) ?? 0
                        let p1 = Int(parts[2]) ?? 0
                        let p2 = Int(parts[3]) ?? 0
                        extFan1PwmPct = Int((Double(p1) / 255.0 * 100.0).rounded())
                        extFan2PwmPct = Int((Double(p2) / 255.0 * 100.0).rounded())
                    }
                }
            }
        }
    }
}

struct FanControlPopoverView: View {
    @ObservedObject var vm: FanViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                Text("MacBook USB-C Fan Controller")
                    .font(.headline)
                Spacer()
                Circle()
                    .fill(vm.isConnected ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text(vm.isConnected ? "USB-C Online" : "No USB")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Divider()

            // Temperatures & Mac Internal Fans
            VStack(alignment: .leading, spacing: 6) {
                Text("MACBOOK TELEMETRY")
                    .font(.caption2).bold().foregroundColor(.secondary)
                HStack {
                    Label(String(format: "CPU: %.1f °C", vm.cpuTemp), systemImage: "cpu")
                    Spacer()
                    Label(String(format: "GPU: %.1f °C", vm.gpuTemp), systemImage: "display")
                }
                .font(.system(.body, design: .monospaced))

                HStack {
                    Text("Mac Fan 1: \(vm.macFan0Rpm) RPM")
                    Spacer()
                    Text("Mac Fan 2: \(vm.macFan1Rpm) RPM")
                }
                .font(.system(.caption, design: .monospaced))
                Text(String(format: "Mac Fan Curve Load: %.0f%%", vm.macNormalizedPct))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Divider()

            // External Fans Live Output
            VStack(alignment: .leading, spacing: 6) {
                Text("EXTERNAL 4-PIN PWM FANS")
                    .font(.caption2).bold().foregroundColor(.secondary)
                HStack {
                    Text("Ext Fan 1: \(vm.extFan1PwmPct)% PWM (\(vm.extFan1Rpm) RPM)")
                    Spacer()
                }
                .font(.system(.caption, design: .monospaced))
                HStack {
                    Text("Ext Fan 2: \(vm.extFan2PwmPct)% PWM (\(vm.extFan2Rpm) RPM)")
                    Spacer()
                }
                .font(.system(.caption, design: .monospaced))
            }

            Divider()

            // Mode Toggle & Sliders
            Toggle("Manual PWM Override", isOn: $vm.manualOverride)
                .font(.subheadline.bold())

            if vm.manualOverride {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Manual Fan 1 PWM: \(Int(vm.manualFan1Pct))%")
                        .font(.caption)
                    Slider(value: $vm.manualFan1Pct, in: 0...100, step: 1)

                    Text("Manual Fan 2 PWM: \(Int(vm.manualFan2Pct))%")
                        .font(.caption)
                    Slider(value: $vm.manualFan2Pct, in: 0...100, step: 1)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Fan 1 Ratio vs. Notebook Fan: \(Int(vm.fan1Ratio * 100))%")
                        .font(.caption)
                    Slider(value: $vm.fan1Ratio, in: 0.0...2.0, step: 0.05)

                    Text("Fan 2 Ratio vs. Notebook Fan: \(Int(vm.fan2Ratio * 100))%")
                        .font(.caption)
                    Slider(value: $vm.fan2Ratio, in: 0.0...2.0, step: 0.05)
                }
            }

            Divider()

            HStack {
                Text(vm.serialPortName)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Spacer()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 310)
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var popover = NSPopover()
    var vm = FanViewModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "fanblades.fill", accessibilityDescription: "Fan Controller")
            button.imagePosition = .imageLeading
            button.title = " --°C"
            button.action = #selector(togglePopover(_:))
            button.target = self
        }

        popover.contentSize = NSSize(width: 310, height: 380)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: FanControlPopoverView(vm: vm))

        vm.onStatusTitleUpdate = { [weak self] text in
            DispatchQueue.main.async {
                self?.statusItem.button?.title = " " + text
            }
        }
    }

    @objc func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory) // Hides Dock icon, lives strictly in Menu Bar
let delegate = AppDelegate()
app.delegate = delegate
app.run()
```

---

## 5. Build & Run Instructions (macOS)

Save `smc_bridge.h`, `smc_bridge.c`, and `MacFanBar.swift` in the same folder on your Mac, then compile and launch with a single command:

```bash
# 1. Compile the C SMC/Serial bridge
clang -O2 -c smc_bridge.c -o smc_bridge.o

# 2. Compile the Swift Menu Bar app and link IOKit + AppKit + SwiftUI
swiftc -O MacFanBar.swift smc_bridge.o \
  -import-objc-header smc_bridge.h \
  -framework IOKit -framework CoreFoundation -framework AppKit -framework SwiftUI \
  -o MacFanBar

# 3. Run the Menu Bar App
./MacFanBar
```

### Optional: Package as a `.app` Bundle for Login Items
```bash
mkdir -p MacFanBar.app/Contents/MacOS
cp MacFanBar MacFanBar.app/Contents/MacOS/
cat << 'EOF' > MacFanBar.app/Contents/Info.plist
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>MacFanBar</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.MacFanBar</string>
    <key>CFBundleName</key>
    <string>MacFanBar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF
mv MacFanBar.app /Applications/
open /Applications/MacFanBar.app
```
