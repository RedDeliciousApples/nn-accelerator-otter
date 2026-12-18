// int8 version of the weights and of matmul, as the FPGA engine will do it.
// Each weight row has its own scale; the input vector gets one scale per call.
// The engine's share is the integer dot products. Scaling stays on the ARM.
#include <math.h>
#include <stdint.h>

#define MAX_COLS 768

typedef struct {
    const float *base;    // start of the float weights
    int8_t *q;            // int8 weights, same element order as the floats
    float *scale;         // one per row, at (element offset of the row) / 8
} Quant;

// Converts one rows x cols matrix.
static void quantize_matrix(Quant *qz, const float *w, int rows, int cols)
{
    for (int i = 0; i < rows; i++) {
        size_t at = (size_t)(w - qz->base) + (size_t)i * cols;
        float max = 0.0f;
        for (int j = 0; j < cols; j++)
            if (fabsf(qz->base[at + j]) > max) max = fabsf(qz->base[at + j]);
        float scale = max > 0.0f ? max / 127.0f : 1.0f;
        for (int j = 0; j < cols; j++)
            qz->q[at + j] = (int8_t)lrintf(qz->base[at + j] / scale);
        qz->scale[at / 8] = scale;
    }
}

// Converts every matrix, then rounds the float embedding table the same way,
// because forward() reads token rows from it directly.
static void quantize_model(Quant *qz, const Config *c, TransformerWeights *w)
{
    int dim = c->dim, hid = c->hidden_dim, kv = dim * c->n_kv_heads / c->n_heads;
    int n = c->n_layers;
    quantize_matrix(qz, w->token_embedding_table, c->vocab_size, dim);
    quantize_matrix(qz, w->wq, n * dim, dim);
    quantize_matrix(qz, w->wk, n * kv, dim);
    quantize_matrix(qz, w->wv, n * kv, dim);
    quantize_matrix(qz, w->wo, n * dim, dim);
    quantize_matrix(qz, w->w1, n * hid, dim);
    quantize_matrix(qz, w->w2, n * dim, hid);
    quantize_matrix(qz, w->w3, n * hid, dim);
    for (int i = 0; i < c->vocab_size; i++) {
        float *row = w->token_embedding_table + (size_t)i * dim;
        size_t at = (size_t)(row - qz->base);
        for (int j = 0; j < dim; j++)
            row[j] = qz->q[at + j] * qz->scale[at / 8];
    }
}

static void matmul_int8(const Quant *qz, float *xout, const float *x,
                        const float *w, int n, int d)
{
    int8_t qx[MAX_COLS];
    float max = 0.0f;
    for (int j = 0; j < n; j++)
        if (fabsf(x[j]) > max) max = fabsf(x[j]);
    float x_scale = max > 0.0f ? max / 127.0f : 1.0f;
    for (int j = 0; j < n; j++)
        qx[j] = (int8_t)lrintf(x[j] / x_scale);

    size_t at = (size_t)(w - qz->base);
    for (int i = 0; i < d; i++, at += n) {
        const int8_t *row = qz->q + at;
        int32_t sum = 0;                          // at most 768 * 127 * 127
        for (int j = 0; j < n; j++)
            sum += row[j] * qx[j];
        xout[i] = (float)sum * (x_scale * qz->scale[at / 8]);
    }
}
