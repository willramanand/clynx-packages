/* M1 1.11 golden framework: RGBA8 reference images as binary PAM (P7, TUPLTYPE RGB_ALPHA, MAXVAL 255), strict read /
   write, per-channel tolerance compare, diff image. Host C11 + stdio only (no third-party libs). Include after
   gpu_common.h (copy_str, platform headers).
   Files: one golden per scene, named by scene, never by backend: tests/gpu/golden/<scene>.pam is the target for
   D3D12 WARP + hw and Vulkan lavapipe + hw alike. Outputs (record / actual / diff) go under build/golden/<config>/
   only; nothing here ever writes into tests/. Paths are located from this header's own __FILE__ (cl and gcc pass the
   absolute source path in the gate). */
#ifndef RHIFT_GOLDEN_PAM_H
#define RHIFT_GOLDEN_PAM_H

#ifndef _WIN32
#include <sys/stat.h>
#include <sys/types.h>
#endif

#define GOLDEN_MAX_DIM 1024u
#define GOLDEN_PATH_BYTES 1024u
#define GOLDEN_HEADER_BYTES 128u

/* Exact header for w x h (one canonical spelling: the reader accepts only what the writer emits). Returns its
   length, 0 on overflow. */
static inline size_t golden_header(char *buf, size_t cap, uint32_t w, uint32_t h)
{
    int n = snprintf(buf, cap, "P7\nWIDTH %u\nHEIGHT %u\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n", w, h);
    return n > 0 && (size_t)n < cap ? (size_t)n : 0;
}

static inline FILE *golden_fopen(const char *path, const char *mode)
{
    FILE *f = NULL;
#ifdef _WIN32
    if (fopen_s(&f, path, mode)) f = NULL;
#else
    f = fopen(path, mode);
#endif
    return f;
}

/* 1 = written. */
static inline int golden_pam_write(const char *path, uint32_t w, uint32_t h, const uint8_t *rgba)
{
    char hdr[GOLDEN_HEADER_BYTES];
    size_t hn = golden_header(hdr, sizeof hdr, w, h);
    if (!hn || !w || !h || w > GOLDEN_MAX_DIM || h > GOLDEN_MAX_DIM) return 0;
    FILE *f = golden_fopen(path, "wb");
    if (!f) return 0;
    size_t px = (size_t)w * h * 4;
    int ok = fwrite(hdr, 1, hn, f) == hn && fwrite(rgba, 1, px, f) == px;
    ok &= fclose(f) == 0;
    return ok;
}

/* Strict: header must be the canonical one for exactly w x h and the file exactly header + w * h * 4 bytes.
   1 = read, 0 = missing (*missing = 1) or malformed (*missing = 0). */
static inline int golden_pam_read(const char *path, uint32_t w, uint32_t h, uint8_t *rgba, int *missing)
{
    *missing = 0;
    char want[GOLDEN_HEADER_BYTES], got[GOLDEN_HEADER_BYTES];
    size_t hn = golden_header(want, sizeof want, w, h);
    if (!hn || !w || !h || w > GOLDEN_MAX_DIM || h > GOLDEN_MAX_DIM) return 0;
    FILE *f = golden_fopen(path, "rb");
    if (!f) {
        *missing = 1;
        return 0;
    }
    size_t px = (size_t)w * h * 4;
    uint8_t extra;
    int ok = fread(got, 1, hn, f) == hn && !memcmp(got, want, hn) && fread(rgba, 1, px, f) == px &&
             fread(&extra, 1, 1, f) == 0;
    fclose(f);
    return ok;
}

typedef struct GoldenDiff {
    uint32_t count;      /* pixels with any channel delta > tolerance */
    uint32_t nonzero;    /* pixels with any channel delta > 0 */
    uint32_t max_delta;  /* largest channel delta over the image */
    uint32_t first_x, first_y; /* first pixel over tolerance (row-major) */
} GoldenDiff;

static inline GoldenDiff golden_compare(const uint8_t *want, const uint8_t *got, uint32_t w, uint32_t h,
                                        uint32_t tol)
{
    GoldenDiff d;
    memset(&d, 0, sizeof d);
    for (uint32_t y = 0; y < h; y++) {
        for (uint32_t x = 0; x < w; x++) {
            const uint8_t *a = want + ((size_t)y * w + x) * 4, *b = got + ((size_t)y * w + x) * 4;
            uint32_t m = 0;
            for (int c = 0; c < 4; c++) {
                uint32_t dc = a[c] > b[c] ? (uint32_t)(a[c] - b[c]) : (uint32_t)(b[c] - a[c]);
                if (dc > m) m = dc;
            }
            if (m > d.max_delta) d.max_delta = m;
            if (m) d.nonzero++;
            if (m > tol) {
                if (!d.count) { d.first_x = x; d.first_y = y; }
                d.count++;
            }
        }
    }
    return d;
}

/* Diff image: over tolerance = opaque magenta, within tolerance but not equal = opaque yellow, equal = the actual
   pixel's grey level / 4 (context, dim). */
static inline void golden_diff_image(const uint8_t *want, const uint8_t *got, uint32_t w, uint32_t h, uint32_t tol,
                                     uint8_t *out)
{
    for (size_t i = 0; i < (size_t)w * h; i++) {
        const uint8_t *a = want + i * 4, *b = got + i * 4;
        uint32_t m = 0;
        for (int c = 0; c < 4; c++) {
            uint32_t dc = a[c] > b[c] ? (uint32_t)(a[c] - b[c]) : (uint32_t)(b[c] - a[c]);
            if (dc > m) m = dc;
        }
        uint8_t *o = out + i * 4;
        if (m > tol) { o[0] = 255; o[1] = 0; o[2] = 255; }
        else if (m) { o[0] = 255; o[1] = 255; o[2] = 0; }
        else { uint8_t g = (uint8_t)(((uint32_t)b[0] + b[1] + b[2]) / 12); o[0] = g; o[1] = g; o[2] = g; }
        o[3] = 255;
    }
}

/* ---- paths ---- */

/* Repo root (with trailing separator) from this header's path: tests/c/gpu/golden_pam.h -> ../../../. */
static inline int golden_root(char *buf, size_t cap)
{
    const char *file = __FILE__;
    size_t dir = 0;
    for (size_t i = 0; file[i]; i++)
        if (file[i] == '/' || file[i] == '\\') dir = i + 1;
    const char *up = "../../../";
    if (!dir || dir + strlen(up) + 1 > cap) return 0;
    memcpy(buf, file, dir);
    memcpy(buf + dir, up, strlen(up) + 1);
    return 1;
}

/* buf = a + b + c (any may be ""). 1 = fits. */
static inline int golden_join(char *buf, size_t cap, const char *a, const char *b, const char *c)
{
    int n = snprintf(buf, cap, "%s%s%s", a, b, c);
    return n > 0 && (size_t)n < cap;
}

/* mkdir, existing dir = OK. 1 = exists after. */
static inline int golden_mkdir(const char *path)
{
#ifdef _WIN32
    return CreateDirectoryA(path, NULL) || GetLastError() == ERROR_ALREADY_EXISTS;
#else
    struct stat st;
    return mkdir(path, 0755) == 0 || (stat(path, &st) == 0 && S_ISDIR(st.st_mode));
#endif
}

/* build/golden/<config>/ under the repo root (created). 1 = ready. */
static inline int golden_out_dir(char *buf, size_t cap, const char *config)
{
    char root[GOLDEN_PATH_BYTES], tmp[GOLDEN_PATH_BYTES];
    if (!golden_root(root, sizeof root)) return 0;
    if (!golden_join(tmp, sizeof tmp, root, "build", "")) return 0;
    if (!golden_mkdir(tmp)) return 0;
    if (!golden_join(tmp, sizeof tmp, root, "build/golden", "")) return 0;
    if (!golden_mkdir(tmp)) return 0;
    if (!golden_join(tmp, sizeof tmp, root, "build/golden/", config)) return 0;
    if (!golden_mkdir(tmp)) return 0;
    return golden_join(buf, cap, tmp, "/", "");
}

#endif
