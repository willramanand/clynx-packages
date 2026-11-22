/* H.1 D1: shared shader-blob loader for the GPU tests. Reads tests/gpu/shaders/out/<file> (located from this
   header's own __FILE__, as golden_pam.h: cl and gcc pass absolute source paths in the gate) for blob table row
   `index` of gpu_shaders.h in the requested container, and accepts it only when its SHA-256 equals the row's
   generated hash: a stale or hand-edited blob is a load failure, never a passing test. Host C11 + stdio only.
   Include after gpu_common.h (stdio / stdlib / string). */
#ifndef RHIFT_GPU_BLOB_H
#define RHIFT_GPU_BLOB_H

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "../../gpu/shaders/out/gpu_shaders.h"

#define GPU_BLOB_MAX_BYTES (1u << 20)
#define GPU_BLOB_PATH_BYTES 1024u

typedef struct Blob {
    uint8_t *bytes;
    size_t size;
} Blob;

/* SHA-256 (FIPS 180-4), one-shot. */
static inline uint32_t gpu_sha256_rotr(uint32_t x, unsigned n) { return (x >> n) | (x << (32u - n)); }

static inline void gpu_sha256_block(uint32_t h[8], const uint8_t *p)
{
    static const uint32_t k[64] = {
        0x428a2f98u, 0x71374491u, 0xb5c0fbcfu, 0xe9b5dba5u, 0x3956c25bu, 0x59f111f1u, 0x923f82a4u, 0xab1c5ed5u,
        0xd807aa98u, 0x12835b01u, 0x243185beu, 0x550c7dc3u, 0x72be5d74u, 0x80deb1feu, 0x9bdc06a7u, 0xc19bf174u,
        0xe49b69c1u, 0xefbe4786u, 0x0fc19dc6u, 0x240ca1ccu, 0x2de92c6fu, 0x4a7484aau, 0x5cb0a9dcu, 0x76f988dau,
        0x983e5152u, 0xa831c66du, 0xb00327c8u, 0xbf597fc7u, 0xc6e00bf3u, 0xd5a79147u, 0x06ca6351u, 0x14292967u,
        0x27b70a85u, 0x2e1b2138u, 0x4d2c6dfcu, 0x53380d13u, 0x650a7354u, 0x766a0abbu, 0x81c2c92eu, 0x92722c85u,
        0xa2bfe8a1u, 0xa81a664bu, 0xc24b8b70u, 0xc76c51a3u, 0xd192e819u, 0xd6990624u, 0xf40e3585u, 0x106aa070u,
        0x19a4c116u, 0x1e376c08u, 0x2748774cu, 0x34b0bcb5u, 0x391c0cb3u, 0x4ed8aa4au, 0x5b9cca4fu, 0x682e6ff3u,
        0x748f82eeu, 0x78a5636fu, 0x84c87814u, 0x8cc70208u, 0x90befffau, 0xa4506cebu, 0xbef9a3f7u, 0xc67178f2u,
    };
    uint32_t w[64];
    for (unsigned i = 0; i < 16; i++)
        w[i] = (uint32_t)p[4 * i] << 24 | (uint32_t)p[4 * i + 1] << 16 | (uint32_t)p[4 * i + 2] << 8 | p[4 * i + 3];
    for (unsigned i = 16; i < 64; i++) {
        uint32_t s0 = gpu_sha256_rotr(w[i - 15], 7) ^ gpu_sha256_rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
        uint32_t s1 = gpu_sha256_rotr(w[i - 2], 17) ^ gpu_sha256_rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
        w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }
    uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (unsigned i = 0; i < 64; i++) {
        uint32_t t1 = hh + (gpu_sha256_rotr(e, 6) ^ gpu_sha256_rotr(e, 11) ^ gpu_sha256_rotr(e, 25)) +
                      ((e & f) ^ (~e & g)) + k[i] + w[i];
        uint32_t t2 = (gpu_sha256_rotr(a, 2) ^ gpu_sha256_rotr(a, 13) ^ gpu_sha256_rotr(a, 22)) +
                      ((a & b) ^ (a & c) ^ (b & c));
        hh = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2;
    }
    h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += hh;
}

/* hex = 64 lowercase hex digits + NUL. */
static inline void gpu_sha256_hex(const uint8_t *data, size_t n, char hex[65])
{
    uint32_t h[8] = { 0x6a09e667u, 0xbb67ae85u, 0x3c6ef372u, 0xa54ff53au,
                      0x510e527fu, 0x9b05688cu, 0x1f83d9abu, 0x5be0cd19u };
    size_t done = 0;
    for (; n - done >= 64; done += 64) gpu_sha256_block(h, data + done);
    uint8_t tail[128];
    size_t rest = n - done;
    memset(tail, 0, sizeof tail);
    if (rest) memcpy(tail, data + done, rest);
    tail[rest] = 0x80;
    size_t total = rest + 9 <= 64 ? 64 : 128;
    uint64_t bits = (uint64_t)n * 8u;
    for (unsigned i = 0; i < 8; i++) tail[total - 1 - i] = (uint8_t)(bits >> (8 * i));
    gpu_sha256_block(h, tail);
    if (total == 128) gpu_sha256_block(h, tail + 64);
    static const char digits[] = "0123456789abcdef";
    for (unsigned i = 0; i < 32; i++) {
        uint8_t byte = (uint8_t)(h[i / 4] >> (24 - 8 * (i % 4)));
        hex[2 * i] = digits[byte >> 4];
        hex[2 * i + 1] = digits[byte & 15u];
    }
    hex[64] = 0;
}

/* 1 = data hashes to want_hex (64 lowercase hex). An empty / missing / malformed expected hash never matches. */
static inline int gpu_blob_verify(const uint8_t *data, size_t n, const char *want_hex)
{
    if (!want_hex || strlen(want_hex) != 64) return 0;
    char got[65];
    gpu_sha256_hex(data, n, got);
    return memcmp(got, want_hex, 64) == 0;
}

/* Blob table row `index` (GPU_SHADERS_BLOB_*), SPIR-V when spirv != 0 else DXIL. 1 = loaded + hash verified. */
static inline int load_blob(uint32_t index, int spirv, Blob *out)
{
    out->bytes = NULL;
    out->size = 0;
    if (index >= GPU_SHADERS_BLOB_COUNT) return 0;
    const char *name = spirv ? gpu_shaders_blobs[index].spirv : gpu_shaders_blobs[index].dxil;
    const char *want = spirv ? gpu_shaders_blobs[index].spirv_sha256 : gpu_shaders_blobs[index].dxil_sha256;
    if (!name || !*name) {
        fprintf(stderr, "gpu_blob: blob %u has no %s output\n", index, spirv ? "SPIR-V" : "DXIL");
        return 0;
    }
    char path[GPU_BLOB_PATH_BYTES];
    const char *file = __FILE__;
    size_t dir = 0;
    for (size_t i = 0; file[i]; i++)
        if (file[i] == '/' || file[i] == '\\') dir = i + 1;
    const char *rel = "../../gpu/shaders/out/";
    if (dir + strlen(rel) + strlen(name) + 1 > sizeof path) return 0;
    memcpy(path, file, dir);
    memcpy(path + dir, rel, strlen(rel));
    memcpy(path + dir + strlen(rel), name, strlen(name) + 1);
    FILE *f = NULL;
#ifdef _WIN32
    if (fopen_s(&f, path, "rb")) f = NULL;
#else
    f = fopen(path, "rb");
#endif
    if (!f) {
        fprintf(stderr, "gpu_blob: cannot open %s\n", path);
        return 0;
    }
    uint8_t *buf = (uint8_t *)malloc(GPU_BLOB_MAX_BYTES);
    size_t n = buf ? fread(buf, 1, GPU_BLOB_MAX_BYTES, f) : 0;
    fclose(f);
    if (!buf || !n || n == GPU_BLOB_MAX_BYTES) {
        fprintf(stderr, "gpu_blob: %s empty, unreadable or over %u bytes\n", path, GPU_BLOB_MAX_BYTES);
        free(buf);
        return 0;
    }
    if (!gpu_blob_verify(buf, n, want)) {
        char got[65];
        gpu_sha256_hex(buf, n, got);
        fprintf(stderr, "gpu_blob: FAIL %s sha256 %s != gpu_shaders.h %s (stale or edited blob: rebuild with "
                        "rhift-shaders compile)\n", path, got, want ? want : "(none)");
        free(buf);
        return 0;
    }
    out->bytes = buf;
    out->size = n;
    return 1;
}

#endif /* RHIFT_GPU_BLOB_H */
