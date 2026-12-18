// Step 3: stories15M on the ARM alone. The baseline and the reference output
// for the FPGA work. Greedy decoding from an empty prompt, so runs repeat.
// Builds bare-metal for the Z2, or on a PC with -DHOST.
#include <math.h>
#include <stdint.h>
#include <string.h>
#include "llama_core.h"
#ifdef INT8                              // same weights and matmul in int8
#include "quant.h"
static Quant quant;
#endif

#ifdef HOST
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#define PRINT printf
#define TICKS_PER_S 1000000u
static uint64_t now_ticks(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint64_t)t.tv_sec * 1000000u + t.tv_nsec / 1000;
}
static char *load(const char *path)
{
    FILE *f = fopen(path, "rb");
    if (!f) { perror(path); exit(1); }
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    rewind(f);
    char *p = malloc(n);
    if (!p || fread(p, 1, n, f) != (size_t)n) exit(1);
    fclose(f);
    return p;
}
#else
#include "xil_io.h"
#include "xil_printf.h"
#include "xparameters.h"
#define PRINT xil_printf
// where run.sh puts the files in DDR, and where the working buffers go
#define MODEL_ADDR     0x10000000u
#define TOKENIZER_ADDR 0x14000000u
#define BUFFER_ADDR    0x15000000u
#define GTIMER         0xF8F00200u        // Cortex-A9 global timer
#define TICKS_PER_S    (XPAR_CPU_CORE_CLOCK_FREQ_HZ / 2)
static uint64_t now_ticks(void)
{
    uint32_t hi, lo;
    do {
        hi = Xil_In32(GTIMER + 4);
        lo = Xil_In32(GTIMER);
    } while (hi != Xil_In32(GTIMER + 4));
    return ((uint64_t)hi << 32) | lo;
}
#endif

#define MAX_STEPS 256

static uint64_t t_output, t_layers;      // time inside matmul
#ifdef ENGINE
#include "engine.h"
#endif

void matmul(float *xout, float *x, float *w, int n, int d)
{
    uint64_t t0 = now_ticks();
#if defined(ENGINE)
    matmul_engine(&quant, xout, x, w, n, d);
#elif defined(INT8)
    matmul_int8(&quant, xout, x, w, n, d);
#else
    matmul_plain(xout, x, w, n, d);
#endif
    uint64_t dt = now_ticks() - t0;
    if (d > 10000) t_output += dt;       // the dim x vocabulary projection
    else           t_layers += dt;
}

static float *buffer(size_t floats)
{
#ifdef HOST
    return calloc(floats, sizeof(float));
#else
    static uint32_t next = BUFFER_ADDR;
    float *p = (float *)(uintptr_t)next;
    memset(p, 0, floats * sizeof(float));
    next += (floats * sizeof(float) + 63) & ~63u;
    return p;
#endif
}

static unsigned ms(uint64_t ticks) { return (unsigned)(ticks * 1000 / TICKS_PER_S); }

int main(void)
{
#ifdef HOST
    char *model = load("stories15M.bin");
    char *tok = load("tokenizer.bin");
#else
    char *model = (char *)MODEL_ADDR;
    char *tok = (char *)TOKENIZER_ADDR;
    Xil_Out32(GTIMER + 8, Xil_In32(GTIMER + 8) | 1u);
#endif
    static Transformer t;
    Config *c = &t.config;
    memcpy(c, model, sizeof(Config));
    if (c->dim != 288 || c->vocab_size != 32000) {
        PRINT("FAIL: model not loaded (dim %d, vocab %d)\r\nDONE\r\n", c->dim, c->vocab_size);
        return 1;
    }
    memory_map_weights(&t.weights, c, (float *)(model + sizeof(Config)), 1);

    RunState *s = &t.state;
    int kv = c->n_layers * c->seq_len * (c->dim * c->n_kv_heads / c->n_heads);
    s->x = buffer(c->dim);     s->xb = buffer(c->dim);    s->xb2 = buffer(c->dim);
    s->hb = buffer(c->hidden_dim); s->hb2 = buffer(c->hidden_dim);
    s->q = buffer(c->dim);     s->att = buffer(c->n_heads * c->seq_len);
    s->logits = buffer(c->vocab_size);
    s->key_cache = buffer(kv); s->value_cache = buffer(kv);

#ifdef INT8
    // 15.2 million weights; the model file is 60.8 MB of floats
    size_t floats = (60816028 - sizeof(Config)) / 4;
    quant.base = (float *)(model + sizeof(Config));
    quant.q = (int8_t *)buffer(floats / 4 + 1);
    quant.scale = buffer(floats / 8 + 1);
    quantize_model(&quant, c, &t.weights);
#endif

    // tokenizer.bin: max length, then (score, length, bytes) for every token
    static const char *piece[32000];
    static int piece_len[32000];
    const char *p = tok + 4;
    for (int i = 0; i < c->vocab_size; i++) {
        memcpy(&piece_len[i], p + 4, 4);
        piece[i] = p + 8;
        p += 8 + piece_len[i];
    }

    static int out[MAX_STEPS];
    int token, n;
#ifdef ENGINE
    Xil_DCacheFlush();                   // the int8 weights, once
    engine_init();
    for (verify = 1; verify >= 0; verify--) {   // checked pass, then timed pass
    t_output = t_layers = t_engine = 0;
#endif
    token = 1, n = 0;                    // 1 = start of story
    uint64_t start = now_ticks();
    for (int pos = 0; pos < MAX_STEPS; pos++) {
        float *logits = forward(&t, token, pos);
        int best = 0;
        for (int i = 1; i < c->vocab_size; i++)
            if (logits[i] > logits[best]) best = i;
        if (best == 1) break;            // the model started a new story
        out[n++] = token = best;
    }
    uint64_t total = now_ticks() - start;
#ifdef ENGINE
    if (verify) {
        PRINT("\r\nchecked %u engine results against the ARM: %u wrong\r\n", checked, wrong);
        uint32_t h = 2166136261u;
        for (int i = 0; i < n; i++) h = (h ^ (uint32_t)out[i]) * 16777619u;
        PRINT("checked pass: tokens %d, hash 0x%08x\r\n", n, (unsigned)h);
        continue;
    }
    PRINT("engine and DMA        %u ms (included in matmul below)\r\n", ms(t_engine));
#endif

    PRINT("\r\n");
    for (int i = 0; i < n; i++) {        // newlines are stored as byte token <0x0A>
        if (piece_len[out[i]] == 6 && memcmp(piece[out[i]], "<0x0A>", 6) == 0) PRINT("\r\n");
        else PRINT("%.*s", piece_len[out[i]], piece[out[i]]);
    }
    uint32_t hash = 2166136261u;
    for (int i = 0; i < n; i++) hash = (hash ^ (uint32_t)out[i]) * 16777619u;

    unsigned milli_tps = (unsigned)((uint64_t)n * 1000 * TICKS_PER_S / total);
    PRINT("\r\n\r\ntokens %d, hash 0x%08x\r\n", n, (unsigned)hash);
    PRINT("total %u ms = %u.%03u tokens/s\r\n", ms(total), milli_tps / 1000, milli_tps % 1000);
    PRINT("  matmul, layers      %u ms\r\n", ms(t_layers));
    PRINT("  matmul, output      %u ms\r\n", ms(t_output));
    PRINT("  everything else     %u ms\r\n", ms(total - t_layers - t_output));
#ifdef ENGINE
    }
#endif
    PRINT("DONE\r\n");
    return 0;
}
