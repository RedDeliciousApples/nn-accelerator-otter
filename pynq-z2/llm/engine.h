// matmul on the FPGA engine (pynq-z2/engine). Bare-metal only.
// Weights are int8 in DDR and already flushed; the vector is quantized here and
// the scales are applied to the int32 results here, as in matmul_int8.
#include "xil_cache.h"

#define DMA_BASE    0x40400000u
#define GPIO_BASE   0x41200000u
#define MM2S_DMACR  0x00
#define MM2S_DMASR  0x04
#define MM2S_SA     0x18
#define MM2S_LENGTH 0x28
#define S2MM_DMACR  0x30
#define S2MM_DMASR  0x34
#define S2MM_DA     0x48
#define S2MM_LENGTH 0x58
#define MAX_ROWS    32000

static int8_t  engine_x[MAX_COLS]    __attribute__((aligned(64)));
static int32_t engine_out[MAX_ROWS]  __attribute__((aligned(64)));
static int32_t check_out[MAX_ROWS];
static int verify;                        // 1 = also do the integer math on the ARM
static unsigned wrong, checked;
static uint64_t t_engine;                 // time the FPGA path was busy

static void dma_wr(uint32_t reg, uint32_t v) { Xil_Out32(DMA_BASE + reg, v); }

static void dma_wait(uint32_t reg)
{
    uint64_t start = now_ticks();
    for (;;) {
        uint32_t s = Xil_In32(DMA_BASE + reg);
        if (s & 0x70u) break;
        if (s & 0x02u) return;
        if (now_ticks() - start > TICKS_PER_S) break;
    }
    PRINT("FAIL: DMA stuck, MM2S 0x%08x S2MM 0x%08x\r\nDONE\r\n",
          (unsigned)Xil_In32(DMA_BASE + MM2S_DMASR), (unsigned)Xil_In32(DMA_BASE + S2MM_DMASR));
    for (;;) { }
}

static void engine_init(void)
{
    dma_wr(MM2S_DMACR, 0x04);
    while (Xil_In32(DMA_BASE + MM2S_DMACR) & 0x04) { }
    dma_wr(S2MM_DMACR, 0x01);
    dma_wr(MM2S_DMACR, 0x01);
}

static void matmul_engine(const Quant *qz, float *xout, const float *x,
                          const float *w, int n, int d)
{
    float max = 0.0f;
    for (int j = 0; j < n; j++)
        if (fabsf(x[j]) > max) max = fabsf(x[j]);
    float x_scale = max > 0.0f ? max / 127.0f : 1.0f;
    for (int j = 0; j < n; j++)
        engine_x[j] = (int8_t)lrintf(x[j] / x_scale);

    size_t at = (size_t)(w - qz->base);
    uint64_t t0 = now_ticks();
    Xil_Out32(GPIO_BASE + 0x0, n / 8);
    Xil_Out32(GPIO_BASE + 0x8, d);
    Xil_DCacheFlushRange((UINTPTR)engine_x, n);
    Xil_DCacheInvalidateRange((UINTPTR)engine_out, d * 4);
    dma_wr(S2MM_DA, (UINTPTR)engine_out);
    dma_wr(S2MM_LENGTH, d * 4);
    dma_wr(MM2S_SA, (UINTPTR)engine_x);
    dma_wr(MM2S_LENGTH, n);
    dma_wait(MM2S_DMASR);
    dma_wr(MM2S_SA, (UINTPTR)(qz->q + at));
    dma_wr(MM2S_LENGTH, (uint32_t)n * d);
    dma_wait(MM2S_DMASR);
    dma_wait(S2MM_DMASR);
    Xil_DCacheInvalidateRange((UINTPTR)engine_out, d * 4);
    t_engine += now_ticks() - t0;

    if (verify) {
        for (int i = 0; i < d; i++) {
            const int8_t *row = qz->q + at + (size_t)i * n;
            int32_t sum = 0;
            for (int j = 0; j < n; j++)
                sum += row[j] * engine_x[j];
            check_out[i] = sum;
            wrong += sum != engine_out[i];
        }
        checked += d;
    }

    for (int i = 0; i < d; i++, at += n)
        xout[i] = (float)engine_out[i] * (x_scale * qz->scale[at / 8]);
}
