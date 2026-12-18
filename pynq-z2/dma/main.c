// Stage 2.2: DDR -> DMA -> FIFO -> DMA -> DDR, then compare.
// You write dma_loopback(); everything else is done.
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
    // TODO 1: the source data may still be only in the ARM's cache.
    //         Push it out to DDR:  Xil_DCacheFlushRange((UINTPTR)address, length);
    Xil_DCacheFlushRange((UINTPTR)from, bytes);
    // TODO 2: start the receive channel (S2MM): set CR_RUN in its control
    //         register, then write the destination address, then the length.
    //         Why receive before send?
    dma_write(S2MM_DMACR, CR_RUN);
    dma_write(S2MM_DA, (UINTPTR)to);
    dma_write(S2MM_LENGTH, bytes);

    // TODO 3: start the send channel (MM2S) the same way.
    dma_write(MM2S_DMACR, CR_RUN);
    dma_write(MM2S_SA, (UINTPTR)from);
    dma_write(MM2S_LENGTH, bytes);

    // TODO 4: wait for both channels with wait_idle(); return -1 if either fails.
    if (wait_idle(S2MM_DMASR) < 0) return -1;
    if (wait_idle(MM2S_DMASR) < 0) return -1;

    // TODO 5: the ARM may hold stale cached copies of the destination.
    //         Discard them:  Xil_DCacheInvalidateRange((UINTPTR)address, length);
    Xil_DCacheInvalidateRange((UINTPTR)to, bytes);

    (void)from; (void)to; (void)bytes;
    return 0;   // as written, nothing moves, so the check below fails
}

int main(void)
{
    xil_printf("\r\nStage 2.2: DMA loopback, %d bytes\r\n", (int)sizeof(src));

    for (int i = 0; i < WORDS; i++) {
        src[i] = 0xA5000000u + i;
        dst[i] = 0xDEADBEEFu;          // so "nothing arrived" is obvious
    }
    Xil_DCacheFlushRange((UINTPTR)dst, sizeof(dst));

    dma_write(MM2S_DMACR, CR_RESET);   // resets both channels
    while (dma_read(MM2S_DMACR) & CR_RESET) { }

    int status = dma_loopback(src, dst, sizeof(src));

    int errors = 0;
    for (int i = 0; i < WORDS; i++)
        if (dst[i] != src[i]) {
            if (errors < 4)
                xil_printf("word %d: sent 0x%08x, got 0x%08x\r\n", i,
                           (unsigned)src[i], (unsigned)dst[i]);
            errors++;
        }

    xil_printf("%s: %d of %d words wrong\r\n",
               (status == 0 && errors == 0) ? "PASS" : "FAIL", errors, WORDS);
    xil_printf("DONE\r\n");
    return 0;
}
