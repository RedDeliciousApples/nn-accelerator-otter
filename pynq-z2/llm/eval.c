// PC only: how much does int8 change the model? Makes stories with the float
// model, then has both versions predict every next token of the same text.
//   gcc -O3 -ffast-math eval.c -o eval -lm && (cd <models> && eval)
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "llama_core.h"
#include "quant.h"

#define STORIES 20

static Quant quant;
static int use_int8;

void matmul(float *xout, float *x, float *w, int n, int d)
{
    if (use_int8) matmul_int8(&quant, xout, x, w, n, d);
    else          matmul_plain(xout, x, w, n, d);
}

static char *load(const char *path, long *size)
{
    FILE *f = fopen(path, "rb");
    if (!f) { perror(path); exit(1); }
    fseek(f, 0, SEEK_END);
    *size = ftell(f);
    rewind(f);
    char *p = malloc(*size);
    if (!p || fread(p, 1, *size, f) != (size_t)*size) exit(1);
    fclose(f);
    return p;
}

static void build(Transformer *t, char *model)
{
    Config *c = &t->config;
    memcpy(c, model, sizeof(Config));
    memory_map_weights(&t->weights, c, (float *)(model + sizeof(Config)), 1);
    RunState *s = &t->state;
    int kv = c->n_layers * c->seq_len * (c->dim * c->n_kv_heads / c->n_heads);
    float **small[] = {&s->x, &s->xb, &s->xb2, &s->q};
    for (int i = 0; i < 4; i++) *small[i] = calloc(c->dim, 4);
    s->hb = calloc(c->hidden_dim, 4);
    s->hb2 = calloc(c->hidden_dim, 4);
    s->att = calloc(c->n_heads * c->seq_len, 4);
    s->logits = calloc(c->vocab_size, 4);
    s->key_cache = calloc(kv, 4);
    s->value_cache = calloc(kv, 4);
}

// log-probability of `target`, and the most likely token
static double score(const float *logits, int vocab, int target, int *best)
{
    float max = logits[0];
    *best = 0;
    for (int i = 1; i < vocab; i++)
        if (logits[i] > max) { max = logits[i]; *best = i; }
    double sum = 0;
    for (int i = 0; i < vocab; i++) sum += exp(logits[i] - max);
    return logits[target] - max - log(sum);
}

int main(void)
{
    long size;
    static Transformer f, q;
    char *fm = load("stories15M.bin", &size), *qm = load("stories15M.bin", &size);
    build(&f, fm);
    build(&q, qm);
    size_t floats = (size - sizeof(Config)) / 4;
    quant.base = (float *)(qm + sizeof(Config));
    quant.q = malloc(floats);
    quant.scale = malloc((floats / 8 + 1) * 4);
    quantize_model(&quant, &q.config, &q.weights);

    int vocab = f.config.vocab_size, total = 0, agree = 0;
    double loss_f = 0, loss_q = 0;
    srand(1);
    for (int story = 0; story < STORIES; story++) {
        int token = 1;
        for (int pos = 0; pos < f.config.seq_len - 1; pos++) {
            use_int8 = 0;
            float *lf = forward(&f, token, pos);
            // next token: sampled from the float model, temperature 0.8
            float max = lf[0];
            for (int i = 1; i < vocab; i++) if (lf[i] > max) max = lf[i];
            double sum = 0, r;
            for (int i = 0; i < vocab; i++) sum += exp((lf[i] - max) / 0.8);
            r = (double)rand() / RAND_MAX * sum;
            int next = 0;
            while (next < vocab - 1 && (r -= exp((lf[next] - max) / 0.8)) > 0) next++;
            if (next == 1) break;

            int best_f, best_q;
            loss_f -= score(lf, vocab, next, &best_f);
            use_int8 = 1;
            loss_q -= score(forward(&q, token, pos), vocab, next, &best_q);
            agree += best_f == best_q;
            total++;
            token = next;
        }
    }
    printf("%d tokens over %d stories\n", total, STORIES);
    printf("same top token as float: %.1f%%\n", 100.0 * agree / total);
    printf("perplexity: float %.3f, int8 %.3f (lower is better)\n",
           exp(loss_f / total), exp(loss_q / total));
    return 0;
}
