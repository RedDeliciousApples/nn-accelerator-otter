// Stage 2.1: the ARM says hello and checks the DDR it will later share with the FPGA.
#include "xil_cache.h"
#include "xil_printf.h"
#include <stdint.h>

#define TEST_BASE 0x01000000u   // above the program
#define TEST_END  0x20000000u   // end of 512 MB

// writes a pattern over the range, pushes it out to DDR, reads it back
static uint32_t check(uint32_t invert)
{
    volatile uint32_t *p;
    uint32_t errors = 0;

    for (p = (uint32_t *)TEST_BASE; p < (uint32_t *)TEST_END; p++)
        *p = (uint32_t)(uintptr_t)p ^ invert;
    Xil_DCacheFlush();   // flush and invalidate, so the reads come from DDR
    for (p = (uint32_t *)TEST_BASE; p < (uint32_t *)TEST_END; p++)
        if (*p != ((uint32_t)(uintptr_t)p ^ invert))
            errors++;
    return errors;
}

int main(void)
{
    xil_printf("\r\nHello from the PYNQ-Z2 ARM\r\n");
    xil_printf("Testing DDR from 0x%08x to 0x%08x\r\n", TEST_BASE, TEST_END);
    xil_printf("pattern 1: %d errors\r\n", (int)check(0));
    xil_printf("pattern 2: %d errors\r\n", (int)check(0xFFFFFFFFu));
    xil_printf("DONE\r\n");
    return 0;
}
