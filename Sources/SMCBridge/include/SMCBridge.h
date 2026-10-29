#ifndef SMC_BRIDGE_H
#define SMC_BRIDGE_H
#include <stdint.h>

// NaN means unavailable. Valid zero RPM is preserved.
typedef struct {
    float rpm, minimum, maximum;
} FanMetrics;
typedef struct {
    int fanCount; // -1 means unavailable
    FanMetrics fans[2];
    float cpuTemp, gpuTemp;
    char cpuKey[5], gpuKey[5];
} MacMetrics;
typedef struct {
    char path[256], serial[256];
    uint16_t vendor, product;
} SerialCandidate;

int smc_init(void);
void smc_close(void);
MacMetrics smc_read_metrics(void);
int serial_candidates(SerialCandidate *out, int capacity);
int serial_open_path(const char *path);
#endif
