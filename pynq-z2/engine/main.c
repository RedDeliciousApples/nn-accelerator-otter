// Step 4d: the engine on the board, checked against the ARM number for number.
// Vector and matrix are random int8; the sizes go from tiny to the model's largest.
#include "xil_cache.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xparameters.h"
#include <stdint.h>

#define DMA_BASE    0x40400000u
#define GPIO_BASE   0x41200000u
#define ROW_BEATS   0x0            // GPIO channel 1
#define ROWS        0x8            // GPIO channel 2
#define MM2S_DMACR  0x00
#define MM2S_DMASR  0x04
#define MM2S_SA     0x18
#define MM2S_LENGTH 0x28
#define S2MM_DMACR  0x30
#define S2MM_DMASR  0x34
#define S2MM_DA     0x48
#define S2MM_LENGTH 0x58

#define VEC    ((int8_t *)0x10000000u)
#define MATRIX ((int8_t *)0x11000000u)
#define RESULT ((int32_t *)0x13000000u)
#define EXPECT ((int32_t *)0x14000000u)

#define GTIMER      0xF8F00200u
#define TICKS_PER_S (XPAR_CPU_CORE_CLOCK_FREQ_HZ / 2)

static uint64_t now(void)
{
    uint32_t hi, lo;
    do {
        hi = Xil_In32(GTIMER + 4);
        lo = Xil_In32(GTIMER);
    } while (hi != Xil_In32(GTIMER + 4));
    return ((uint64_t)hi << 32) | lo;
}

static void wr(uint32_t reg, uint32_t v) { Xil_Out32(DMA_BASE + reg, v); }
static uint32_t rd(uint32_t reg) { return Xil_In32(DMA_BASE + reg); }

static int wait_idle(uint32_t reg)
{
    uint64_t start = now();
    while (now() - start < TICKS_PER_S) {
        uint32_t s = rd(reg);
        if (s & 0x70u) break;
        if (s & 0x02u) return 0;
    }
    xil_printf("DMA stuck: MM2S 0x%08x S2MM 0x%08x\r\n",
               (unsigned)rd(MM2S_DMASR), (unsigned)rd(S2MM_DMASR));
    return -1;
}

// One job on the engine. The matrix must already be flushed to DDR.
static int engine(int row_beats, int rows)
{
    Xil_Out32(GPIO_BASE + ROW_BEATS, row_beats);
    Xil_Out32(GPIO_BASE + ROWS, rows);
    Xil_DCacheFlushRange((UINTPTR)VEC, row_beats * 8);

    wr(S2MM_DA, (UINTPTR)RESULT);
    wr(S2MM_LENGTH, rows * 4);
    wr(MM2S_SA, (UINTPTR)VEC);
    wr(MM2S_LENGTH, row_beats * 8);
    if (wait_idle(MM2S_DMASR)) return -1;
    wr(MM2S_SA, (UINTPTR)MATRIX);
    wr(MM2S_LENGTH, (uint32_t)rows * row_beats * 8);
    if (wait_idle(MM2S_DMASR) || wait_idle(S2MM_DMASR)) return -1;

    Xil_DCacheInvalidateRange((UINTPTR)RESULT, rows * 4);
    return 0;
}

static void arm(int row_beats, int rows)
{
    int n = row_beats * 8;
    for (int r = 0; r < rows; r++) {
        const int8_t *row = MATRIX + (uint32_t)r * n;
        int32_t sum = 0;
        for (int j = 0; j < n; j++)
            sum += row[j] * VEC[j];
        EXPECT[r] = sum;
    }
}

static uint32_t seed = 1;
static int8_t random_int8(void)
{
    seed = seed * 1664525u + 1013904223u;
    return (int8_t)((int)((seed >> 16) % 255) - 127);
}

int main(void)
{
    static const int jobs[][2] = {   // row_beats, rows
        {1, 2}, {4, 6}, {36, 8}, {96, 4}, {36, 288}, {36, 288},
        {36, 768}, {96, 288}, {36, 32000}};
    int failures = 0;

    xil_printf("\r\nStep 4d: engine against ARM\r\n");
    xil_printf("row_beats   rows   wrong   engine us     ARM us\r\n");
    Xil_Out32(GTIMER + 8, Xil_In32(GTIMER + 8) | 1u);
    wr(MM2S_DMACR, 0x04);
    while (rd(MM2S_DMACR) & 0x04) { }
    wr(S2MM_DMACR, 0x01);
    wr(MM2S_DMACR, 0x01);

    for (unsigned t = 0; t < sizeof(jobs) / sizeof(jobs[0]); t++) {
        int beats = jobs[t][0], rows = jobs[t][1];
        uint32_t bytes = (uint32_t)rows * beats * 8;
        for (int i = 0; i < beats * 8; i++) VEC[i] = random_int8();
        for (uint32_t i = 0; i < bytes; i++) MATRIX[i] = random_int8();
        for (int i = 0; i <= rows; i++) RESULT[i] = 0x5EADBEEF;
        Xil_DCacheFlushRange((UINTPTR)MATRIX, bytes);
        Xil_DCacheFlushRange((UINTPTR)RESULT, (rows + 1) * 4);

        uint64_t t0 = now();
        int status = engine(beats, rows);
        uint64_t t1 = now();
        arm(beats, rows);
        uint64_t t2 = now();

        int wrong = 0;
        for (int r = 0; r < rows; r++)
            if (RESULT[r] != EXPECT[r]) {
                if (wrong < 3)
                    xil_printf("  row %d: engine %d, ARM %d\r\n", r, (int)RESULT[r], (int)EXPECT[r]);
                wrong++;
            }
        if (RESULT[rows] != 0x5EADBEEF) wrong++;      // wrote past the end

        xil_printf("%9d %6d %7d %11u %10u\r\n", beats, rows, wrong,
                   (unsigned)((t1 - t0) * 1000000u / TICKS_PER_S),
                   (unsigned)((t2 - t1) * 1000000u / TICKS_PER_S));
        if (status || wrong) { failures++; break; }   // engine or DMA may be out of step
    }
    xil_printf("%s\r\nDONE\r\n", failures ? "FAIL" : "PASS");
    return 0;
}
