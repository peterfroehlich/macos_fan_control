#include "SMCBridge.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/serial/IOSerialKeys.h>
#include <sys/ioctl.h>
#include <mach/mach.h>
#include <fcntl.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>

typedef struct { uint8_t major, minor, build, reserved; uint16_t release; } Version;
typedef struct { uint16_t version, length; uint32_t cpu, gpu, memory; } Limits;
typedef struct { uint32_t size, type; uint8_t attributes; } KeyInfo;
typedef struct {
    uint32_t key;
    Version version;
    Limits limits;
    KeyInfo info;
    uint8_t result, status, command;
    uint32_t data;
    uint8_t bytes[32];
} SMCData;
_Static_assert(sizeof(SMCData) == 80, "Unexpected AppleSMC ABI");
static io_connect_t connection;
static char cached_cpu_key[5];
static char cached_gpu_key[5];

static uint32_t fourcc(const char *s) {
    return (uint32_t)(uint8_t)s[0] << 24 | (uint32_t)(uint8_t)s[1] << 16 |
           (uint32_t)(uint8_t)s[2] << 8 | (uint8_t)s[3];
}
int smc_init(void) {
    if (connection) return 1;
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return 0;
    kern_return_t result = IOServiceOpen(service, mach_task_self(), 0, &connection);
    IOObjectRelease(service);
    if (result != KERN_SUCCESS) connection = 0;
    return connection != 0;
}
void smc_close(void) {
    if (connection) IOServiceClose(connection);
    connection = 0;
    cached_cpu_key[0] = '\0';
    cached_gpu_key[0] = '\0';
}
static int call(SMCData *in, SMCData *out) {
    size_t size = sizeof(*out);
    memset(out, 0, size);
    kern_return_t result = IOConnectCallStructMethod(connection, 2, in, sizeof(*in), out, &size);
    if (result != KERN_SUCCESS) { smc_close(); return 0; }
    return size == sizeof(*out) && out->result == 0;
}
static float read_value(const char *key) {
    if (!smc_init()) return NAN;
    SMCData in = {0}, out;
    in.key = fourcc(key);
    in.command = 9;
    if (!call(&in, &out)) return NAN;
    uint32_t type = out.info.type, size = out.info.size;
    if (size == 0 || size > sizeof(out.bytes)) return NAN;
    in.info.size = size;
    in.command = 5;
    if (!call(&in, &out)) return NAN;
    float value = NAN;
    if (type == fourcc("flt ") && size == 4) memcpy(&value, out.bytes, 4);
    else if (type == fourcc("sp78") && size == 2)
        value = (int16_t)((uint16_t)out.bytes[0] << 8 | out.bytes[1]) / 256.0f;
    else if (type == fourcc("fpe2") && size == 2)
        value = ((uint16_t)out.bytes[0] << 8 | out.bytes[1]) / 4.0f;
    else if (type == fourcc("ui8 ") && size == 1) value = out.bytes[0];
    return isfinite(value) ? value : NAN;
}
static float temperature(const char *const *keys, char cached[5], char selected[5]) {
    if (cached[0]) {
        float value = read_value(cached);
        if (isfinite(value) && value > 0 && value < 125) {
            memcpy(selected, cached, 5);
            return value;
        }
        cached[0] = '\0';
    }
    for (int i = 0; keys[i]; ++i) {
        float value = read_value(keys[i]);
        if (isfinite(value) && value > 0 && value < 125) {
            memcpy(cached, keys[i], 5);
            memcpy(selected, keys[i], 5);
            return value;
        }
    }
    return NAN;
}
MacMetrics smc_read_metrics(void) {
    MacMetrics metrics = {.fanCount = -1, .cpuTemp = NAN, .gpuTemp = NAN};
    for (int i = 0; i < 2; ++i) metrics.fans[i] = (FanMetrics){NAN, NAN, NAN};
    float count = read_value("FNum");
    if (isfinite(count) && count >= 0 && count <= 16) metrics.fanCount = (int)count;
    for (int i = 0; i < 2 && i < metrics.fanCount; ++i) {
        char key[5];
        snprintf(key, sizeof(key), "F%dAc", i); metrics.fans[i].rpm = read_value(key);
        snprintf(key, sizeof(key), "F%dMn", i); metrics.fans[i].minimum = read_value(key);
        snprintf(key, sizeof(key), "F%dMx", i); metrics.fans[i].maximum = read_value(key);
    }
    // Candidate keys, not a universal model-specific sensor mapping. Expose the chosen key.
    const char *cpu[] = {"TCMb", "TC0P", "TC0E", "TC0D", "Tp09", "Tp0T", "Tp01", "Tp05", "Tp00", "Tp04", NULL};
    const char *gpu[] = {"TG0P", "TG0D", "TG0E", "Tg05", "Tg0D", "Tg0f", "Tg0P", "Tg0C", "Tg08", NULL};
    metrics.cpuTemp = temperature(cpu, cached_cpu_key, metrics.cpuKey);
    metrics.gpuTemp = temperature(gpu, cached_gpu_key, metrics.gpuKey);
    return metrics;
}

static CFTypeRef property(io_object_t service, CFStringRef key) {
    return IORegistryEntrySearchCFProperty(service, kIOServicePlane, key, kCFAllocatorDefault,
                                           kIORegistryIterateRecursively | kIORegistryIterateParents);
}
static int number(io_object_t service, CFStringRef key) {
    CFTypeRef value = property(service, key);
    int result = 0;
    if (value) {
        if (CFGetTypeID(value) == CFNumberGetTypeID()) CFNumberGetValue(value, kCFNumberIntType, &result);
        CFRelease(value);
    }
    return result;
}
static void string_property(io_object_t service, CFStringRef key, char *out, size_t capacity) {
    CFTypeRef value = property(service, key);
    if (value) {
        if (CFGetTypeID(value) == CFStringGetTypeID())
            CFStringGetCString(value, out, capacity, kCFStringEncodingUTF8);
        CFRelease(value);
    }
}
int serial_candidates(SerialCandidate *out, int capacity) {
    io_iterator_t iterator = 0;
    if (!out || capacity <= 0) return 0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOSerialBSDServiceValue), &iterator) != KERN_SUCCESS)
        return 0;
    int count = 0;
    io_object_t service;
    while ((service = IOIteratorNext(iterator))) {
        int vendor = number(service, CFSTR("idVendor"));
        int product = number(service, CFSTR("idProduct"));
        // Official Pico USB CDC identity. Other boards require an explicit allowlist change.
        if (vendor == 0x2e8a && product == 0x000a && count < capacity) {
            SerialCandidate candidate = {0};
            candidate.vendor = vendor; candidate.product = product;
            string_property(service, CFSTR(kIOCalloutDeviceKey), candidate.path, sizeof(candidate.path));
            string_property(service, CFSTR("USB Serial Number"), candidate.serial, sizeof(candidate.serial));
            if (strncmp(candidate.path, "/dev/cu.", 8) == 0) out[count++] = candidate;
        }
        IOObjectRelease(service);
    }
    IOObjectRelease(iterator);
    return count;
}
int serial_open_path(const char *path) {
    int fd = open(path, O_RDWR | O_NOCTTY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return -1;
    struct termios tty;
    if (ioctl(fd, TIOCEXCL) < 0 || tcgetattr(fd, &tty) < 0) goto failure;
    cfmakeraw(&tty);
    cfsetispeed(&tty, B115200); cfsetospeed(&tty, B115200);
    tty.c_cflag &= ~(CSIZE | PARENB | CSTOPB | CRTSCTS);
    tty.c_cflag |= CS8 | CLOCAL | CREAD;
    tty.c_cc[VMIN] = 0; tty.c_cc[VTIME] = 0;
    if (tcsetattr(fd, TCSANOW, &tty) < 0 || tcflush(fd, TCIOFLUSH) < 0) goto failure;
    int bits = TIOCM_DTR | TIOCM_RTS;
    // PTYs and some CDC drivers do not implement modem control.
    (void)ioctl(fd, TIOCMBIS, &bits);
    return fd;
failure:
    close(fd);
    return -1;
}
