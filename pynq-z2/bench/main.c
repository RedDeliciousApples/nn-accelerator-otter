// Stages 2.4 and 2.5: size sweep and speed of DDR -> FPGA -> DDR.
// Runs on the stage 2.3 bitstream (stream_sum between the DMA channels).
#include "xil_cache.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xparameters.h"
#include <stdint.h>

#define DMA_BASE    0x40400000u
#define SUM_GPIO    0x41200000u
#define MM2S_DMACR  0x00
#define MM2S_DMASR  0x04
#define MM2S_SA     0x18
#define MM2S_LENGTH 0x28
#define S2MM_DMACR  0x30
#define S2MM_DMASR  0x34
#define S2MM_DA     0x48
#define S2MM_LENGTH 0x58

// far above the program, and far apart
#define SRC ((uint32_t *)0x10000000u)
#define DST ((uint32_t *)0x14000000u)
#define MAX_BYTES (32u * 1024 * 1024)

// The Cortex-A9 global timer, which counts at half the CPU clock.
#define GTIMER      0xF8F00200u
#define TICKS_PER_S (XPAR_CPU_CORE_CLOCK_FREQ_HZ / 2)
typedef uint64_t ticks_t;

static ticks_t now_ticks(void)
{
    uint32_t hi, lo;
    do {
        hi = Xil_In32(GTIMER + 4);
        lo = Xil_In32(GTIMER);
    } while (hi != Xil_In32(GTIMER + 4));
    return ((ticks_t)hi << 32) | lo;
}

static void wr(uint32_t reg, uint32_t v) { Xil_Out32(DMA_BASE + reg, v); }
static uint32_t rd(uint32_t reg) { return Xil_In32(DMA_BASE + reg); }

// One round trip with the caches already dealt with. Returns 0 on success.
static int transfer(uint32_t bytes)
{
    ticks_t start, now;
    wr(S2MM_DA, (UINTPTR)DST);
    wr(S2MM_LENGTH, bytes);
    wr(MM2S_SA, (UINTPTR)SRC);
    wr(MM2S_LENGTH, bytes);
    start = now_ticks();
    for (;;) {
        uint32_t tx = rd(MM2S_DMASR), rx = rd(S2MM_DMASR);
        if ((tx | rx) & 0x70u) break;
        if (tx & rx & 0x02u) return 0;
        now = now_ticks();
        if (now - start > TICKS_PER_S) break;
    }
    xil_printf("DMA stuck: MM2S 0x%08x S2MM 0x%08x\r\n",
               (unsigned)rd(MM2S_DMASR), (unsigned)rd(S2MM_DMASR));
    return -1;
}

static uint32_t mb_per_s(uint32_t bytes, uint32_t reps, ticks_t ticks)
{
    return (uint32_t)((uint64_t)bytes * reps * TICKS_PER_S / ticks / 1000000u);
}

int main(void)
{
    int failures = 0;
    xil_printf("\r\nStage 2.4/2.5: size sweep (MB/s each way, 1 MB = 10^6 bytes)\r\n");
    xil_printf("     bytes   dma only   with cache upkeep   data and sum\r\n");

    Xil_Out32(GTIMER + 8, Xil_In32(GTIMER + 8) | 1u);   // start the timer
    ticks_t before = now_ticks();
    if (now_ticks() == before) {
        xil_printf("FAIL: timer is not counting\r\nDONE\r\n");
        return 1;
    }

    for (uint32_t i = 0; i < MAX_BYTES / 4; i++)
        SRC[i] = i * 2654435761u;          // no short repeating pattern
    Xil_DCacheFlush();

    wr(MM2S_DMACR, 0x04);
    while (rd(MM2S_DMACR) & 0x04) { }
    wr(S2MM_DMACR, 0x01);
    wr(MM2S_DMACR, 0x01);

    static const uint32_t sizes[] = {
        4, 8, 12, 64, 100, 512, 4096, 4100, 65536,
        1024 * 1024, 8 * 1024 * 1024, MAX_BYTES};

    for (unsigned s = 0; s < sizeof(sizes) / sizeof(sizes[0]); s++) {
        uint32_t bytes = sizes[s], words = bytes / 4;
        uint32_t reps = bytes < 65536 ? 1000 : bytes < 8 * 1024 * 1024 ? 20 : 3;
        ticks_t t0, t1, dma_only = 0, total = 0;
        int ok = 1;

        // correctness, from a destination that is known to be wrong beforehand
        for (uint32_t i = 0; i <= words; i++) DST[i] = 0xDEADBEEFu;
        Xil_DCacheFlushRange((UINTPTR)DST, bytes + 4);

        for (uint32_t r = 0; r < reps && ok; r++) {
            t0 = now_ticks();
            Xil_DCacheFlushRange((UINTPTR)SRC, bytes);
            Xil_DCacheInvalidateRange((UINTPTR)DST, bytes);
            t1 = now_ticks();
            total += t1 - t0;

            t0 = now_ticks();
            if (transfer(bytes) != 0) ok = 0;
            t1 = now_ticks();
            dma_only += t1 - t0;
            total += t1 - t0;

            t0 = now_ticks();
            Xil_DCacheInvalidateRange((UINTPTR)DST, bytes);
            t1 = now_ticks();
            total += t1 - t0;
        }

        uint32_t want = 0;
        for (uint32_t i = 0; i < words; i++) {
            want += SRC[i];
            if (DST[i] != SRC[i]) ok = 0;
        }
        if (DST[words] != 0xDEADBEEFu) ok = 0;   // must not write past the end
        if (Xil_In32(SUM_GPIO) != want) ok = 0;

        if (!ok) failures++;
        if (ok)
            xil_printf("%10u %10u %19u   %s\r\n", (unsigned)bytes,
                       (unsigned)mb_per_s(bytes, reps, dma_only),
                       (unsigned)mb_per_s(bytes, reps, total), "ok");
        else
            xil_printf("%10u   WRONG\r\n", (unsigned)bytes);
        if (!ok) break;   // the DMA would need a reset to carry on
    }

    xil_printf("%s\r\n", failures ? "FAIL" : "PASS");
    xil_printf("DONE\r\n");
    return 0;
}
