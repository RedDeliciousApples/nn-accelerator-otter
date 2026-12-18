// Stage 2.3: DDR -> DMA -> stream_sum -> DMA -> DDR.
// The data must come back unchanged and the FPGA's sum must match ours.
// You write expected_sum() and fpga_sum().
#include "xil_cache.h"
#include "xil_io.h"
#include "xil_printf.h"
#include <stdint.h>

#define DMA_BASE    0x40400000u   // from the Address Editor

// MM2S = memory to stream (send)
#define MM2S_DMACR  0x00   // control: bit 0 = run, bit 2 = reset
#define MM2S_DMASR  0x04   // status:  bit 1 = idle, bits 4-6 = errors
#define MM2S_SA     0x18   // source address in DDR
#define MM2S_LENGTH 0x28   // bytes to send; writing this STARTS the transfer

// S2MM = stream to memory (receive)
#define S2MM_DMACR  0x30
#define S2MM_DMASR  0x34
#define S2MM_DA     0x48   // destination address in DDR
#define S2MM_LENGTH 0x58   // buffer size in bytes; writing this STARTS the channel

#define CR_RUN      0x01u
#define CR_RESET    0x04u
#define SR_IDLE     0x02u
#define SR_ERRORS   0x70u

static void dma_write(uint32_t reg, uint32_t value) { Xil_Out32(DMA_BASE + reg, value); }
static uint32_t dma_read(uint32_t reg) { return Xil_In32(DMA_BASE + reg); }

#define WORDS 1024
static uint32_t src[WORDS] __attribute__((aligned(64)));
static uint32_t dst[WORDS] __attribute__((aligned(64)));

// Waits for a channel to finish. Returns 0 on success, -1 on error or timeout.
static int wait_idle(uint32_t status_reg)
{
    for (int i = 0; i < 1000000; i++) {
        uint32_t s = dma_read(status_reg);
        if (s & SR_ERRORS) break;
        if (s & SR_IDLE) return 0;
    }
    xil_printf("DMA status 0x%02x = 0x%08x\r\n", (unsigned)status_reg,
               (unsigned)dma_read(status_reg));
    return -1;
}

// Copy `bytes` bytes from `from` to `to` through the FPGA.
// Return 0 on success, -1 on failure.
static int dma_loopback(const uint32_t *from, uint32_t *to, uint32_t bytes)
{
    Xil_DCacheFlushRange((UINTPTR)from, bytes);
    dma_write(S2MM_DMACR, CR_RUN);
    dma_write(S2MM_DA, (UINTPTR)to);
    dma_write(S2MM_LENGTH, bytes);

    dma_write(MM2S_DMACR, CR_RUN);
    dma_write(MM2S_SA, (UINTPTR)from);
    dma_write(MM2S_LENGTH, bytes);

    if (wait_idle(S2MM_DMASR) < 0) return -1;
    if (wait_idle(MM2S_DMASR) < 0) return -1;

    Xil_DCacheInvalidateRange((UINTPTR)to, bytes);

    return 0;
}

#define SUM_GPIO 0x41200000u   // AXI GPIO data register, wired to stream_sum's sum

// TODO 1: what should the FPGA's total be for the first `words` words of data?
static uint32_t expected_sum(const uint32_t *data, int words)
{
    (void)data; (void)words;
    uint32_t sum = 0;
    for (int i = 0; i < words; i++) sum += data[i];
    return sum;
}

// TODO 2: read the total from the FPGA (see Xil_In32, as dma_read() uses it).
static uint32_t fpga_sum(void)
{
    return Xil_In32(SUM_GPIO);
}

static int run(int words)
{
    for (int i = 0; i < WORDS; i++) {
        src[i] = 0xA5000000u + i;
        dst[i] = 0xDEADBEEFu;
    }
    Xil_DCacheFlushRange((UINTPTR)dst, sizeof(dst));

    int status = dma_loopback(src, dst, words * 4);

    int errors = 0;
    for (int i = 0; i < words; i++)
        if (dst[i] != src[i]) errors++;

    uint32_t want = expected_sum(src, words), got = fpga_sum();
    int ok = status == 0 && errors == 0 && want == got;
    xil_printf("%s: %d words, %d wrong, sum from FPGA 0x%08x, expected 0x%08x\r\n",
               ok ? "PASS" : "FAIL", words, errors, (unsigned)got, (unsigned)want);
    return ok;
}

int main(void)
{
    xil_printf("\r\nStage 2.3: stream sum\r\n");

    dma_write(MM2S_DMACR, CR_RESET);
    while (dma_read(MM2S_DMACR) & CR_RESET) { }

    run(1024);
    run(1023);   // odd count: the last beat is only half full
    run(2);      // a single beat
    xil_printf("DONE\r\n");
    return 0;
}
