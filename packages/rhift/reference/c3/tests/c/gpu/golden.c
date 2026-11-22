/* M1 step 1.11 P GPU test: offscreen + readback pixel goldens, through rhift.h only (static lib or RHIFT_DLL).
   Each scene renders into a 64x64 RGBA8_UNORM target (COLOR_ATTACHMENT | COPY_SRC), copies it to a READBACK buffer,
   waits, and compares the tight image against tests/gpu/golden/<scene>.pam (per-scene channel tolerance) AND against
   an analytic image computed here from the same geometry (so a golden can never bake in a wrong render).
   Goldens are named by scene, not backend: D3D12 WARP + hw and Vulkan lavapipe + hw all target the same file.
   Scenes (attr_vs + tri_ps from lane S, flat push colour, vertices on pixel corners, no pixel centre on any edge):
     clear     clear colour A only (exact)
     triangle  clear A; cull BACK + front face CW. Front triangle with its right angle top-left (pixel corners (8,8)
               (40,8) (8,48): clockwise as seen in the image, row 0 on top) must appear; the same shape rotated 180
               degrees about the centre with two vertices swapped (= back-facing, opposite winding) must vanish.
               A Y flip without a winding fix, or a winding / cull bug, moves or drops a triangle (exact).
     blend     triangle scene + a premultiplied half-alpha quad (cull NONE, RHIFT_BLEND_PREMULTIPLIED) over part of
               both: blend rounding may differ by 1 between rasterizers (tolerance 1).
     textured  (1.7b, tex_vs + tex_ps, layout `tex` = one bind group) clear A + a quad over pixels [16, 48)^2 sampling
               an uploaded 4x4 texture (cmd_copy_buffer_to_texture) with a dynamic NEAREST sampler: 8x8 pixels per
               texel, pixel centres never on a texel edge. Colour = texel * UB scale + storage add: the UB is read
               at a dynamic offset of one uniform_offset_align (block 0 would zero the image), the read-only raw
               storage buffer (filled by cmd_copy_buffer) at an entry offset of one storage_offset_align (offset 0
               would saturate it). Every channel is an exact n/255 (exact).
     srgb_view (H0c) the triangle scene rendered into an RGBA8_UNORM texture (view_formats RGBA8_SRGB, castable:
               D3D12 TYPELESS, Vulkan MUTABLE_FORMAT) through an RGBA8_SRGB view + an SRGB pipeline. Clear + triangle
               colours are the linear decodes of chosen sRGB bytes, so the stored (encoded) bytes read back through
               the UNORM copy must be those bytes; an uncast (UNORM) write would store the linear values instead.
     additive  (2.4f) triangle scene + the blend quad drawn with RHIFT_BLEND_CUSTOM: colour ONE / ONE ADD, alpha ONE /
               ZERO ADD, write_disable B. Quad colour k/255 exact (sums are integers): red saturates over the
               triangle, green adds, blue keeps the destination, alpha = the source's 128 (exact).
     base_vertex (2.4h B6, ids_vs + tri_ps, cull NONE) clear A + one draw of 3 vertices x 3 instances with
               first_vertex 5, first_instance 7: the stream holds the triangle at elements 5..7 (junk elsewhere),
               each vertex's uv.x = the id it must see (0..2); instance j shifts right by 16 px. Ids that include
               the base (old SPIR-V) or a stream fetch without it move vertices / triangles off-screen (exact).
   H.2f coverage scenes (R139 / R146 / R147 / R150 / R155; exact unless noted, see k_scenes):
     blend_ops 8 bands over clear A, source (200 50 100 128): MIN, MAX, SUBTRACT, REVERSE_SUBTRACT (colour + alpha),
               DST_COLOR / SRC_COLOR and ONE_MINUS_DST_COLOR / ZERO (+ ONE_MINUS_DST_ALPHA / SRC_ALPHA alpha factors),
               write_disable R|A and G. Clear A channels are 0.2 / 0.4 / 0.6 / 1 so every product is an integer.
     linear    4x4 texture (R by column, G by row, steps of 64) on the textured quad through a LINEAR / CLAMP sampler:
               8 px per texel puts every sample on a 1/16 texel step (Vulkan's minimum sub-texel precision), each
               channel a 1D lerp with integer results.
     address   the same texture NEAREST, uv (-1, -0.5) .. (2, 1): WRAP quad on top, MIRROR quad below.
     mip_chain 16x16 texture, 5 mips each one solid colour; quads of 16 / 8 / 4 / 2 / 1 px (lod 0 .. 4, NEAREST mip
               filter) + a view with mip_base 2 drawn at 4 / 2 px (= mips 2, 3).
     mrt0/mrt1 (shader mrt_ps) the front triangle into two targets at once: target 0 opaque, target 1 (clear B) ONE /
               ONE ADD of the rotated colour (b, r, g, a): per-target blend (caps INDEPENDENT_BLEND).
     instanced (inst_vs + inst_ps) 4 instances of one triangle from a per_instance stream (shift + flat colour) with
               first_instance 3: the stream's elements 0..2 are off-screen junk.
     clear_cast castable UNORM texture WITH a clear value (TEXTURE_FLAG_CLEAR_VALUE) cleared through its SRGB view:
               the stored bytes are the sRGB encodes of the clear colour (the clear value's format is the texture's).
   The linear + address scenes render a second time through static-sampler layouts against the same goldens.
   Clear value (H0c, H0-2): the UNORM target carries TEXTURE_FLAG_CLEAR_VALUE = colour A, so every clear of it matches
   (D3D12 debug layer: no clear WARNING; the clear scene asserts 0 new warnings when debug is on). The srgb_view
   target has no clear value: D3D12 debug must warn on its clear (control).
   Env: RHIFT_GOLDEN_RECORD=1 writes build/golden/<backend>-<adapter>-<mt|dll>/<scene>.pam (never tests/: copy by
   hand after looking at it); a missing golden is then not a failure. Gate never sets it (check.ps1 clears it and
   requires "0 recorded"). A mismatch prints the over-tolerance count + first pixel and writes <scene>.actual.pam +
   <scene>.diff.pam (magenta = over tolerance, yellow = within) into the same build dir.
   Backend probe: a backend whose command_pool_create is UNSUPPORTED (Vulkan before VK-1.8) prints SKIP and reports
   the device as skipped; D3D12 must run. The framework self-test runs first on every backend. */
#include "gpu_common.h"
#include "golden_pam.h"
#include "gpu_blob.h"

static const RhiftApiV1 *api;
static const RhiftCommandPoolDesc g_pool_desc = { sizeof(RhiftCommandPoolDesc), 0, RHIFT_QUEUE_GRAPHICS, 0, 0 };

#define TARGET 64u
#define PITCH 256u
#define IMG_BYTES (TARGET * TARGET * 4u)

static RhiftShaderBlob shader(const Blob *b, uint32_t index)
{
    RhiftShaderBlob s;
    s.bytes = b->bytes;
    s.byte_size = b->size;
    s.entry = gpu_shaders_blobs[index].entry;
    return s;
}

/* ---- scene geometry (pixel coordinates, row 0 on top) + colours ---- */

typedef struct Px {
    double x, y;
} Px;

/* 0-2 front triangle, 3-5 back-facing twin, 6-11 blend quad (two triangles). */
static const Px k_verts[12] = {
    { 8, 8 }, { 40, 8 }, { 8, 48 },
    { 56, 56 }, { 56, 16 }, { 24, 56 },
    { 20, 20 }, { 52, 20 }, { 52, 44 }, { 20, 20 }, { 52, 44 }, { 20, 44 },
};

static const float k_clear[4] = { 0.2f, 0.4f, 0.6f, 1.0f };      /* A = 51 102 153 255 */
static const float k_tri[4] = { 1.0f, 0.8f, 0.0f, 1.0f };        /* 255 204 0 255 */
static const float k_culled[4] = { 1.0f, 0.0f, 1.0f, 1.0f };     /* must never appear */
static const float k_quad[4] = { 0.25f, 0.125f, 0.0f, 0.5f };    /* premultiplied, half alpha */
static const float k_add[4] = { 64 / 255.0f, 32 / 255.0f, 128 / 255.0f, 128 / 255.0f }; /* additive (blue masked) */
/* srgb_view: stored bytes (sRGB-encoded); the linear floats drawn are their decodes (srgb_init). */
static const uint8_t k_srgb_clear_b[4] = { 64, 128, 192, 255 };
static const uint8_t k_srgb_tri_b[4] = { 230, 100, 20, 255 };
static float k_srgb_clear[4], k_srgb_tri[4];

/* x^2.4 = x^2 * (x^2)^(1/5): fifth root by Newton (no libm: gcc links tests without -lm). x in (0.04, 1]. */
static double pow24(double x)
{
    double a = x * x, r = 1.0;
    for (int i = 0; i < 60; i++) r -= (r - a / (r * r * r * r)) / 5.0;
    return a * r;
}

static double srgb_decode(double c) { return c <= 0.04045 ? c / 12.92 : pow24((c + 0.055) / 1.055); }

static void srgb_init(void)
{
    for (int i = 0; i < 4; i++) {
        k_srgb_clear[i] = i == 3 ? k_srgb_clear_b[i] / 255.0f : (float)srgb_decode(k_srgb_clear_b[i] / 255.0);
        k_srgb_tri[i] = i == 3 ? k_srgb_tri_b[i] / 255.0f : (float)srgb_decode(k_srgb_tri_b[i] / 255.0);
    }
}

/* Textured scene (1.7b): 4x4 texture, quad pixel rect [16, 48)^2, 8 px per texel. */
#define TEX 4u
#define QUAD_MIN 16u
#define QUAD_MAX 48u
static const float k_scale_bad[4] = { 0.0f, 0.0f, 0.0f, 0.0f }; /* UB block 0 */
static const float k_scale[4] = { 1.0f, 1.0f, 0.0f, 1.0f };     /* UB block 1 (dynamic offset): drop blue */
static const float k_add_bad[4] = { 1.0f, 1.0f, 1.0f, 1.0f };   /* storage at offset 0 */
#define ADD_BLUE 32u                                             /* storage at the entry offset: + 32/255 blue */

static void texel(uint32_t i, uint32_t j, uint8_t *out)
{
    out[0] = (uint8_t)(15 + 60 * i);
    out[1] = (uint8_t)(15 + 60 * j);
    out[2] = 200; /* scaled to 0 */
    out[3] = 255;
}

enum { SCENE_CLEAR, SCENE_TRIANGLE, SCENE_BLEND, SCENE_TEXTURED, SCENE_SRGB, SCENE_ADDITIVE, SCENE_BASE_VERTEX,
       SCENE_BLEND_OPS, SCENE_LINEAR, SCENE_ADDRESS, SCENE_MIP, SCENE_MRT0, SCENE_MRT1, SCENE_INSTANCED,
       SCENE_CLEAR_CAST, SCENE_COUNT };
#define SCENE_FIRST_COVER SCENE_BLEND_OPS /* H.2f scenes: render_cover() + analytic_cover() */
typedef struct Scene {
    const char *name;
    uint32_t tol; /* per-channel tolerance vs golden and vs analytic */
} Scene;
/* Tolerances measured (doc 1.11 P): WARP vs RTX 5090 identical on clear + triangle; blend differs by exactly 1 on
   every quad pixel (blend arithmetic rounding: 191.25 -> 191 WARP / 192 5090), so blend alone gets 1. textured:
   exact on WARP, lavapipe and the 5090 (doc 1.7b P). srgb_view: exact everywhere (doc H0c P). additive: integer
   sums, exact everywhere (doc 2.4f P). base_vertex: flat colour, exact (doc 2.4h P). H.2f scenes: integer results
   by construction, measured exact on WARP, lavapipe, the 5090 (D3D12 + Vulkan) (h2-plan H.2f notes). */
static const Scene k_scenes[SCENE_COUNT] = { { "clear", 0 }, { "triangle", 0 }, { "blend", 1 }, { "textured", 0 },
                                             { "srgb_view", 0 }, { "additive", 0 }, { "base_vertex", 0 },
                                             { "blend_ops", 0 }, { "linear", 0 }, { "address", 0 }, { "mip_chain", 0 },
                                             { "mrt0", 0 }, { "mrt1", 0 }, { "instanced", 0 }, { "clear_cast", 0 } };

/* ---- H.2f scene data ---- */
#define OPS 8u
static const float k_ops_src[4] = { 200 / 255.0f, 50 / 255.0f, 100 / 255.0f, 128 / 255.0f };
#define CT(blend, sc, dc, co, sa, da, ao, wd) { RHIFT_FORMAT_RGBA8_UNORM, blend, sc, dc, co, sa, da, ao, wd, 0 }
#define BF(x) RHIFT_BLEND_FACTOR_##x
#define BO(x) RHIFT_BLEND_OP_##x
static const RhiftColorTarget k_ops[OPS] = {
    CT(RHIFT_BLEND_CUSTOM, BF(ONE), BF(ONE), BO(MIN), BF(ONE), BF(ONE), BO(MIN), 0),
    CT(RHIFT_BLEND_CUSTOM, BF(ONE), BF(ONE), BO(MAX), BF(ONE), BF(ONE), BO(MAX), 0),
    CT(RHIFT_BLEND_CUSTOM, BF(ONE), BF(ONE), BO(SUBTRACT), BF(ONE), BF(ZERO), BO(ADD), 0),
    CT(RHIFT_BLEND_CUSTOM, BF(ONE), BF(ONE), BO(REVERSE_SUBTRACT), BF(ONE), BF(ONE), BO(REVERSE_SUBTRACT), 0),
    CT(RHIFT_BLEND_CUSTOM, BF(DST_COLOR), BF(SRC_COLOR), BO(ADD), BF(ONE_MINUS_DST_ALPHA), BF(SRC_ALPHA), BO(ADD), 0),
    CT(RHIFT_BLEND_CUSTOM, BF(ONE_MINUS_DST_COLOR), BF(ZERO), BO(ADD), BF(ONE_MINUS_DST_ALPHA), BF(ONE_MINUS_SRC_ALPHA),
       BO(ADD), 0),
    CT(RHIFT_BLEND_NONE, 0, 0, 0, 0, 0, 0, RHIFT_WRITE_DISABLE_R | RHIFT_WRITE_DISABLE_A),
    CT(RHIFT_BLEND_NONE, 0, 0, 0, 0, 0, 0, RHIFT_WRITE_DISABLE_G),
};
/* Band i: pixels x [8i + 1, 8i + 7), y [8, 56). */
#define BAND_X0(i) (8u * (i) + 1u)
#define BAND_X1(i) (8u * (i) + 7u)
#define BAND_Y0 8u
#define BAND_Y1 56u

/* linear / address texture (4x4): R by column, G by row. */
static uint8_t lin_r(int i) { return (uint8_t)(32 + 64 * i); }
#define LIN_B 128u

/* Textured quads of the cover scenes (pixel rect + uv rect). */
typedef struct Quad {
    double x0, y0, x1, y1, u0, v0, u1, v1;
} Quad;
enum { Q_LIN, Q_WRAP, Q_MIRROR, Q_MIP0, Q_MIP1, Q_MIP2, Q_MIP3, Q_MIP4, Q_MIPV0, Q_MIPV1, Q_COUNT };
static const Quad k_quads[Q_COUNT] = {
    { 16, 16, 48, 48, 0, 0, 1, 1 },
    { 8, 4, 56, 28, -1, -0.5, 2, 1 },
    { 8, 36, 56, 60, -1, -0.5, 2, 1 },
    { 4, 4, 20, 20, 0, 0, 1, 1 }, { 24, 4, 32, 12, 0, 0, 1, 1 }, { 36, 4, 40, 8, 0, 0, 1, 1 },
    { 44, 4, 46, 6, 0, 0, 1, 1 }, { 52, 4, 53, 5, 0, 0, 1, 1 },
    { 4, 28, 8, 32, 0, 0, 1, 1 }, { 12, 28, 14, 30, 0, 0, 1, 1 },
};
#define MIP_TEX 16u
#define MIPS 5u
static const uint8_t k_mip_rgba[MIPS][4] = { { 255, 0, 0, 255 }, { 0, 255, 0, 255 }, { 0, 0, 255, 255 },
                                             { 255, 255, 0, 255 }, { 0, 255, 255, 255 } };

/* mrt: target 1 clear colour B; instanced: one triangle, 4 instances from first_instance 3. */
static const float k_mrt1_clear[4] = { 10 / 255.0f, 20 / 255.0f, 30 / 255.0f, 1.0f };
#define INST_FIRST 3u
#define INST_COUNT 4u
static const Px k_inst_tri[3] = { { 4, 4 }, { 20, 4 }, { 4, 26 } };
static const float k_inst_shift_px[][2] = { { 0, 0 }, { 32, 0 }, { 0, 32 }, { 32, 32 } };
static const uint8_t k_inst_rgba[][4] = { { 255, 0, 0, 255 }, { 0, 255, 0, 255 }, { 0, 0, 255, 255 },
                                          { 255, 255, 255, 255 } };
/* H.3i: the scene text (header + above: "4 instances", "first_instance 3", "elements 0..2 are junk") and the tables
   must agree with the draw; a table shorter than INST_COUNT would zero-fill (a black instance at 0, 0) silently. */
_Static_assert(INST_COUNT == 4 && INST_FIRST == 3, "golden.c instanced scene text says 4 instances from first_instance 3");
_Static_assert(INST_FIRST >= 1, "instanced scene needs junk elements below first_instance");
_Static_assert(sizeof k_inst_shift_px / sizeof k_inst_shift_px[0] == INST_COUNT, "k_inst_shift_px rows != INST_COUNT");
_Static_assert(sizeof k_inst_rgba / sizeof k_inst_rgba[0] == INST_COUNT, "k_inst_rgba rows != INST_COUNT");

/* base_vertex scene (2.4h B6): triangle pixel corners (instance 0), instances shifted right by IDS_SHIFT px. */
#define IDS_FIRST_VERTEX 5u
#define IDS_FIRST_INSTANCE 7u
#define IDS_INSTANCES 3u
#define IDS_SHIFT 16.0 /* = 0.5 NDC (ids_vs) */
#define IDS_VB_COUNT 12u
static const Px k_ids_tri[3] = { { 4, 8 }, { 14, 8 }, { 4, 40 } };
/* H.3i: the header's "first_vertex 5, first_instance 7, 3 x 3"; the triangle's 3 elements fit the stream (the fill
   writes ids[IDS_FIRST_VERTEX + k]) with junk after it. */
_Static_assert(IDS_FIRST_VERTEX == 5 && IDS_FIRST_INSTANCE == 7 && IDS_INSTANCES == 3,
               "golden.c base_vertex scene text says first_vertex 5, first_instance 7, 3 instances");
_Static_assert(IDS_FIRST_VERTEX + 3 < IDS_VB_COUNT, "base_vertex triangle must fit the stream with junk after it");

/* Edge function at a pixel centre; 0 = centre on the edge (forbidden: rasterizer tie rules would decide). */
static double edge(Px a, Px b, double x, double y) { return (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x); }

static int g_ties; /* pixel centres found exactly on an edge (must stay 0) */

static int inside(const Px *v, double x, double y)
{
    double e0 = edge(v[0], v[1], x, y), e1 = edge(v[1], v[2], x, y), e2 = edge(v[2], v[0], x, y);
    if (e0 == 0 || e1 == 0 || e2 == 0) g_ties++;
    return (e0 > 0 && e1 > 0 && e2 > 0) || (e0 < 0 && e1 < 0 && e2 < 0);
}

static uint8_t unorm8(double f)
{
    if (f <= 0) return 0;
    if (f >= 1) return 255;
    return (uint8_t)(f * 255.0 + 0.5);
}

/* ---- H.2f analytic references ---- */

static double blend_factor(uint32_t f, const double *s, const double *d, int ch)
{
    switch (f) {
    case RHIFT_BLEND_FACTOR_ZERO: return 0;
    case RHIFT_BLEND_FACTOR_ONE: return 1;
    case RHIFT_BLEND_FACTOR_SRC_COLOR: return s[ch];
    case RHIFT_BLEND_FACTOR_ONE_MINUS_SRC_COLOR: return 1 - s[ch];
    case RHIFT_BLEND_FACTOR_DST_COLOR: return d[ch];
    case RHIFT_BLEND_FACTOR_ONE_MINUS_DST_COLOR: return 1 - d[ch];
    case RHIFT_BLEND_FACTOR_SRC_ALPHA: return s[3];
    case RHIFT_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA: return 1 - s[3];
    case RHIFT_BLEND_FACTOR_DST_ALPHA: return d[3];
    case RHIFT_BLEND_FACTOR_ONE_MINUS_DST_ALPHA: return 1 - d[3];
    default: return -1000; /* unused here: makes a wrong table visible */
    }
}

/* One channel of a colour target over destination d (all n/255 doubles); write-disabled channels keep d. */
static double blend_channel(const RhiftColorTarget *t, const double *s, const double *d, int ch)
{
    static const uint32_t bits[4] = { RHIFT_WRITE_DISABLE_R, RHIFT_WRITE_DISABLE_G, RHIFT_WRITE_DISABLE_B,
                                      RHIFT_WRITE_DISABLE_A };
    if (t->write_disable & bits[ch]) return d[ch];
    if (t->blend == RHIFT_BLEND_NONE) return s[ch];
    uint32_t op = ch < 3 ? t->color_op : t->alpha_op;
    double a = s[ch] * blend_factor(ch < 3 ? t->src_color : t->src_alpha, s, d, ch);
    double b = d[ch] * blend_factor(ch < 3 ? t->dst_color : t->dst_alpha, s, d, ch);
    switch (op) {
    case RHIFT_BLEND_OP_ADD: return a + b;
    case RHIFT_BLEND_OP_SUBTRACT: return a - b;
    case RHIFT_BLEND_OP_REVERSE_SUBTRACT: return b - a;
    case RHIFT_BLEND_OP_MIN: return s[ch] < d[ch] ? s[ch] : d[ch]; /* factors ignored (both APIs) */
    case RHIFT_BLEND_OP_MAX: return s[ch] > d[ch] ? s[ch] : d[ch];
    default: return -1000;
    }
}

static int in_rect(double x0, double y0, double x1, double y1, double x, double y)
{
    return x > x0 && x < x1 && y > y0 && y < y1; /* centres are never on an integer edge */
}

static int floor_int(double t) { int i = (int)t; return (double)i > t ? i - 1 : i; }
static int clamp_tex(int i) { return i < 0 ? 0 : (i > (int)TEX - 1 ? (int)TEX - 1 : i); }
static int wrap_tex(int i) { return ((i % (int)TEX) + (int)TEX) % (int)TEX; }
static int mirror_tex(int i)
{
    int m = ((i % (2 * (int)TEX)) + 2 * (int)TEX) % (2 * (int)TEX);
    return m < (int)TEX ? m : 2 * (int)TEX - 1 - m;
}

/* uv of pixel centre (x, y) inside quad q (affine, as the rasterizer interpolates it). */
static void quad_uv(const Quad *q, double x, double y, double *u, double *v)
{
    *u = q->u0 + (q->u1 - q->u0) * (x - q->x0) / (q->x1 - q->x0);
    *v = q->v0 + (q->v1 - q->v0) * (y - q->y0) / (q->y1 - q->y0);
}

/* LINEAR + CLAMP along one axis of the lin texture (channel value = lin_r(texel index)). */
static double lin_lerp(double t)
{
    double tt = t * TEX - 0.5;
    int i0 = floor_int(tt);
    double f = tt - i0;
    return lin_r(clamp_tex(i0)) * (1 - f) + lin_r(clamp_tex(i0 + 1)) * f;
}

static void analytic_cover(int scene, uint8_t *img)
{
    double clear[4];
    for (int i = 0; i < 4; i++)
        clear[i] = (double)unorm8(scene == SCENE_MRT1 ? k_mrt1_clear[i] : k_clear[i]) / 255.0;
    for (uint32_t y = 0; y < TARGET; y++) {
        for (uint32_t x = 0; x < TARGET; x++) {
            double cx = x + 0.5, cy = y + 0.5, c[4], u, v;
            memcpy(c, clear, sizeof c);
            uint8_t *p = img + ((size_t)y * TARGET + x) * 4;
            if (scene == SCENE_CLEAR_CAST) {
                memcpy(p, k_srgb_clear_b, 4);
                continue;
            }
            if (scene == SCENE_BLEND_OPS) {
                for (uint32_t i = 0; i < OPS; i++) {
                    if (!in_rect(BAND_X0(i), BAND_Y0, BAND_X1(i), BAND_Y1, cx, cy)) continue;
                    double s[4], d[4];
                    for (int k = 0; k < 4; k++) { s[k] = (double)unorm8(k_ops_src[k]) / 255.0; d[k] = c[k]; }
                    for (int k = 0; k < 4; k++) c[k] = blend_channel(&k_ops[i], s, d, k);
                }
            }
            if (scene == SCENE_LINEAR) {
                const Quad *q = &k_quads[Q_LIN];
                if (in_rect(q->x0, q->y0, q->x1, q->y1, cx, cy)) {
                    quad_uv(q, cx, cy, &u, &v);
                    c[0] = lin_lerp(u) / 255.0; c[1] = lin_lerp(v) / 255.0; c[2] = LIN_B / 255.0; c[3] = 1;
                }
            }
            if (scene == SCENE_ADDRESS) {
                for (int k = Q_WRAP; k <= Q_MIRROR; k++) {
                    const Quad *q = &k_quads[k];
                    if (!in_rect(q->x0, q->y0, q->x1, q->y1, cx, cy)) continue;
                    quad_uv(q, cx, cy, &u, &v);
                    int iu = floor_int(u * TEX), iv = floor_int(v * TEX);
                    iu = k == Q_WRAP ? wrap_tex(iu) : mirror_tex(iu);
                    iv = k == Q_WRAP ? wrap_tex(iv) : mirror_tex(iv);
                    c[0] = lin_r(iu) / 255.0; c[1] = lin_r(iv) / 255.0; c[2] = LIN_B / 255.0; c[3] = 1;
                }
            }
            if (scene == SCENE_MIP) {
                for (int k = Q_MIP0; k <= Q_MIPV1; k++) {
                    const Quad *q = &k_quads[k];
                    if (!in_rect(q->x0, q->y0, q->x1, q->y1, cx, cy)) continue;
                    int mip = k <= Q_MIP4 ? k - Q_MIP0 : 2 + (k - Q_MIPV0); /* views: mip_base 2 */
                    for (int i = 0; i < 4; i++) c[i] = k_mip_rgba[mip][i] / 255.0;
                }
            }
            if ((scene == SCENE_MRT0 || scene == SCENE_MRT1) && inside(&k_verts[0], cx, cy)) {
                double s[4];
                for (int i = 0; i < 4; i++) s[i] = (double)unorm8(k_tri[i]) / 255.0;
                if (scene == SCENE_MRT0) {
                    memcpy(c, s, sizeof c);
                } else { /* rotated (b, r, g, a), ONE / ONE ADD */
                    c[0] += s[2]; c[1] += s[0]; c[2] += s[1]; c[3] += s[3];
                }
            }
            if (scene == SCENE_INSTANCED) {
                for (uint32_t j = 0; j < INST_COUNT; j++) {
                    Px t[3];
                    for (int k = 0; k < 3; k++) {
                        t[k] = k_inst_tri[k];
                        t[k].x += k_inst_shift_px[j][0];
                        t[k].y += k_inst_shift_px[j][1];
                    }
                    if (inside(t, cx, cy))
                        for (int i = 0; i < 4; i++) c[i] = k_inst_rgba[j][i] / 255.0;
                }
            }
            for (int i = 0; i < 4; i++) p[i] = unorm8(c[i]);
        }
    }
}

/* Analytic reference: what any correct backend must produce (blend: within 1). */
static void analytic(int scene, uint8_t *img)
{
    if (scene >= SCENE_FIRST_COVER) {
        analytic_cover(scene, img);
        return;
    }
    for (uint32_t y = 0; y < TARGET; y++) {
        for (uint32_t x = 0; x < TARGET; x++) {
            double cx = x + 0.5, cy = y + 0.5;
            double c[4];
            for (int i = 0; i < 4; i++) c[i] = (double)unorm8(k_clear[i]) / 255.0;
            if (scene == SCENE_SRGB) {
                uint8_t *p = img + ((size_t)y * TARGET + x) * 4;
                memcpy(p, inside(&k_verts[0], cx, cy) ? k_srgb_tri_b : k_srgb_clear_b, 4);
                inside(&k_verts[3], cx, cy); /* culled: only the tie check */
                continue;
            }
            if (scene == SCENE_BASE_VERTEX) {
                uint8_t *p = img + ((size_t)y * TARGET + x) * 4;
                int in = 0;
                for (uint32_t j = 0; j < IDS_INSTANCES; j++) {
                    Px t[3];
                    for (int k = 0; k < 3; k++) { t[k] = k_ids_tri[k]; t[k].x += IDS_SHIFT * j; }
                    in |= inside(t, cx, cy);
                }
                for (int i = 0; i < 4; i++) p[i] = unorm8(in ? (double)unorm8(k_tri[i]) / 255.0 : c[i]);
                continue;
            }
            if (scene == SCENE_TEXTURED) {
                uint8_t *p = img + ((size_t)y * TARGET + x) * 4;
                for (int i = 0; i < 4; i++) p[i] = unorm8(c[i]);
                if (x >= QUAD_MIN && x < QUAD_MAX && y >= QUAD_MIN && y < QUAD_MAX) {
                    uint8_t t[4];
                    texel((x - QUAD_MIN) / ((QUAD_MAX - QUAD_MIN) / TEX), (y - QUAD_MIN) / ((QUAD_MAX - QUAD_MIN) / TEX), t);
                    p[0] = t[0]; p[1] = t[1]; p[2] = ADD_BLUE; p[3] = t[3];
                }
                continue;
            }
            if (scene >= SCENE_TRIANGLE) {
                if (inside(&k_verts[0], cx, cy))
                    for (int i = 0; i < 4; i++) c[i] = (double)unorm8(k_tri[i]) / 255.0;
                inside(&k_verts[3], cx, cy); /* culled: only the tie check */
            }
            /* (textured + srgb_view returned above: scene >= TRIANGLE = triangle, blend, additive) */
            int quad = scene >= SCENE_BLEND && (inside(&k_verts[6], cx, cy) || inside(&k_verts[9], cx, cy));
            if (quad && scene == SCENE_BLEND)
                for (int i = 0; i < 4; i++) c[i] = k_quad[i] + c[i] * (1.0 - k_quad[3]);
            if (quad && scene == SCENE_ADDITIVE) {
                c[0] += k_add[0]; /* ONE / ONE ADD, clamped by unorm8 */
                c[1] += k_add[1];
                /* c[2]: blue write-disabled, destination kept */
                c[3] = k_add[3];  /* alpha ONE / ZERO */
            }
            uint8_t *p = img + ((size_t)y * TARGET + x) * 4;
            for (int i = 0; i < 4; i++) p[i] = unorm8(c[i]);
        }
    }
}

/* ---- framework self-test (no device) ---- */

static char g_out[GOLDEN_PATH_BYTES]; /* build/golden/<config>/ */

static void self_test(void)
{
    char path[GOLDEN_PATH_BYTES];
    uint8_t a[4 * 3 * 4], b[4 * 3 * 4];
    for (size_t i = 0; i < sizeof a; i++) a[i] = (uint8_t)(i * 37 + 11);
    int missing = 0;
    EXPECT_TRUE(golden_join(path, sizeof path, g_out, "selftest.pam", ""));
    EXPECT_TRUE(golden_pam_write(path, 4, 3, a));
    memset(b, 0, sizeof b);
    EXPECT_TRUE(golden_pam_read(path, 4, 3, b, &missing) && !memcmp(a, b, sizeof a)); /* round trip */
    EXPECT_TRUE(!golden_pam_read(path, 3, 4, b, &missing) && !missing); /* other size: header mismatch */
    EXPECT_TRUE(golden_pam_write(path, 4, 2, a));                       /* right header width, fewer rows */
    EXPECT_TRUE(!golden_pam_read(path, 4, 3, b, &missing) && !missing);
    /* Trailing byte: header + pixels + 1. */
    FILE *f = golden_fopen(path, "wb");
    char hdr[GOLDEN_HEADER_BYTES];
    size_t hn = golden_header(hdr, sizeof hdr, 4, 3);
    int wrote = f && fwrite(hdr, 1, hn, f) == hn && fwrite(a, 1, sizeof a, f) == sizeof a && fputc(0, f) == 0;
    if (f) fclose(f);
    EXPECT_TRUE(wrote && !golden_pam_read(path, 4, 3, b, &missing) && !missing);
    EXPECT_TRUE(golden_join(path, sizeof path, g_out, "selftest_missing.pam", ""));
    EXPECT_TRUE(!golden_pam_read(path, 4, 3, b, &missing) && missing);
    memcpy(b, a, sizeof a);
    GoldenDiff d = golden_compare(a, b, 4, 3, 0);
    EXPECT_TRUE(d.count == 0 && d.nonzero == 0 && d.max_delta == 0);
    b[(1 * 4 + 2) * 4 + 1] ^= 1; /* pixel (2, 1), green +-1 */
    d = golden_compare(a, b, 4, 3, 0);
    EXPECT_TRUE(d.count == 1 && d.nonzero == 1 && d.max_delta == 1 && d.first_x == 2 && d.first_y == 1);
    d = golden_compare(a, b, 4, 3, 1);
    EXPECT_TRUE(d.count == 0 && d.nonzero == 1);
    uint8_t diff[4 * 3 * 4];
    golden_diff_image(a, b, 4, 3, 0, diff);
    EXPECT_TRUE(diff[(1 * 4 + 2) * 4] == 255 && diff[(1 * 4 + 2) * 4 + 1] == 0 && diff[3] == 255);
}

/* ---- device scenes ---- */

typedef struct Ctx {
    RhiftInstance inst;
    RhiftDevice dev;
    RhiftQueue q;
    RhiftCommandPool pool;
    RhiftTexture tex;
    RhiftTextureView view;
    RhiftBuffer rb, vb;
    RhiftPipelineLayout layout;
    RhiftPipeline cull, blend, additive, ids;
    RhiftBuffer ids_vb; /* base_vertex scene */
    const uint8_t *mapped;
    uint32_t tex_access; /* current access of tex (0 = never used) */
    const float *clear, *tri; /* tex's clear + triangle colours */
    /* srgb_view scene (H0c): swapped with tex / view / cull / tex_access / clear / tri around that scene */
    RhiftTexture srgb_tex;
    RhiftTextureView srgb_view;
    RhiftPipeline srgb_cull;
    uint32_t srgb_access;
    const float *srgb_clear, *srgb_tri;
    /* textured scene (1.7b) */
    RhiftPipelineLayout tex_layout;
    RhiftPipeline tex_pipe;
    RhiftBuffer quad_vb;
    RhiftBindGroup group;
    uint32_t dyn_offset; /* = uniform_offset_align */
    RhiftTextureView albedo; /* volatile test (H.1 B3) */
    RhiftSampler nearest;
    /* H.2f cover scenes */
    RhiftPipeline ops[OPS], mrt, inst_pipe;
    RhiftBuffer rect_vb, cover_vb, inst_vb[2];
    RhiftBindGroup g_lin, g_wrap, g_mirror, g_mip, g_mip2;          /* layout `tex`, dynamic samplers */
    RhiftPipeline st_pipe[3];                                        /* static LINEAR / WRAP / MIRROR layouts */
    RhiftBindGroup st_group[3];
    int static_samplers;                                             /* render linear / address through st_* */
    RhiftTexture tex1, cast_tex;                                     /* mrt target 1; clear_cast target */
    RhiftTextureView view1, cast_view;
    uint32_t tex1_access, cast_access;
    RhiftBuffer rb1;
    const uint8_t *mapped1;
    uint8_t mrt1_img[IMG_BYTES];
    int mrt1_ok;
    RhiftBuffer cover_ub, cover_sb; /* stage / identical-layout checks reuse these */
    RhiftTextureView lin_view;
    RhiftSampler s_lin;
} Ctx;

typedef struct Push {
    float color[4];
    float offset[2];
    float scale[2];
} Push;

static void push_color(Ctx *c, RhiftCommandList l, const float *rgba)
{
    Push p;
    memset(&p, 0, sizeof p);
    memcpy(p.color, rgba, sizeof p.color);
    p.scale[0] = 1; p.scale[1] = 1;
    EXPECT(api->cmd_push_constants(c->inst, l, 0, sizeof p, &p), RHIFT_OK);
}

static RhiftBarrier barrier(uint32_t kind, uint64_t handle, uint32_t before, uint32_t after)
{
    RhiftBarrier b;
    memset(&b, 0, sizeof b);
    b.kind = kind;
    b.handle = handle;
    b.access_before = before;
    b.access_after = after;
    return b;
}

/* H.2f: textured quad draws through layout `tex` (pipeline + group + its dynamic offset). */
static void draw_quad(Ctx *c, RhiftCommandList l, RhiftPipeline p, RhiftBindGroup g, int quad)
{
    uint64_t off = 0;
    EXPECT(api->cmd_set_pipeline(c->inst, l, p), RHIFT_OK);
    EXPECT(api->cmd_bind_vertex_buffers(c->inst, l, 0, 1, &c->cover_vb, &off), RHIFT_OK);
    EXPECT(api->cmd_bind_group(c->inst, l, 0, g, 1, &c->dyn_offset), RHIFT_OK);
    EXPECT(api->cmd_draw(c->inst, l, 6, 1, 6u * (uint32_t)quad, 0), RHIFT_OK);
}

static int submit_wait(Ctx *c, RhiftCommandList l)
{
    EXPECT(api->command_list_end(c->inst, l), RHIFT_OK);
    RhiftSubmitDesc sub;
    memset(&sub, 0, sizeof sub);
    sub.size = sizeof sub;
    sub.lists = &l;
    sub.list_count = 1;
    uint64_t serial = 0;
    RhiftStatus s = api->queue_submit(c->inst, c->q, &sub, &serial);
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) return 0;
    EXPECT(api->queue_wait(c->inst, c->dev, c->q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    return 1;
}

/* H.2f cover scenes: one list each (mrt0 renders both targets; mrt1 returns target 1 of that render). */
static int render_cover(Ctx *c, int scene, uint8_t *img)
{
    if (scene == SCENE_MRT1) {
        memcpy(img, c->mrt1_img, IMG_BYTES);
        return c->mrt1_ok;
    }
    int cast = scene == SCENE_CLEAR_CAST, mrt = scene == SCENE_MRT0;
    RhiftTexture tex = cast ? c->cast_tex : c->tex;
    uint32_t *access = cast ? &c->cast_access : &c->tex_access;
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    if (api->command_list_begin(c->inst, c->pool, &cd, &l) != RHIFT_OK) {
        EXPECT_TRUE(0);
        return 0;
    }
    RhiftBarrier b[2] = { barrier(RHIFT_BARRIER_KIND_TEXTURE, tex.v, *access, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT),
                          barrier(RHIFT_BARRIER_KIND_TEXTURE, c->tex1.v, c->tex1_access,
                                  RHIFT_ACCESS_BIT_COLOR_ATTACHMENT) };
    b[0].flags = b[1].flags = RHIFT_BARRIER_FLAG_DISCARD;
    EXPECT(api->cmd_barrier(c->inst, l, b, mrt ? 2 : 1), RHIFT_OK);
    RhiftColorAttachment ca[2];
    memset(ca, 0, sizeof ca);
    ca[0].view = cast ? c->cast_view : c->view;
    ca[0].load_op = RHIFT_LOAD_OP_CLEAR;
    ca[0].store_op = RHIFT_STORE_OP_STORE;
    memcpy(ca[0].clear, cast ? k_srgb_clear : k_clear, sizeof ca[0].clear);
    ca[1] = ca[0];
    ca[1].view = c->view1;
    memcpy(ca[1].clear, k_mrt1_clear, sizeof ca[1].clear);
    RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, TARGET, TARGET }, ca, mrt ? 2u : 1u, 0 };
    EXPECT(api->cmd_begin_rendering(c->inst, l, &rdesc), RHIFT_OK);
    uint64_t off[2] = { 0, 0 };
    if (scene == SCENE_BLEND_OPS) {
        for (uint32_t i = 0; i < OPS; i++) {
            EXPECT(api->cmd_set_pipeline(c->inst, l, c->ops[i]), RHIFT_OK);
            if (!i) EXPECT(api->cmd_bind_vertex_buffers(c->inst, l, 0, 1, &c->rect_vb, off), RHIFT_OK);
            push_color(c, l, k_ops_src);
            EXPECT(api->cmd_draw(c->inst, l, 6, 1, 6 * i, 0), RHIFT_OK);
        }
    }
    if (scene == SCENE_LINEAR)
        draw_quad(c, l, c->static_samplers ? c->st_pipe[0] : c->tex_pipe, c->static_samplers ? c->st_group[0] : c->g_lin,
                  Q_LIN);
    if (scene == SCENE_ADDRESS) {
        draw_quad(c, l, c->static_samplers ? c->st_pipe[1] : c->tex_pipe,
                  c->static_samplers ? c->st_group[1] : c->g_wrap, Q_WRAP);
        draw_quad(c, l, c->static_samplers ? c->st_pipe[2] : c->tex_pipe,
                  c->static_samplers ? c->st_group[2] : c->g_mirror, Q_MIRROR);
    }
    if (scene == SCENE_MIP) {
        for (int q = Q_MIP0; q <= Q_MIP4; q++) draw_quad(c, l, c->tex_pipe, c->g_mip, q);
        for (int q = Q_MIPV0; q <= Q_MIPV1; q++) draw_quad(c, l, c->tex_pipe, c->g_mip2, q);
    }
    if (mrt) {
        EXPECT(api->cmd_set_pipeline(c->inst, l, c->mrt), RHIFT_OK);
        EXPECT(api->cmd_bind_vertex_buffers(c->inst, l, 0, 1, &c->vb, off), RHIFT_OK);
        push_color(c, l, k_tri);
        EXPECT(api->cmd_draw(c->inst, l, 3, 1, 0, 0), RHIFT_OK);
    }
    if (scene == SCENE_INSTANCED) {
        EXPECT(api->cmd_set_pipeline(c->inst, l, c->inst_pipe), RHIFT_OK);
        EXPECT(api->cmd_bind_vertex_buffers(c->inst, l, 0, 2, c->inst_vb, off), RHIFT_OK);
        push_color(c, l, k_tri); /* scale 1, offset 0; colour unused */
        EXPECT(api->cmd_draw(c->inst, l, 3, INST_COUNT, 0, INST_FIRST), RHIFT_OK);
    }
    EXPECT(api->cmd_end_rendering(c->inst, l), RHIFT_OK);
    b[0] = barrier(RHIFT_BARRIER_KIND_TEXTURE, tex.v, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
    b[1] = barrier(RHIFT_BARRIER_KIND_TEXTURE, c->tex1.v, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT,
                   RHIFT_ACCESS_BIT_COPY_SRC);
    EXPECT(api->cmd_barrier(c->inst, l, b, mrt ? 2 : 1), RHIFT_OK);
    *access = RHIFT_ACCESS_BIT_COPY_SRC;
    if (mrt) c->tex1_access = RHIFT_ACCESS_BIT_COPY_SRC;
    EXPECT(api->cmd_copy_texture_to_buffer(c->inst, l, &(RhiftBufferTextureCopy){
            .size = sizeof(RhiftBufferTextureCopy), .texture = tex, .buffer = c->rb, .row_pitch = PITCH }), RHIFT_OK);
    if (mrt)
        EXPECT(api->cmd_copy_texture_to_buffer(c->inst, l, &(RhiftBufferTextureCopy){
                .size = sizeof(RhiftBufferTextureCopy), .texture = c->tex1, .buffer = c->rb1, .row_pitch = PITCH }),
               RHIFT_OK);
    b[0] = barrier(RHIFT_BARRIER_KIND_BUFFER, c->rb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
    b[1] = barrier(RHIFT_BARRIER_KIND_BUFFER, c->rb1.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
    EXPECT(api->cmd_barrier(c->inst, l, b, mrt ? 2 : 1), RHIFT_OK);
    if (!submit_wait(c, l) || !c->mapped) return 0;
    for (uint32_t y = 0; y < TARGET; y++) memcpy(img + (size_t)y * TARGET * 4, c->mapped + (size_t)y * PITCH, TARGET * 4);
    if (mrt && c->mapped1) {
        for (uint32_t y = 0; y < TARGET; y++)
            memcpy(c->mrt1_img + (size_t)y * TARGET * 4, c->mapped1 + (size_t)y * PITCH, TARGET * 4);
        c->mrt1_ok = 1;
    }
    return 1;
}

/* Record + submit + wait one scene; img = tight 64x64 RGBA8. 1 = rendered. */
static int render(Ctx *c, int scene, uint8_t *img)
{
    if (scene >= SCENE_FIRST_COVER) return render_cover(c, scene, img);
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    if (api->command_list_begin(c->inst, c->pool, &cd, &l) != RHIFT_OK) {
        EXPECT_TRUE(0);
        return 0;
    }
    RhiftBarrier b = barrier(RHIFT_BARRIER_KIND_TEXTURE, c->tex.v, c->tex_access, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
    b.flags = RHIFT_BARRIER_FLAG_DISCARD;
    EXPECT(api->cmd_barrier(c->inst, l, &b, 1), RHIFT_OK);
    RhiftColorAttachment ca;
    memset(&ca, 0, sizeof ca);
    ca.view = c->view;
    ca.load_op = RHIFT_LOAD_OP_CLEAR;
    ca.store_op = RHIFT_STORE_OP_STORE;
    memcpy(ca.clear, c->clear, sizeof ca.clear);
    RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, TARGET, TARGET }, &ca, 1, 0 };
    EXPECT(api->cmd_begin_rendering(c->inst, l, &rdesc), RHIFT_OK);
    uint64_t off = 0;
    if (scene == SCENE_TEXTURED) {
        EXPECT(api->cmd_set_pipeline(c->inst, l, c->tex_pipe), RHIFT_OK);
        EXPECT(api->cmd_bind_vertex_buffers(c->inst, l, 0, 1, &c->quad_vb, &off), RHIFT_OK);
        EXPECT(api->cmd_draw(c->inst, l, 6, 1, 0, 0), RHIFT_INVALID_ARG); /* set 0 declared, nothing bound */
        EXPECT(api->cmd_bind_group(c->inst, l, 0, c->group, 1, &c->dyn_offset), RHIFT_OK);
        EXPECT(api->cmd_draw(c->inst, l, 6, 1, 0, 0), RHIFT_OK);
    }
    if ((scene >= SCENE_TRIANGLE && scene <= SCENE_BLEND) || scene == SCENE_SRGB || scene == SCENE_ADDITIVE) {
        EXPECT(api->cmd_set_pipeline(c->inst, l, c->cull), RHIFT_OK);
        EXPECT(api->cmd_bind_vertex_buffers(c->inst, l, 0, 1, &c->vb, &off), RHIFT_OK);
        push_color(c, l, c->tri);
        EXPECT(api->cmd_draw(c->inst, l, 3, 1, 0, 0), RHIFT_OK);
        push_color(c, l, k_culled);
        EXPECT(api->cmd_draw(c->inst, l, 3, 1, 3, 0), RHIFT_OK);
    }
    if (scene == SCENE_BLEND) {
        EXPECT(api->cmd_set_pipeline(c->inst, l, c->blend), RHIFT_OK);
        push_color(c, l, k_quad);
        EXPECT(api->cmd_draw(c->inst, l, 6, 1, 6, 0), RHIFT_OK);
    }
    if (scene == SCENE_ADDITIVE) {
        EXPECT(api->cmd_set_pipeline(c->inst, l, c->additive), RHIFT_OK);
        push_color(c, l, k_add);
        EXPECT(api->cmd_draw(c->inst, l, 6, 1, 6, 0), RHIFT_OK);
    }
    if (scene == SCENE_BASE_VERTEX) {
        EXPECT(api->cmd_set_pipeline(c->inst, l, c->ids), RHIFT_OK);
        EXPECT(api->cmd_bind_vertex_buffers(c->inst, l, 0, 1, &c->ids_vb, &off), RHIFT_OK);
        push_color(c, l, k_tri);
        EXPECT(api->cmd_draw(c->inst, l, 3, IDS_INSTANCES, IDS_FIRST_VERTEX, IDS_FIRST_INSTANCE), RHIFT_OK);
    }
    EXPECT(api->cmd_end_rendering(c->inst, l), RHIFT_OK);
    b = barrier(RHIFT_BARRIER_KIND_TEXTURE, c->tex.v, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
    EXPECT(api->cmd_barrier(c->inst, l, &b, 1), RHIFT_OK);
    c->tex_access = RHIFT_ACCESS_BIT_COPY_SRC;
    EXPECT(api->cmd_copy_texture_to_buffer(c->inst, l, &(RhiftBufferTextureCopy){
            .size = sizeof(RhiftBufferTextureCopy), .texture = c->tex, .buffer = c->rb, .row_pitch = PITCH }), RHIFT_OK);
    b = barrier(RHIFT_BARRIER_KIND_BUFFER, c->rb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
    EXPECT(api->cmd_barrier(c->inst, l, &b, 1), RHIFT_OK);
    EXPECT(api->command_list_end(c->inst, l), RHIFT_OK);
    RhiftSubmitDesc sub;
    memset(&sub, 0, sizeof sub);
    sub.size = sizeof sub;
    sub.lists = &l;
    sub.list_count = 1;
    uint64_t serial = 0;
    RhiftStatus s = api->queue_submit(c->inst, c->q, &sub, &serial);
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) return 0;
    EXPECT(api->queue_wait(c->inst, c->dev, c->q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    if (!c->mapped) return 0;
    for (uint32_t y = 0; y < TARGET; y++) memcpy(img + (size_t)y * TARGET * 4, c->mapped + (size_t)y * PITCH, TARGET * 4);
    return 1;
}

static int g_record, g_compared, g_recorded;

static void write_out(const char *scene, const char *suffix, const uint8_t *img)
{
    char path[GOLDEN_PATH_BYTES];
    if (golden_join(path, sizeof path, g_out, scene, suffix) && golden_pam_write(path, TARGET, TARGET, img))
        printf("    wrote %s\n", path);
    else
        fprintf(stderr, "gpu_golden: cannot write %s%s%s\n", g_out, scene, suffix);
}

/* One check vs analytic + one vs golden (record mode: a missing golden is not a failure). */
static void check_scene(int scene, const uint8_t *got)
{
    const Scene *sc = &k_scenes[scene];
    static uint8_t want[IMG_BYTES], diff[IMG_BYTES];
    analytic(scene, want);
    GoldenDiff d = golden_compare(want, got, TARGET, TARGET, sc->tol);
    printf("  scene %-8s tol %u: vs analytic %u px over, %u differ, max delta %u\n", sc->name, sc->tol, d.count,
           d.nonzero, d.max_delta);
    if (d.count) {
        printf("    first over-tolerance pixel (%u, %u)\n", d.first_x, d.first_y);
        golden_diff_image(want, got, TARGET, TARGET, sc->tol, diff);
        write_out(sc->name, ".analytic_diff.pam", diff);
    }
    check_status(d.count ? 1 : 0, 0, sc->name, __LINE__);

    if (g_record) {
        write_out(sc->name, ".pam", got);
        g_recorded++;
    }
    char root[GOLDEN_PATH_BYTES], path[GOLDEN_PATH_BYTES], file[64];
    int missing = 0;
    int ok = golden_root(root, sizeof root) && golden_join(file, sizeof file, sc->name, ".pam", "") &&
             golden_join(path, sizeof path, root, "tests/gpu/golden/", file) &&
             golden_pam_read(path, TARGET, TARGET, want, &missing);
    if (!ok) {
        if (missing && g_record) {
            printf("    no golden %s yet (record mode: not a failure)\n", path);
            return;
        }
        fprintf(stderr, "gpu_golden FAIL: golden %s %s\n", path, missing ? "missing" : "malformed");
        write_out(sc->name, ".actual.pam", got);
        check_status(1, 0, "golden readable", __LINE__);
        return;
    }
    g_compared++;
    d = golden_compare(want, got, TARGET, TARGET, sc->tol);
    printf("    vs golden %u px over, %u differ, max delta %u\n", d.count, d.nonzero, d.max_delta);
    if (d.count) {
        fprintf(stderr, "gpu_golden FAIL: %s: %u px over tolerance %u, first (%u, %u)\n", sc->name, d.count, sc->tol,
                d.first_x, d.first_y);
        write_out(sc->name, ".actual.pam", got);
        golden_diff_image(want, got, TARGET, TARGET, sc->tol, diff);
        write_out(sc->name, ".diff.pam", diff);
    }
    check_status(d.count ? 1 : 0, 0, "golden match", __LINE__);
}

/* One-time list + wait (setup uploads). 1 = done. */
static int run_list(Ctx *c, RhiftCommandList l)
{
    EXPECT(api->command_list_end(c->inst, l), RHIFT_OK);
    RhiftSubmitDesc sub;
    memset(&sub, 0, sizeof sub);
    sub.size = sizeof sub;
    sub.lists = &l;
    sub.list_count = 1;
    uint64_t serial = 0;
    RhiftStatus s = api->queue_submit(c->inst, c->q, &sub, &serial);
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) return 0;
    EXPECT(api->queue_wait(c->inst, c->dev, c->q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    return 1;
}

/* Textured scene objects (1.7b): layout `tex`, pipeline, quad, 4x4 texture + storage buffer uploaded by copies,
   uniform buffer with two blocks, NEAREST sampler, one bind group. */
static void setup_textured(Ctx *c, const Blob *blobs)
{
    RhiftDeviceCaps caps;
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(c->inst, c->dev, &caps), RHIFT_OK);
    uint32_t ua = caps.uniform_offset_align, sa = caps.storage_offset_align, pitch = caps.copy_row_pitch_align;
    if (pitch < TEX * 4) pitch = TEX * 4;
    EXPECT_TRUE(ua >= 1 && ua <= 256 && sa >= 4 && sa <= 256 && pitch <= 256);
    printf("  textured: uniform_offset_align %u, storage_offset_align %u, row pitch %u\n", ua, sa, pitch);
    c->dyn_offset = ua;

    RhiftLayoutBinding b[4];
    memset(b, 0, sizeof b);
    b[0].binding = GPU_SHADERS_TEX_TINT_BINDING; b[0].kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER;
    b[0].flags = RHIFT_BINDING_FLAG_DYNAMIC_OFFSET;
    b[1].binding = GPU_SHADERS_TEX_ADDS_BINDING; b[1].kind = RHIFT_BINDING_KIND_STORAGE_BUFFER;
    b[1].access = RHIFT_ACCESS_READ;
    b[2].binding = GPU_SHADERS_TEX_ALBEDO_BINDING; b[2].kind = RHIFT_BINDING_KIND_TEXTURE; b[2].shape = RHIFT_SHAPE_2D;
    b[2].texel = RHIFT_TEXEL_FLOAT; b[2].texel_components = 4;
    b[3].binding = GPU_SHADERS_TEX_NEAREST_BINDING; b[3].kind = RHIFT_BINDING_KIND_SAMPLER;
    RhiftLayoutSet set = { GPU_SHADERS_TEX_TINT_SET, 4, b, 0, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, NULL, &set, 1, 0 };
    EXPECT(api->pipeline_layout_create(c->inst, c->dev, &ld, &c->tex_layout), RHIFT_OK);

    RhiftVertexStream stream = { GPU_SHADERS_TEX_VS_VERTEX_STRIDE, 0, 0 };
    RhiftVertexAttr attrs[2] = {
        { GPU_SHADERS_TEX_VS_IN_POSITION_LOCATION, GPU_SHADERS_TEX_VS_IN_POSITION_SEMANTIC_INDEX,
          GPU_SHADERS_TEX_VS_IN_POSITION_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_TEX_VS_IN_POSITION_OFFSET, 0, 0 },
        { GPU_SHADERS_TEX_VS_IN_UV_LOCATION, GPU_SHADERS_TEX_VS_IN_UV_SEMANTIC_INDEX, GPU_SHADERS_TEX_VS_IN_UV_SEMANTIC,
          RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_TEX_VS_IN_UV_OFFSET, 0, 0 },
    };
    RhiftGraphicsPipelineDesc pd;
    memset(&pd, 0, sizeof pd);
    pd.size = sizeof pd;
    pd.layout = c->tex_layout;
    pd.vertex = shader(&blobs[2], GPU_SHADERS_BLOB_TEX_VS);
    pd.fragment = shader(&blobs[3], GPU_SHADERS_BLOB_TEX_PS);
    pd.streams = &stream;
    pd.stream_count = 1;
    pd.attrs = attrs;
    pd.attr_count = 2;
    pd.cull_mode = RHIFT_CULL_NONE;
    pd.front_face = RHIFT_FRONT_FACE_CW;
    pd.color_count = 1;
    pd.colors[0].format = RHIFT_FORMAT_RGBA8_UNORM;
    EXPECT(api->graphics_pipeline_create(c->inst, c->dev, &pd, &c->tex_pipe), RHIFT_OK);

    /* Quad: pixel corners -> NDC, uv 0..1 (v down = texture row 0 on top). */
    static const float q[6][4] = {
        { QUAD_MIN, QUAD_MIN, 0, 0 }, { QUAD_MAX, QUAD_MIN, 1, 0 }, { QUAD_MAX, QUAD_MAX, 1, 1 },
        { QUAD_MIN, QUAD_MIN, 0, 0 }, { QUAD_MAX, QUAD_MAX, 1, 1 }, { QUAD_MIN, QUAD_MAX, 0, 1 },
    };
    gpu_shaders_tex_vs_vertex verts[6];
    for (int i = 0; i < 6; i++) {
        verts[i].position[0] = q[i][0] / 32.0f - 1.0f;
        verts[i].position[1] = 1.0f - q[i][1] / 32.0f;
        verts[i].uv[0] = q[i][2];
        verts[i].uv[1] = q[i][3];
    }
    RhiftBufferDesc vbd = { sizeof vbd, RHIFT_BUFFER_USAGE_VERTEX, sizeof verts, RHIFT_MEMORY_UPLOAD, 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &vbd, &c->quad_vb), RHIFT_OK);
    EXPECT(api->buffer_write(c->inst, c->dev, c->quad_vb, 0, verts, sizeof verts), RHIFT_OK);

    /* Uniform buffer: block 0 = k_scale_bad, block 1 (dynamic offset ua) = k_scale. */
    RhiftBufferDesc ubd = { sizeof ubd, RHIFT_BUFFER_USAGE_UNIFORM, 2 * ua < 32 ? 32 : 2 * ua, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer ub = { 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &ubd, &ub), RHIFT_OK);
    EXPECT(api->buffer_write(c->inst, c->dev, ub, 0, k_scale_bad, sizeof k_scale_bad), RHIFT_OK);
    EXPECT(api->buffer_write(c->inst, c->dev, ub, ua, k_scale, sizeof k_scale), RHIFT_OK);

    /* Staging: texture rows at 0 (pitch), storage contents at TEX * pitch: k_add_bad at 0, the add at sa. */
    uint64_t sbase = (uint64_t)TEX * pitch;
    uint64_t sbytes = sa + 16;
    RhiftBufferDesc std = { sizeof std, RHIFT_BUFFER_USAGE_COPY_SRC, sbase + sbytes, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer staging = { 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &std, &staging), RHIFT_OK);
    uint8_t row[256];
    for (uint32_t j = 0; j < TEX; j++) {
        memset(row, 0, sizeof row);
        for (uint32_t i = 0; i < TEX; i++) texel(i, j, row + i * 4);
        EXPECT(api->buffer_write(c->inst, c->dev, staging, (uint64_t)j * pitch, row, TEX * 4), RHIFT_OK);
    }
    float add[4] = { 0.0f, 0.0f, (float)(ADD_BLUE / 255.0), 0.0f };
    for (uint32_t k = 0; k < sa; k += 16)
        EXPECT(api->buffer_write(c->inst, c->dev, staging, sbase + k, k_add_bad, sizeof k_add_bad), RHIFT_OK);
    EXPECT(api->buffer_write(c->inst, c->dev, staging, sbase + sa, add, sizeof add), RHIFT_OK);

    RhiftBufferDesc sbd = { sizeof sbd, RHIFT_BUFFER_USAGE_STORAGE | RHIFT_BUFFER_USAGE_COPY_DST, sbytes,
                            RHIFT_MEMORY_DEVICE, 0 };
    RhiftBuffer sb = { 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &sbd, &sb), RHIFT_OK);
    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.format = RHIFT_FORMAT_RGBA8_UNORM;
    td.usage = RHIFT_TEXTURE_USAGE_SAMPLED | RHIFT_TEXTURE_USAGE_COPY_DST;
    td.width = TEX;
    td.height = TEX;
    RhiftTexture tex = { 0 };
    EXPECT(api->texture_create(c->inst, c->dev, &td, &tex), RHIFT_OK);
    RhiftTextureViewDesc vd = { sizeof vd, 0, 0, 0, 0, 0 };
    RhiftTextureView view = { 0 };
    EXPECT(api->texture_view_create(c->inst, c->dev, tex, &vd, &view), RHIFT_OK);

    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    EXPECT(api->command_list_begin(c->inst, c->pool, &cd, &l), RHIFT_OK);
    RhiftBarrier bar = barrier(RHIFT_BARRIER_KIND_TEXTURE, tex.v, 0, RHIFT_ACCESS_BIT_COPY_DST);
    bar.flags = RHIFT_BARRIER_FLAG_DISCARD;
    EXPECT(api->cmd_barrier(c->inst, l, &bar, 1), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer_to_texture(c->inst, l, &(RhiftBufferTextureCopy){
            .size = sizeof(RhiftBufferTextureCopy), .texture = tex, .buffer = staging, .row_pitch = pitch }), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(c->inst, l, staging, sbase, sb, 0, sbytes), RHIFT_OK);
    RhiftBarrier after[2] = {
        barrier(RHIFT_BARRIER_KIND_TEXTURE, tex.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_SAMPLED),
        barrier(RHIFT_BARRIER_KIND_BUFFER, sb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_STORAGE_READ),
    };
    EXPECT(api->cmd_barrier(c->inst, l, after, 2), RHIFT_OK);
    run_list(c, l);

    RhiftSamplerDesc smd = { sizeof smd, 0, RHIFT_FILTER_NEAREST, RHIFT_FILTER_NEAREST, RHIFT_FILTER_NEAREST,
                             RHIFT_ADDRESS_CLAMP, RHIFT_ADDRESS_CLAMP, RHIFT_ADDRESS_CLAMP };
    RhiftSampler smp = { 0 };
    EXPECT(api->sampler_create(c->inst, c->dev, &smd, &smp), RHIFT_OK);
    RhiftBindEntry e[4];
    memset(e, 0, sizeof e);
    e[0].binding = GPU_SHADERS_TEX_TINT_BINDING; e[0].handle = ub.v; e[0].range = 16;
    e[1].binding = GPU_SHADERS_TEX_ADDS_BINDING; e[1].handle = sb.v; e[1].offset = sa; e[1].range = 16;
    e[2].binding = GPU_SHADERS_TEX_ALBEDO_BINDING; e[2].handle = view.v;
    e[3].binding = GPU_SHADERS_TEX_NEAREST_BINDING; e[3].handle = smp.v;
    RhiftBindGroupDesc gd = { sizeof gd, 0, c->tex_layout, GPU_SHADERS_TEX_TINT_SET, 4, e, 0 };
    EXPECT(api->bind_group_create(c->inst, c->dev, &gd, &c->group), RHIFT_OK);
    c->albedo = view;
    c->nearest = smp;
}

static RhiftPipeline make_pipeline_vs(Ctx *c, const Blob *vs, uint32_t vs_index, const Blob *ps, uint32_t cull,
                                      const RhiftColorTarget *target);

static RhiftPipeline make_pipeline(Ctx *c, const Blob *blobs, uint32_t cull, const RhiftColorTarget *target)
{
    return make_pipeline_vs(c, &blobs[0], GPU_SHADERS_BLOB_ATTR_VS, &blobs[1], cull, target);
}

/* attr_vs and ids_vs share the AttrIn stream (same locations / offsets / stride: asserted in test_device). */
static RhiftPipeline make_pipeline_vs(Ctx *c, const Blob *vs, uint32_t vs_index, const Blob *ps, uint32_t cull,
                                      const RhiftColorTarget *target)
{
    RhiftVertexStream stream = { GPU_SHADERS_ATTR_VS_VERTEX_STRIDE, 0, 0 };
    RhiftVertexAttr attrs[2] = {
        { GPU_SHADERS_ATTR_VS_IN_POSITION_LOCATION, GPU_SHADERS_ATTR_VS_IN_POSITION_SEMANTIC_INDEX,
          GPU_SHADERS_ATTR_VS_IN_POSITION_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_ATTR_VS_IN_POSITION_OFFSET,
          0, 0 },
        { GPU_SHADERS_ATTR_VS_IN_UV_LOCATION, GPU_SHADERS_ATTR_VS_IN_UV_SEMANTIC_INDEX, GPU_SHADERS_ATTR_VS_IN_UV_SEMANTIC,
          RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_ATTR_VS_IN_UV_OFFSET, 0, 0 },
    };
    RhiftGraphicsPipelineDesc pd;
    memset(&pd, 0, sizeof pd);
    pd.size = sizeof pd;
    pd.layout = c->layout;
    pd.vertex = shader(vs, vs_index);
    pd.fragment = shader(ps, GPU_SHADERS_BLOB_TRI_PS);
    pd.streams = &stream;
    pd.stream_count = 1;
    pd.attrs = attrs;
    pd.attr_count = 2;
    pd.cull_mode = cull;
    pd.front_face = RHIFT_FRONT_FACE_CW;
    pd.color_count = 1;
    pd.colors[0] = *target;
    RhiftPipeline p = { 0 };
    EXPECT(api->graphics_pipeline_create(c->inst, c->dev, &pd, &p), RHIFT_OK);
    return p;
}

/* ---- H.2f cover scene objects ---- */

/* Layout `tex` variants: `stages` on every binding; sampler_flags STATIC_SAMPLER (+ filter / address) or 0. */
static RhiftPipelineLayout tex_layout_variant(Ctx *c, uint32_t stages, uint32_t sampler_flags, uint32_t filter,
                                              uint32_t address)
{
    RhiftLayoutBinding b[4];
    memset(b, 0, sizeof b);
    b[0].binding = GPU_SHADERS_TEX_TINT_BINDING; b[0].kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER;
    b[0].flags = RHIFT_BINDING_FLAG_DYNAMIC_OFFSET;
    b[1].binding = GPU_SHADERS_TEX_ADDS_BINDING; b[1].kind = RHIFT_BINDING_KIND_STORAGE_BUFFER;
    b[1].access = RHIFT_ACCESS_READ;
    b[2].binding = GPU_SHADERS_TEX_ALBEDO_BINDING; b[2].kind = RHIFT_BINDING_KIND_TEXTURE; b[2].shape = RHIFT_SHAPE_2D;
    b[2].texel = RHIFT_TEXEL_FLOAT; b[2].texel_components = 4;
    b[3].binding = GPU_SHADERS_TEX_NEAREST_BINDING; b[3].kind = RHIFT_BINDING_KIND_SAMPLER;
    b[3].flags = sampler_flags; b[3].filter = filter; b[3].address = address;
    for (int i = 0; i < 4; i++) b[i].stages = stages;
    RhiftLayoutSet set = { GPU_SHADERS_TEX_TINT_SET, 4, b, 0, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, NULL, &set, 1, 0 };
    RhiftPipelineLayout l = { 0 };
    EXPECT(api->pipeline_layout_create(c->inst, c->dev, &ld, &l), RHIFT_OK);
    return l;
}

static RhiftPipeline tex_pipeline(Ctx *c, const Blob *blobs, RhiftPipelineLayout layout)
{
    RhiftVertexStream stream = { GPU_SHADERS_TEX_VS_VERTEX_STRIDE, 0, 0 };
    RhiftVertexAttr attrs[2] = {
        { GPU_SHADERS_TEX_VS_IN_POSITION_LOCATION, GPU_SHADERS_TEX_VS_IN_POSITION_SEMANTIC_INDEX,
          GPU_SHADERS_TEX_VS_IN_POSITION_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_TEX_VS_IN_POSITION_OFFSET, 0, 0 },
        { GPU_SHADERS_TEX_VS_IN_UV_LOCATION, GPU_SHADERS_TEX_VS_IN_UV_SEMANTIC_INDEX, GPU_SHADERS_TEX_VS_IN_UV_SEMANTIC,
          RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_TEX_VS_IN_UV_OFFSET, 0, 0 },
    };
    RhiftGraphicsPipelineDesc pd;
    memset(&pd, 0, sizeof pd);
    pd.size = sizeof pd;
    pd.layout = layout;
    pd.vertex = shader(&blobs[2], GPU_SHADERS_BLOB_TEX_VS);
    pd.fragment = shader(&blobs[3], GPU_SHADERS_BLOB_TEX_PS);
    pd.streams = &stream;
    pd.stream_count = 1;
    pd.attrs = attrs;
    pd.attr_count = 2;
    pd.cull_mode = RHIFT_CULL_NONE;
    pd.color_count = 1;
    pd.colors[0].format = RHIFT_FORMAT_RGBA8_UNORM;
    RhiftPipeline p = { 0 };
    EXPECT(api->graphics_pipeline_create(c->inst, c->dev, &pd, &p), RHIFT_OK);
    return p;
}

/* Cover groups: tint = ub block at the dynamic offset (scale 1), adds = zeros, the view, sampler (0 = static). */
static RhiftBindGroup tex_group(Ctx *c, RhiftPipelineLayout layout, RhiftBuffer ub, RhiftBuffer sb,
                                RhiftTextureView view, RhiftSampler smp)
{
    RhiftBindEntry e[4];
    memset(e, 0, sizeof e);
    e[0].binding = GPU_SHADERS_TEX_TINT_BINDING; e[0].handle = ub.v; e[0].range = 16;
    e[1].binding = GPU_SHADERS_TEX_ADDS_BINDING; e[1].handle = sb.v; e[1].range = 16;
    e[2].binding = GPU_SHADERS_TEX_ALBEDO_BINDING; e[2].handle = view.v;
    e[3].binding = GPU_SHADERS_TEX_NEAREST_BINDING; e[3].handle = smp.v;
    RhiftBindGroupDesc gd = { sizeof gd, 0, layout, GPU_SHADERS_TEX_TINT_SET, smp.v ? 4u : 3u, e, 0 };
    RhiftBindGroup g = { 0 };
    EXPECT(api->bind_group_create(c->inst, c->dev, &gd, &g), RHIFT_OK);
    return g;
}

static RhiftSampler make_sampler(Ctx *c, uint32_t filter, uint32_t address)
{
    RhiftSamplerDesc sd = { sizeof sd, 0, filter, filter, RHIFT_FILTER_NEAREST, address, address, address };
    RhiftSampler s = { 0 };
    EXPECT(api->sampler_create(c->inst, c->dev, &sd, &s), RHIFT_OK);
    return s;
}

static RhiftBuffer upload_buffer(Ctx *c, uint32_t usage, const void *data, uint64_t bytes)
{
    RhiftBufferDesc bd = { sizeof bd, usage, bytes, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer b = { 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &bd, &b), RHIFT_OK);
    EXPECT(api->buffer_write(c->inst, c->dev, b, 0, data, bytes), RHIFT_OK);
    return b;
}

static void ndc(double x, double y, float *out)
{
    out[0] = (float)(x / 32.0 - 1.0);
    out[1] = (float)(1.0 - y / 32.0);
}

/* Sampled textures (linear 4x4, mip chain 16x16 x 5) + their groups, samplers, static layouts, quad stream. */
static void setup_cover_textures(Ctx *c, const Blob *blobs)
{
    uint32_t ua = c->dyn_offset;
    /* Staging: lin rows at 0 (pitch 256), mip m at 4096 * (m + 1), zeros (storage source) at 4096 * 6. */
    RhiftBufferDesc std = { sizeof std, RHIFT_BUFFER_USAGE_COPY_SRC, 4096u * 7u, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer staging = { 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &std, &staging), RHIFT_OK);
    uint8_t row[MIP_TEX * 4];
    for (uint32_t j = 0; j < TEX; j++) {
        for (uint32_t i = 0; i < TEX; i++) {
            row[i * 4] = lin_r((int)i); row[i * 4 + 1] = lin_r((int)j); row[i * 4 + 2] = LIN_B; row[i * 4 + 3] = 255;
        }
        EXPECT(api->buffer_write(c->inst, c->dev, staging, (uint64_t)j * PITCH, row, TEX * 4), RHIFT_OK);
    }
    for (uint32_t m = 0; m < MIPS; m++) {
        uint32_t n = MIP_TEX >> m;
        for (uint32_t i = 0; i < n; i++) memcpy(row + i * 4, k_mip_rgba[m], 4);
        for (uint32_t y = 0; y < n; y++)
            EXPECT(api->buffer_write(c->inst, c->dev, staging, 4096ull * (m + 1) + (uint64_t)y * PITCH, row, n * 4),
                   RHIFT_OK);
    }
    static const uint8_t zeros[256] = { 0 };
    EXPECT(api->buffer_write(c->inst, c->dev, staging, 4096ull * 6, zeros, sizeof zeros), RHIFT_OK);

    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.format = RHIFT_FORMAT_RGBA8_UNORM;
    td.usage = RHIFT_TEXTURE_USAGE_SAMPLED | RHIFT_TEXTURE_USAGE_COPY_DST;
    td.width = TEX;
    td.height = TEX;
    RhiftTexture lin = { 0 }, mip = { 0 };
    EXPECT(api->texture_create(c->inst, c->dev, &td, &lin), RHIFT_OK);
    td.width = MIP_TEX;
    td.height = MIP_TEX;
    td.mip_count = MIPS;
    EXPECT(api->texture_create(c->inst, c->dev, &td, &mip), RHIFT_OK);
    RhiftBufferDesc sbd = { sizeof sbd, RHIFT_BUFFER_USAGE_STORAGE | RHIFT_BUFFER_USAGE_COPY_DST, 16,
                            RHIFT_MEMORY_DEVICE, 0 };
    RhiftBuffer sb = { 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &sbd, &sb), RHIFT_OK);

    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    EXPECT(api->command_list_begin(c->inst, c->pool, &cd, &l), RHIFT_OK);
    RhiftBarrier in[3] = { barrier(RHIFT_BARRIER_KIND_TEXTURE, lin.v, 0, RHIFT_ACCESS_BIT_COPY_DST),
                           barrier(RHIFT_BARRIER_KIND_TEXTURE, mip.v, 0, RHIFT_ACCESS_BIT_COPY_DST),
                           barrier(RHIFT_BARRIER_KIND_BUFFER, sb.v, 0, RHIFT_ACCESS_BIT_COPY_DST) };
    in[0].flags = in[1].flags = RHIFT_BARRIER_FLAG_DISCARD;
    EXPECT(api->cmd_barrier(c->inst, l, in, 3), RHIFT_OK);
    RhiftBufferTextureCopy cp;
    memset(&cp, 0, sizeof cp);
    cp.size = sizeof cp;
    cp.texture = lin;
    cp.buffer = staging;
    cp.row_pitch = PITCH;
    EXPECT(api->cmd_copy_buffer_to_texture(c->inst, l, &cp), RHIFT_OK);
    cp.texture = mip;
    for (uint32_t m = 0; m < MIPS; m++) {
        cp.mip = m;
        cp.offset = 4096ull * (m + 1);
        EXPECT(api->cmd_copy_buffer_to_texture(c->inst, l, &cp), RHIFT_OK);
    }
    EXPECT(api->cmd_copy_buffer(c->inst, l, staging, 4096ull * 6, sb, 0, 16), RHIFT_OK);
    RhiftBarrier out[3] = {
        barrier(RHIFT_BARRIER_KIND_TEXTURE, lin.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_SAMPLED),
        barrier(RHIFT_BARRIER_KIND_TEXTURE, mip.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_SAMPLED),
        barrier(RHIFT_BARRIER_KIND_BUFFER, sb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_STORAGE_READ),
    };
    EXPECT(api->cmd_barrier(c->inst, l, out, 3), RHIFT_OK);
    run_list(c, l);

    /* Uniform: block at the dynamic offset = scale 1 (block 0 = 0: a missed offset blacks the quads out). */
    static const float one[4] = { 1, 1, 1, 1 };
    RhiftBufferDesc ubd = { sizeof ubd, RHIFT_BUFFER_USAGE_UNIFORM, 2 * ua < 32 ? 32 : 2 * ua, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer ub = { 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &ubd, &ub), RHIFT_OK);
    EXPECT(api->buffer_write(c->inst, c->dev, ub, 0, k_scale_bad, sizeof k_scale_bad), RHIFT_OK);
    EXPECT(api->buffer_write(c->inst, c->dev, ub, ua, one, sizeof one), RHIFT_OK);

    RhiftTextureViewDesc vd = { sizeof vd, 0, 0, 0, 0, 0 };
    RhiftTextureView lin_view = { 0 }, mip_view = { 0 }, mip_view2 = { 0 };
    EXPECT(api->texture_view_create(c->inst, c->dev, lin, &vd, &lin_view), RHIFT_OK);
    EXPECT(api->texture_view_create(c->inst, c->dev, mip, &vd, &mip_view), RHIFT_OK);
    vd.mip_base = 2;
    EXPECT(api->texture_view_create(c->inst, c->dev, mip, &vd, &mip_view2), RHIFT_OK);
    RhiftSampler s_lin = make_sampler(c, RHIFT_FILTER_LINEAR, RHIFT_ADDRESS_CLAMP);
    RhiftSampler s_wrap = make_sampler(c, RHIFT_FILTER_NEAREST, RHIFT_ADDRESS_WRAP);
    RhiftSampler s_mirror = make_sampler(c, RHIFT_FILTER_NEAREST, RHIFT_ADDRESS_MIRROR);
    c->cover_ub = ub;
    c->cover_sb = sb;
    c->lin_view = lin_view;
    c->s_lin = s_lin;
    c->g_lin = tex_group(c, c->tex_layout, ub, sb, lin_view, s_lin);
    c->g_wrap = tex_group(c, c->tex_layout, ub, sb, lin_view, s_wrap);
    c->g_mirror = tex_group(c, c->tex_layout, ub, sb, lin_view, s_mirror);
    c->g_mip = tex_group(c, c->tex_layout, ub, sb, mip_view, c->nearest);
    c->g_mip2 = tex_group(c, c->tex_layout, ub, sb, mip_view2, c->nearest);

    static const uint32_t st_filter[3] = { RHIFT_FILTER_LINEAR, RHIFT_FILTER_NEAREST, RHIFT_FILTER_NEAREST };
    static const uint32_t st_address[3] = { RHIFT_ADDRESS_CLAMP, RHIFT_ADDRESS_WRAP, RHIFT_ADDRESS_MIRROR };
    for (int i = 0; i < 3; i++) {
        RhiftPipelineLayout sl = tex_layout_variant(c, 0, RHIFT_BINDING_FLAG_STATIC_SAMPLER, st_filter[i], st_address[i]);
        c->st_pipe[i] = tex_pipeline(c, blobs, sl);
        c->st_group[i] = tex_group(c, sl, ub, sb, lin_view, (RhiftSampler){ 0 });
    }

    gpu_shaders_tex_vs_vertex v[Q_COUNT * 6];
    for (int q = 0; q < Q_COUNT; q++) {
        const Quad *k = &k_quads[q];
        const double corner[6][2] = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, 0 }, { 1, 1 }, { 0, 1 } };
        for (int i = 0; i < 6; i++) {
            double fx = corner[i][0], fy = corner[i][1];
            ndc(k->x0 + (k->x1 - k->x0) * fx, k->y0 + (k->y1 - k->y0) * fy, v[q * 6 + i].position);
            v[q * 6 + i].uv[0] = (float)(k->u0 + (k->u1 - k->u0) * fx);
            v[q * 6 + i].uv[1] = (float)(k->v0 + (k->v1 - k->v0) * fy);
        }
    }
    c->cover_vb = upload_buffer(c, RHIFT_BUFFER_USAGE_VERTEX, v, sizeof v);
}

static RhiftTexture target_texture(Ctx *c, uint32_t flags, const float *clear, uint32_t view_format,
                                   RhiftTextureView *view)
{
    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.format = RHIFT_FORMAT_RGBA8_UNORM;
    td.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT | RHIFT_TEXTURE_USAGE_COPY_SRC;
    td.width = TARGET;
    td.height = TARGET;
    td.flags = flags;
    memcpy(td.clear_color, clear, sizeof td.clear_color);
    td.view_formats[0] = view_format;
    RhiftTexture t = { 0 };
    EXPECT(api->texture_create(c->inst, c->dev, &td, &t), RHIFT_OK);
    RhiftTextureViewDesc vd = { sizeof vd, 0, view_format, 0, 0, 0 };
    EXPECT(api->texture_view_create(c->inst, c->dev, t, &vd, view), RHIFT_OK);
    return t;
}

/* Blend-op pipelines + bands, MRT (pipeline, target 1, readback 1), instancing, clear_cast target. */
static void setup_cover(Ctx *c, const Blob *blobs)
{
    for (uint32_t i = 0; i < OPS; i++) c->ops[i] = make_pipeline(c, blobs, RHIFT_CULL_NONE, &k_ops[i]);
    gpu_shaders_attr_vs_vertex rects[OPS * 6];
    memset(rects, 0, sizeof rects);
    for (uint32_t i = 0; i < OPS; i++) {
        const double x[6] = { BAND_X0(i), BAND_X1(i), BAND_X1(i), BAND_X0(i), BAND_X1(i), BAND_X0(i) };
        const double y[6] = { BAND_Y0, BAND_Y0, BAND_Y1, BAND_Y0, BAND_Y1, BAND_Y1 };
        for (int k = 0; k < 6; k++) ndc(x[k], y[k], rects[i * 6 + k].position);
    }
    c->rect_vb = upload_buffer(c, RHIFT_BUFFER_USAGE_VERTEX, rects, sizeof rects);

    /* MRT: per-target blend needs caps INDEPENDENT_BLEND (WARP, lavapipe, the 5090 all have it). */
    RhiftDeviceCaps caps;
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(c->inst, c->dev, &caps), RHIFT_OK);
    EXPECT_TRUE(caps.flags & RHIFT_CAPS_FLAG_INDEPENDENT_BLEND);
    EXPECT_TRUE(caps.max_color_attachments >= 2);
    c->tex1 = target_texture(c, RHIFT_TEXTURE_FLAG_CLEAR_VALUE, k_mrt1_clear, 0, &c->view1);
    RhiftBufferDesc rd = { sizeof rd, RHIFT_BUFFER_USAGE_COPY_DST, PITCH * TARGET, RHIFT_MEMORY_READBACK, 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &rd, &c->rb1), RHIFT_OK);
    void *m1 = NULL;
    EXPECT(api->buffer_map(c->inst, c->dev, c->rb1, &m1), RHIFT_OK);
    c->mapped1 = (const uint8_t *)m1;
    RhiftVertexStream stream = { GPU_SHADERS_ATTR_VS_VERTEX_STRIDE, 0, 0 };
    RhiftVertexAttr attrs[3] = {
        { GPU_SHADERS_ATTR_VS_IN_POSITION_LOCATION, GPU_SHADERS_ATTR_VS_IN_POSITION_SEMANTIC_INDEX,
          GPU_SHADERS_ATTR_VS_IN_POSITION_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_ATTR_VS_IN_POSITION_OFFSET,
          0, 0 },
        { GPU_SHADERS_ATTR_VS_IN_UV_LOCATION, GPU_SHADERS_ATTR_VS_IN_UV_SEMANTIC_INDEX, GPU_SHADERS_ATTR_VS_IN_UV_SEMANTIC,
          RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_ATTR_VS_IN_UV_OFFSET, 0, 0 },
        { 0 },
    };
    RhiftGraphicsPipelineDesc pd;
    memset(&pd, 0, sizeof pd);
    pd.size = sizeof pd;
    pd.layout = c->layout;
    pd.vertex = shader(&blobs[0], GPU_SHADERS_BLOB_ATTR_VS);
    pd.fragment = shader(&blobs[7], GPU_SHADERS_BLOB_MRT_PS);
    pd.streams = &stream;
    pd.stream_count = 1;
    pd.attrs = attrs;
    pd.attr_count = 2;
    pd.cull_mode = RHIFT_CULL_NONE;
    pd.front_face = RHIFT_FRONT_FACE_CW;
    pd.color_count = 2;
    pd.colors[0] = (RhiftColorTarget)CT(RHIFT_BLEND_NONE, 0, 0, 0, 0, 0, 0, 0);
    pd.colors[1] = (RhiftColorTarget)CT(RHIFT_BLEND_CUSTOM, BF(ONE), BF(ONE), BO(ADD), BF(ONE), BF(ONE), BO(ADD), 0);
    EXPECT(api->graphics_pipeline_create(c->inst, c->dev, &pd, &c->mrt), RHIFT_OK);

    /* Instancing: stream 0 per vertex (position), stream 1 per instance (shift + colour). */
    typedef struct InstElem { float shift[2]; float color[4]; } InstElem;
    /* H.3i: the split-stream literals (the generated inst_vs layout is one interleaved stream), checked against
       InstElem and the generated offsets' deltas: stream 0 = float2 position, stream 1 = InstElem. */
#define INST_POS_STRIDE 8u
#define INST_SHIFT_OFF 0u
#define INST_COLOR_OFF 8u
    _Static_assert(INST_POS_STRIDE == sizeof(float[2]) &&
                   INST_POS_STRIDE == GPU_SHADERS_INST_VS_IN_SHIFT_OFFSET - GPU_SHADERS_INST_VS_IN_POSITION_OFFSET,
                   "instanced stream 0 stride = the float2 position");
    _Static_assert(INST_SHIFT_OFF == offsetof(InstElem, shift) && INST_COLOR_OFF == offsetof(InstElem, color),
                   "instanced stream 1 attr offsets = InstElem fields");
    _Static_assert(INST_COLOR_OFF - INST_SHIFT_OFF ==
                       GPU_SHADERS_INST_VS_IN_COLOR_OFFSET - GPU_SHADERS_INST_VS_IN_SHIFT_OFFSET,
                   "instanced stream 1 shift -> color distance = inst_vs layout's");
    RhiftVertexStream streams[2] = { { INST_POS_STRIDE, 0, 0 }, { sizeof(InstElem), 1, 0 } };
    RhiftVertexAttr iattrs[3] = {
        { GPU_SHADERS_INST_VS_IN_POSITION_LOCATION, GPU_SHADERS_INST_VS_IN_POSITION_SEMANTIC_INDEX,
          GPU_SHADERS_INST_VS_IN_POSITION_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X2, 0, 0, 0 },
        { GPU_SHADERS_INST_VS_IN_SHIFT_LOCATION, GPU_SHADERS_INST_VS_IN_SHIFT_SEMANTIC_INDEX,
          GPU_SHADERS_INST_VS_IN_SHIFT_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X2, INST_SHIFT_OFF, 1, 0 },
        { GPU_SHADERS_INST_VS_IN_COLOR_LOCATION, GPU_SHADERS_INST_VS_IN_COLOR_SEMANTIC_INDEX,
          GPU_SHADERS_INST_VS_IN_COLOR_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X4, INST_COLOR_OFF, 1, 0 },
    };
    pd.vertex = shader(&blobs[5], GPU_SHADERS_BLOB_INST_VS);
    pd.fragment = shader(&blobs[6], GPU_SHADERS_BLOB_INST_PS);
    pd.streams = streams;
    pd.stream_count = 2;
    pd.attrs = iattrs;
    pd.attr_count = 3;
    pd.color_count = 1;
    memset(&pd.colors[1], 0, sizeof pd.colors[1]);
    EXPECT(api->graphics_pipeline_create(c->inst, c->dev, &pd, &c->inst_pipe), RHIFT_OK);
    float tri[3][2];
    for (int k = 0; k < 3; k++) ndc(k_inst_tri[k].x, k_inst_tri[k].y, tri[k]);
    c->inst_vb[0] = upload_buffer(c, RHIFT_BUFFER_USAGE_VERTEX, tri, sizeof tri);
    InstElem ie[INST_FIRST + INST_COUNT];
    for (uint32_t j = 0; j < INST_FIRST + INST_COUNT; j++) { /* junk below first_instance: off-screen magenta */
        ie[j].shift[0] = 8.0f; ie[j].shift[1] = 8.0f;
        ie[j].color[0] = 1; ie[j].color[1] = 0; ie[j].color[2] = 1; ie[j].color[3] = 1;
    }
    for (uint32_t j = 0; j < INST_COUNT; j++) {
        InstElem *e = &ie[INST_FIRST + j];
        e->shift[0] = (float)(k_inst_shift_px[j][0] / 32.0);
        e->shift[1] = (float)(-k_inst_shift_px[j][1] / 32.0);
        for (int i = 0; i < 4; i++) e->color[i] = k_inst_rgba[j][i] / 255.0f;
    }
    c->inst_vb[1] = upload_buffer(c, RHIFT_BUFFER_USAGE_VERTEX, ie, sizeof ie);

    /* clear_cast: castable UNORM texture with a clear value (the linear decode of the clear bytes), SRGB view. */
    c->cast_tex = target_texture(c, RHIFT_TEXTURE_FLAG_CLEAR_VALUE, k_srgb_clear, RHIFT_FORMAT_RGBA8_SRGB, &c->cast_view);
    setup_cover_textures(c, blobs);
}

/* srgb_view scene: make the castable texture + its SRGB view / pipeline the current target (call again to undo). */
static void swap_srgb(Ctx *c)
{
    RhiftTexture t = c->tex; c->tex = c->srgb_tex; c->srgb_tex = t;
    RhiftTextureView v = c->view; c->view = c->srgb_view; c->srgb_view = v;
    RhiftPipeline p = c->cull; c->cull = c->srgb_cull; c->srgb_cull = p;
    uint32_t a = c->tex_access; c->tex_access = c->srgb_access; c->srgb_access = a;
    const float *f = c->clear; c->clear = c->srgb_clear; c->srgb_clear = f;
    f = c->tri; c->tri = c->srgb_tri; c->srgb_tri = f;
}

/* H.1 B3: buffers rewritten between draws of one list, same pipeline + group (no re-bind). Draw 1 (left half of the
   quad) reads tint A / add A; copies then write tint B = 0 / add B = k_vol_b into the same DEVICE buffers; draw 2
   (right half) must read B. D3D12 root signature 1.1 defaults CBV / SRV data to STATIC_WHILE_SET_AT_EXECUTE, which
   lets a driver keep A for draw 2; the backend marks them DATA_VOLATILE. */
static const uint8_t k_vol_b[4] = { 10, 20, 30, 255 };

static void test_volatile(Ctx *c)
{
    const uint64_t ub_bytes = 256;
    RhiftBufferDesc ubd = { sizeof ubd, RHIFT_BUFFER_USAGE_UNIFORM | RHIFT_BUFFER_USAGE_COPY_DST, ub_bytes,
                            RHIFT_MEMORY_DEVICE, 0 };
    RhiftBufferDesc sbd = { sizeof sbd, RHIFT_BUFFER_USAGE_STORAGE | RHIFT_BUFFER_USAGE_COPY_DST, 16,
                            RHIFT_MEMORY_DEVICE, 0 };
    RhiftBufferDesc std = { sizeof std, RHIFT_BUFFER_USAGE_COPY_SRC, 64, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer ub = { 0 }, sb = { 0 }, staging = { 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &ubd, &ub), RHIFT_OK);
    EXPECT(api->buffer_create(c->inst, c->dev, &sbd, &sb), RHIFT_OK);
    EXPECT(api->buffer_create(c->inst, c->dev, &std, &staging), RHIFT_OK);
    /* staging: [0] tint A, [16] add A, [32] tint B, [48] add B */
    float vals[4][4] = { { 0 } };
    memcpy(vals[0], k_scale, sizeof vals[0]);
    vals[1][2] = (float)(ADD_BLUE / 255.0);
    for (int i = 0; i < 4; i++) vals[3][i] = (float)(k_vol_b[i] / 255.0);
    EXPECT(api->buffer_write(c->inst, c->dev, staging, 0, vals, sizeof vals), RHIFT_OK);

    RhiftBindEntry e[4];
    memset(e, 0, sizeof e);
    e[0].binding = GPU_SHADERS_TEX_TINT_BINDING; e[0].handle = ub.v; e[0].range = 16;
    e[1].binding = GPU_SHADERS_TEX_ADDS_BINDING; e[1].handle = sb.v; e[1].range = 16;
    e[2].binding = GPU_SHADERS_TEX_ALBEDO_BINDING; e[2].handle = c->albedo.v;
    e[3].binding = GPU_SHADERS_TEX_NEAREST_BINDING; e[3].handle = c->nearest.v;
    RhiftBindGroupDesc gd = { sizeof gd, 0, c->tex_layout, GPU_SHADERS_TEX_TINT_SET, 4, e, 0 };
    RhiftBindGroup group = { 0 };
    EXPECT(api->bind_group_create(c->inst, c->dev, &gd, &group), RHIFT_OK);

    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    EXPECT(api->command_list_begin(c->inst, c->pool, &cd, &l), RHIFT_OK);
    RhiftBarrier b[2] = { barrier(RHIFT_BARRIER_KIND_BUFFER, ub.v, 0, RHIFT_ACCESS_BIT_COPY_DST),
                          barrier(RHIFT_BARRIER_KIND_BUFFER, sb.v, 0, RHIFT_ACCESS_BIT_COPY_DST) };
    EXPECT(api->cmd_barrier(c->inst, l, b, 2), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(c->inst, l, staging, 0, ub, 0, 16), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(c->inst, l, staging, 16, sb, 0, 16), RHIFT_OK);
    b[0] = barrier(RHIFT_BARRIER_KIND_BUFFER, ub.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_UNIFORM);
    b[1] = barrier(RHIFT_BARRIER_KIND_BUFFER, sb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_STORAGE_READ);
    RhiftBarrier tb = barrier(RHIFT_BARRIER_KIND_TEXTURE, c->tex.v, c->tex_access, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
    tb.flags = RHIFT_BARRIER_FLAG_DISCARD;
    RhiftBarrier all[3] = { b[0], b[1], tb };
    EXPECT(api->cmd_barrier(c->inst, l, all, 3), RHIFT_OK);

    RhiftColorAttachment ca;
    memset(&ca, 0, sizeof ca);
    ca.view = c->view;
    ca.load_op = RHIFT_LOAD_OP_CLEAR;
    ca.store_op = RHIFT_STORE_OP_STORE;
    memcpy(ca.clear, c->clear, sizeof ca.clear);
    RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, TARGET, TARGET }, &ca, 1, 0 };
    EXPECT(api->cmd_begin_rendering(c->inst, l, &rdesc), RHIFT_OK);
    uint64_t off = 0;
    uint32_t dyn = 0;
    const uint32_t mid = (QUAD_MIN + QUAD_MAX) / 2;
    RhiftRect2D left = { 0, 0, mid, TARGET }, right = { mid, 0, TARGET - mid, TARGET };
    EXPECT(api->cmd_set_pipeline(c->inst, l, c->tex_pipe), RHIFT_OK);
    EXPECT(api->cmd_bind_vertex_buffers(c->inst, l, 0, 1, &c->quad_vb, &off), RHIFT_OK);
    EXPECT(api->cmd_bind_group(c->inst, l, 0, group, 1, &dyn), RHIFT_OK);
    EXPECT(api->cmd_set_scissor(c->inst, l, &left), RHIFT_OK);
    EXPECT(api->cmd_draw(c->inst, l, 6, 1, 0, 0), RHIFT_OK);
    EXPECT(api->cmd_end_rendering(c->inst, l), RHIFT_OK);

    b[0] = barrier(RHIFT_BARRIER_KIND_BUFFER, ub.v, RHIFT_ACCESS_BIT_UNIFORM, RHIFT_ACCESS_BIT_COPY_DST);
    b[1] = barrier(RHIFT_BARRIER_KIND_BUFFER, sb.v, RHIFT_ACCESS_BIT_STORAGE_READ, RHIFT_ACCESS_BIT_COPY_DST);
    EXPECT(api->cmd_barrier(c->inst, l, b, 2), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(c->inst, l, staging, 32, ub, 0, 16), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(c->inst, l, staging, 48, sb, 0, 16), RHIFT_OK);
    b[0] = barrier(RHIFT_BARRIER_KIND_BUFFER, ub.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_UNIFORM);
    b[1] = barrier(RHIFT_BARRIER_KIND_BUFFER, sb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_STORAGE_READ);
    EXPECT(api->cmd_barrier(c->inst, l, b, 2), RHIFT_OK);

    ca.load_op = RHIFT_LOAD_OP_LOAD;
    EXPECT(api->cmd_begin_rendering(c->inst, l, &rdesc), RHIFT_OK);
    EXPECT(api->cmd_set_scissor(c->inst, l, &right), RHIFT_OK);
    EXPECT(api->cmd_draw(c->inst, l, 6, 1, 0, 0), RHIFT_OK); /* same pipeline + group: no re-bind */
    EXPECT(api->cmd_end_rendering(c->inst, l), RHIFT_OK);

    tb = barrier(RHIFT_BARRIER_KIND_TEXTURE, c->tex.v, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
    EXPECT(api->cmd_barrier(c->inst, l, &tb, 1), RHIFT_OK);
    c->tex_access = RHIFT_ACCESS_BIT_COPY_SRC;
    RhiftBarrier rb = barrier(RHIFT_BARRIER_KIND_BUFFER, c->rb.v, RHIFT_ACCESS_BIT_HOST_READ, RHIFT_ACCESS_BIT_COPY_DST);
    EXPECT(api->cmd_barrier(c->inst, l, &rb, 1), RHIFT_OK);
    EXPECT(api->cmd_copy_texture_to_buffer(c->inst, l, &(RhiftBufferTextureCopy){
            .size = sizeof(RhiftBufferTextureCopy), .texture = c->tex, .buffer = c->rb, .row_pitch = PITCH }), RHIFT_OK);
    rb = barrier(RHIFT_BARRIER_KIND_BUFFER, c->rb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
    EXPECT(api->cmd_barrier(c->inst, l, &rb, 1), RHIFT_OK);
    if (!run_list(c, l) || !c->mapped) return;

    static uint8_t want[IMG_BYTES];
    analytic(SCENE_TEXTURED, want);
    int bad = 0, first_x = -1, first_y = -1;
    for (uint32_t y = 0; y < TARGET; y++) {
        for (uint32_t x = 0; x < TARGET; x++) {
            const uint8_t *got = c->mapped + (size_t)y * PITCH + x * 4;
            const uint8_t *exp = want + ((size_t)y * TARGET + x) * 4;
            if (x >= mid && x >= QUAD_MIN && x < QUAD_MAX && y >= QUAD_MIN && y < QUAD_MAX) exp = k_vol_b;
            if (memcmp(got, exp, 4)) {
                if (!bad) { first_x = (int)x; first_y = (int)y; }
                bad++;
            }
        }
    }
    if (bad) {
        const uint8_t *g = c->mapped + (size_t)first_y * PITCH + first_x * 4;
        printf("    volatile: %d bad pixels, first (%d,%d) = %u %u %u %u\n", bad, first_x, first_y, g[0], g[1], g[2],
               g[3]);
    }
    check_status(bad, 0, "volatile: buffers rewritten between draws read fresh (no re-bind)", __LINE__);
}

/* H.1 B10: out-of-range R32_UINT clears are canonicalized by the core (rhift.h RhiftColorAttachment): saturate at
   4294967040, NaN / negative -> 0, truncate. Before, NVIDIA D3D12 wrapped 5e9 to 0x2A05F200 where WARP clamped to
   0xFFFFFFFF. The texture's clear value (5e9) is canonicalized too, so the four saturating clears raise no D3D12
   clear-value mismatch WARNING. One list: per case clear a 4x4 target, copy it to its own readback slot. */
static float f32_bits(uint32_t u)
{
    float f;
    memcpy(&f, &u, sizeof f);
    return f;
}

static void test_uint_clear_range(Ctx *c, int debug)
{
    enum { CASES = 7, SAT = 4, SLOT = 1024 };
    const float clear[CASES] = { 5e9f, f32_bits(0x7F800000u) /* +inf */, 4294967296.0f, 4294967040.0f,
                                 f32_bits(0x7FC00000u) /* NaN */, f32_bits(0xFF800000u) /* -inf */, 3.99f };
    static const uint32_t want[CASES] = { 0xFFFFFF00u, 0xFFFFFF00u, 0xFFFFFF00u, 0xFFFFFF00u, 0u, 0u, 3u };
    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.flags = RHIFT_TEXTURE_FLAG_CLEAR_VALUE;
    td.format = RHIFT_FORMAT_R32_UINT;
    td.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT | RHIFT_TEXTURE_USAGE_COPY_SRC;
    td.width = 4;
    td.height = 4;
    td.clear_color[0] = 5e9f;
    RhiftTexture tex = { 0 };
    EXPECT(api->texture_create(c->inst, c->dev, &td, &tex), RHIFT_OK);
    RhiftTextureViewDesc vd = { sizeof vd, 0, 0, 0, 0, 0 };
    RhiftTextureView view = { 0 };
    EXPECT(api->texture_view_create(c->inst, c->dev, tex, &vd, &view), RHIFT_OK);
    RhiftBufferDesc rd = { sizeof rd, RHIFT_BUFFER_USAGE_COPY_DST, CASES * SLOT, RHIFT_MEMORY_READBACK, 0 };
    RhiftBuffer rb = { 0 };
    EXPECT(api->buffer_create(c->inst, c->dev, &rd, &rb), RHIFT_OK);
    void *mapped = NULL;
    EXPECT(api->buffer_map(c->inst, c->dev, rb, &mapped), RHIFT_OK);

    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    EXPECT(api->command_list_begin(c->inst, c->pool, &cd, &l), RHIFT_OK);
    int e, w0, w1 = 0;
    gpu_log_counts(&e, &w0);
    for (uint32_t k = 0; k < CASES; k++) {
        RhiftBarrier b = barrier(RHIFT_BARRIER_KIND_TEXTURE, tex.v, k ? RHIFT_ACCESS_BIT_COPY_SRC : 0,
                                 RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
        b.flags = RHIFT_BARRIER_FLAG_DISCARD;
        EXPECT(api->cmd_barrier(c->inst, l, &b, 1), RHIFT_OK);
        RhiftColorAttachment ca;
        memset(&ca, 0, sizeof ca);
        ca.view = view;
        ca.load_op = RHIFT_LOAD_OP_CLEAR;
        ca.store_op = RHIFT_STORE_OP_STORE;
        ca.clear[0] = clear[k];
        RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, 4, 4 }, &ca, 1, 0 };
        EXPECT(api->cmd_begin_rendering(c->inst, l, &rdesc), RHIFT_OK);
        EXPECT(api->cmd_end_rendering(c->inst, l), RHIFT_OK);
        if (k + 1 == SAT) gpu_log_counts(&e, &w1);
        b = barrier(RHIFT_BARRIER_KIND_TEXTURE, tex.v, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
        EXPECT(api->cmd_barrier(c->inst, l, &b, 1), RHIFT_OK);
        RhiftBufferTextureCopy cp;
        memset(&cp, 0, sizeof cp);
        cp.size = sizeof cp;
        cp.texture = tex;
        cp.buffer = rb;
        cp.row_pitch = PITCH;
        cp.offset = (uint64_t)k * SLOT;
        EXPECT(api->cmd_copy_texture_to_buffer(c->inst, l, &cp), RHIFT_OK);
    }
    if (debug) check_status(w1 - w0, 0, "uint clear: saturating clears match the canonical clear value", __LINE__);
    RhiftBarrier hb = barrier(RHIFT_BARRIER_KIND_BUFFER, rb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
    EXPECT(api->cmd_barrier(c->inst, l, &hb, 1), RHIFT_OK);
    if (!run_list(c, l) || !mapped) return;
    for (uint32_t k = 0; k < CASES; k++) {
        int bad = 0;
        uint32_t got = 0;
        for (uint32_t y = 0; y < 4; y++) {
            for (uint32_t x = 0; x < 4; x++) {
                memcpy(&got, (const uint8_t *)mapped + k * SLOT + y * PITCH + x * 4, 4);
                if (got != want[k]) bad++;
            }
        }
        if (bad) printf("    uint clear case %u: got 0x%08X want 0x%08X\n", k, got, want[k]);
        check_status(bad, 0, "uint clear: canonical value in every texel", __LINE__);
    }
    EXPECT(api->texture_destroy(c->inst, c->dev, tex), RHIFT_OK);
    EXPECT(api->buffer_destroy(c->inst, c->dev, rb), RHIFT_OK);
}

/* 1 = scenes ran, 0 = backend cannot record yet (SKIP printed). */
/* ---- H.2a (R155): multi-threaded pools ---- */

enum { MT_THREADS = 2, MT_LISTS = 1000, MT_WAIT_EVERY = 16 };

/* One worker: its own pool (created on its thread), target + readback. EXPECT is not thread-safe, so the worker only
   counts failures (first failing step kept); main checks after the join. */
typedef struct MtWorker {
    Ctx *c;
    RhiftTexture tex;
    RhiftTextureView view;
    RhiftBuffer rb;
    const uint8_t *mapped;
    int lists, bad, first_bad_step;
    RhiftStatus first_bad;
} MtWorker;

static void mt_fail(MtWorker *w, int step, RhiftStatus s)
{
    if (s == RHIFT_OK) return;
    if (!w->bad++) {
        w->first_bad_step = step;
        w->first_bad = s;
    }
}

static void mt_main(void *p)
{
    MtWorker *w = (MtWorker *)p;
    Ctx *c = w->c;
    RhiftCommandPool pool = { 0 };
    RhiftStatus s = api->command_pool_create(c->inst, c->dev, &g_pool_desc, &pool);
    mt_fail(w, 1, s);
    if (s != RHIFT_OK) return;
    uint32_t access = 0;
    uint64_t serial = 0;
    uint64_t off = 0;
    for (int i = 0; i < MT_LISTS; i++) {
        RhiftCommandListDesc cd = { sizeof cd, 0 };
        RhiftCommandList l = { 0 };
        s = api->command_list_begin(c->inst, pool, &cd, &l);
        mt_fail(w, 2, s);
        if (s != RHIFT_OK) break;
        RhiftBarrier b = barrier(RHIFT_BARRIER_KIND_TEXTURE, w->tex.v, access, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
        b.flags = RHIFT_BARRIER_FLAG_DISCARD;
        mt_fail(w, 3, api->cmd_barrier(c->inst, l, &b, 1));
        RhiftColorAttachment ca;
        memset(&ca, 0, sizeof ca);
        ca.view = w->view;
        ca.load_op = RHIFT_LOAD_OP_CLEAR;
        ca.store_op = RHIFT_STORE_OP_STORE;
        memcpy(ca.clear, k_clear, sizeof ca.clear);
        RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, TARGET, TARGET }, &ca, 1, 0 };
        mt_fail(w, 4, api->cmd_begin_rendering(c->inst, l, &rdesc));
        mt_fail(w, 5, api->cmd_set_pipeline(c->inst, l, c->cull));
        mt_fail(w, 6, api->cmd_bind_vertex_buffers(c->inst, l, 0, 1, &c->vb, &off));
        Push pc;
        memset(&pc, 0, sizeof pc);
        memcpy(pc.color, k_tri, sizeof pc.color);
        pc.scale[0] = 1; pc.scale[1] = 1;
        mt_fail(w, 7, api->cmd_push_constants(c->inst, l, 0, sizeof pc, &pc));
        mt_fail(w, 8, api->cmd_draw(c->inst, l, 3, 1, 0, 0));
        mt_fail(w, 9, api->cmd_end_rendering(c->inst, l));
        b = barrier(RHIFT_BARRIER_KIND_TEXTURE, w->tex.v, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
        mt_fail(w, 10, api->cmd_barrier(c->inst, l, &b, 1));
        access = RHIFT_ACCESS_BIT_COPY_SRC;
        if (i) { /* the previous list's host-read barrier -> this copy */
            b = barrier(RHIFT_BARRIER_KIND_BUFFER, w->rb.v, RHIFT_ACCESS_BIT_HOST_READ, RHIFT_ACCESS_BIT_COPY_DST);
            mt_fail(w, 11, api->cmd_barrier(c->inst, l, &b, 1));
        }
        mt_fail(w, 12, api->cmd_copy_texture_to_buffer(c->inst, l, &(RhiftBufferTextureCopy){
            .size = sizeof(RhiftBufferTextureCopy), .texture = w->tex, .buffer = w->rb, .row_pitch = PITCH }));
        b = barrier(RHIFT_BARRIER_KIND_BUFFER, w->rb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
        mt_fail(w, 13, api->cmd_barrier(c->inst, l, &b, 1));
        mt_fail(w, 14, api->command_list_end(c->inst, l));
        RhiftSubmitDesc sub;
        memset(&sub, 0, sizeof sub);
        sub.size = sizeof sub;
        sub.lists = &l;
        sub.list_count = 1;
        s = api->queue_submit(c->inst, c->q, &sub, &serial);
        mt_fail(w, 15, s);
        if (s != RHIFT_OK) break;
        w->lists++;
        /* Bound the lists in flight (the pool recycles a list once its serial completes). */
        if (i % MT_WAIT_EVERY == MT_WAIT_EVERY - 1)
            mt_fail(w, 16, api->queue_wait(c->inst, c->dev, c->q, serial, RHIFT_TIMEOUT_INFINITE));
    }
    if (serial) mt_fail(w, 17, api->queue_wait(c->inst, c->dev, c->q, serial, RHIFT_TIMEOUT_INFINITE));
    mt_fail(w, 18, api->command_pool_destroy(c->inst, c->dev, pool));
}

/* Compare vs analytic + the recorded triangle golden without counting toward g_compared (the gate pins that count to
   the scene list). 1 = equal. */
static int mt_golden_equal(const uint8_t *got)
{
    const Scene *sc = &k_scenes[SCENE_TRIANGLE];
    static uint8_t want[IMG_BYTES];
    analytic(SCENE_TRIANGLE, want);
    if (golden_compare(want, got, TARGET, TARGET, sc->tol).count) return 0;
    char root[GOLDEN_PATH_BYTES], path[GOLDEN_PATH_BYTES], file[64];
    int missing = 0;
    int ok = golden_root(root, sizeof root) && golden_join(file, sizeof file, sc->name, ".pam", "") &&
             golden_join(path, sizeof path, root, "tests/gpu/golden/", file) &&
             golden_pam_read(path, TARGET, TARGET, want, &missing);
    if (!ok) return missing && g_record; /* record mode: no golden yet is not a failure */
    return golden_compare(want, got, TARGET, TARGET, sc->tol).count == 0;
}

/* 2 threads, each its own pool + target, 1000 triangle lists each, submitted to the one queue concurrently; every
   list OK and each thread's last readback golden-equal. */
static void test_mt_pools(Ctx *c)
{
    MtWorker w[MT_THREADS];
    GpuThread th[MT_THREADS];
    int started[MT_THREADS];
    memset(w, 0, sizeof w);
    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.format = RHIFT_FORMAT_RGBA8_UNORM;
    td.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT | RHIFT_TEXTURE_USAGE_COPY_SRC;
    td.width = TARGET;
    td.height = TARGET;
    td.flags = RHIFT_TEXTURE_FLAG_CLEAR_VALUE;
    memcpy(td.clear_color, k_clear, sizeof td.clear_color);
    RhiftTextureViewDesc vd = { sizeof vd, 0, 0, 0, 0, 0 };
    RhiftBufferDesc rd = { sizeof rd, RHIFT_BUFFER_USAGE_COPY_DST, PITCH * TARGET, RHIFT_MEMORY_READBACK, 0 };
    for (int t = 0; t < MT_THREADS; t++) {
        w[t].c = c;
        EXPECT(api->texture_create(c->inst, c->dev, &td, &w[t].tex), RHIFT_OK);
        EXPECT(api->texture_view_create(c->inst, c->dev, w[t].tex, &vd, &w[t].view), RHIFT_OK);
        EXPECT(api->buffer_create(c->inst, c->dev, &rd, &w[t].rb), RHIFT_OK);
        void *mapped = NULL;
        EXPECT(api->buffer_map(c->inst, c->dev, w[t].rb, &mapped), RHIFT_OK);
        w[t].mapped = (const uint8_t *)mapped;
    }
    double t0 = now_ms();
    for (int t = 0; t < MT_THREADS; t++) {
        started[t] = gpu_thread_start(&th[t], mt_main, &w[t]);
        EXPECT_TRUE(started[t]);
    }
    static uint8_t img[IMG_BYTES];
    for (int t = 0; t < MT_THREADS; t++) {
        if (!started[t]) continue;
        int joined = gpu_thread_join(&th[t], 120000);
        EXPECT_TRUE(joined);
        if (!joined) continue;
        if (w[t].bad)
            fprintf(stderr, "gpu_golden FAIL: mt pools thread %d: %d failures, first step %d status %d\n", t, w[t].bad,
                    w[t].first_bad_step, w[t].first_bad);
        EXPECT_TRUE(w[t].bad == 0);
        EXPECT_TRUE(w[t].lists == MT_LISTS);
        int eq = 0;
        if (w[t].mapped) {
            for (uint32_t y = 0; y < TARGET; y++)
                memcpy(img + (size_t)y * TARGET * 4, w[t].mapped + (size_t)y * PITCH, TARGET * 4);
            eq = mt_golden_equal(img);
        }
        EXPECT_TRUE(eq);
    }
    printf("  mt pools: %d threads x %d lists (own pool each), golden-equal: %.1f ms\n", MT_THREADS, MT_LISTS,
           now_ms() - t0);
    for (int t = 0; t < MT_THREADS; t++) {
        EXPECT(api->texture_destroy(c->inst, c->dev, w[t].tex), RHIFT_OK);
        EXPECT(api->buffer_destroy(c->inst, c->dev, w[t].rb), RHIFT_OK);
    }
}

/* H.2f (R143 / R144): a group made for layout `tex` binds to a pipeline whose layout is a separate, byte-identical
   object and renders exactly; FRAGMENT-only bindings (+ their own group) read in the fragment stage and render
   exactly; a stages-only layout difference is not compatible (INVALID_ARG at bind, list stays usable). */
static void test_stage_layouts(Ctx *c, const Blob *blobs)
{
    static uint8_t img[IMG_BYTES], want[IMG_BYTES];
    RhiftPipeline saved_pipe = c->tex_pipe;
    RhiftBindGroup saved_lin = c->g_lin;
    RhiftPipelineLayout same = tex_layout_variant(c, 0, 0, 0, 0);
    c->tex_pipe = tex_pipeline(c, blobs, same);
    int scenes[2] = { SCENE_TEXTURED, SCENE_LINEAR };
    for (int i = 0; i < 2; i++) {
        analytic(scenes[i], want);
        EXPECT_TRUE(render(c, scenes[i], img) && golden_compare(want, img, TARGET, TARGET, 0).count == 0);
    }
    RhiftPipelineLayout frag = tex_layout_variant(c, RHIFT_STAGE_FRAGMENT, 0, 0, 0);
    RhiftPipeline frag_pipe = tex_pipeline(c, blobs, frag);
    c->tex_pipe = frag_pipe;
    c->g_lin = tex_group(c, frag, c->cover_ub, c->cover_sb, c->lin_view, c->s_lin);
    EXPECT_TRUE(render(c, SCENE_LINEAR, img) && golden_compare(want, img, TARGET, TARGET, 0).count == 0);
    c->tex_pipe = saved_pipe;
    c->g_lin = saved_lin;

    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    EXPECT(api->command_list_begin(c->inst, c->pool, &cd, &l), RHIFT_OK);
    EXPECT(api->cmd_set_pipeline(c->inst, l, frag_pipe), RHIFT_OK);
    EXPECT(api->cmd_bind_group(c->inst, l, 0, c->group, 1, &c->dyn_offset), RHIFT_INVALID_ARG);
    EXPECT(api->command_list_end(c->inst, l), RHIFT_OK);
    EXPECT(api->command_list_destroy(c->inst, c->dev, l), RHIFT_OK);
    printf("  stage layouts: identical-layout reuse + FRAGMENT-only bindings render exact; stages mismatch rejected\n");
}

static int test_device(RhiftInstance inst, uint32_t adapter, uint32_t backend, int debug, const Blob *blobs)
{
    Ctx c;
    memset(&c, 0, sizeof c);
    c.inst = inst;
    RhiftDeviceDesc dd = device_desc(adapter);
    int live_before = g_log.live_lines;
    EXPECT(api->device_create(inst, &dd, &c.dev), RHIFT_OK);
    report_barrier_model(api, inst, c.dev, backend);
    EXPECT(api->device_queue(inst, c.dev, RHIFT_QUEUE_GRAPHICS, 0, &c.q), RHIFT_OK);
    RhiftStatus ps = api->command_pool_create(inst, c.dev, &g_pool_desc, &c.pool);
    if (ps == RHIFT_UNSUPPORTED && backend != RHIFT_BACKEND_D3D12) {
        printf("  SKIP golden: command recording not implemented on this backend yet (VK-1.8 enables it)\n");
        EXPECT(api->device_destroy(inst, c.dev), RHIFT_OK);
        return 0;
    }
    EXPECT(ps, RHIFT_OK);

    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.format = RHIFT_FORMAT_RGBA8_UNORM;
    td.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT | RHIFT_TEXTURE_USAGE_COPY_SRC;
    td.width = TARGET;
    td.height = TARGET;
    td.flags = RHIFT_TEXTURE_FLAG_CLEAR_VALUE; /* H0-2: every clear of tex uses colour A */
    memcpy(td.clear_color, k_clear, sizeof td.clear_color);
    EXPECT(api->texture_create(inst, c.dev, &td, &c.tex), RHIFT_OK);
    RhiftTextureViewDesc vd = { sizeof vd, 0, 0, 0, 0, 0 };
    EXPECT(api->texture_view_create(inst, c.dev, c.tex, &vd, &c.view), RHIFT_OK);
    c.clear = k_clear;
    c.tri = k_tri;
    /* srgb_view target (H0-6): UNORM texture, castable to SRGB; the scene renders through the SRGB view. */
    td.flags = 0;
    memset(td.clear_color, 0, sizeof td.clear_color);
    td.view_formats[0] = RHIFT_FORMAT_RGBA8_SRGB;
    EXPECT(api->texture_create(inst, c.dev, &td, &c.srgb_tex), RHIFT_OK);
    vd.format = RHIFT_FORMAT_RGBA8_SRGB;
    EXPECT(api->texture_view_create(inst, c.dev, c.srgb_tex, &vd, &c.srgb_view), RHIFT_OK);
    c.srgb_clear = k_srgb_clear;
    c.srgb_tri = k_srgb_tri;
    RhiftBufferDesc rd = { sizeof rd, RHIFT_BUFFER_USAGE_COPY_DST, PITCH * TARGET, RHIFT_MEMORY_READBACK, 0 };
    EXPECT(api->buffer_create(inst, c.dev, &rd, &c.rb), RHIFT_OK);
    void *mapped = NULL;
    EXPECT(api->buffer_map(inst, c.dev, c.rb, &mapped), RHIFT_OK);
    c.mapped = (const uint8_t *)mapped;

    /* Pixel corners -> NDC (y up): x / 32 - 1, 1 - y / 32 (exact binary fractions). */
    gpu_shaders_attr_vs_vertex verts[12];
    memset(verts, 0, sizeof verts);
    for (int i = 0; i < 12; i++) {
        verts[i].position[0] = (float)(k_verts[i].x / 32.0 - 1.0);
        verts[i].position[1] = (float)(1.0 - k_verts[i].y / 32.0);
    }
    RhiftBufferDesc vbd = { sizeof vbd, RHIFT_BUFFER_USAGE_VERTEX, sizeof verts, RHIFT_MEMORY_UPLOAD, 0 };
    EXPECT(api->buffer_create(inst, c.dev, &vbd, &c.vb), RHIFT_OK);
    EXPECT(api->buffer_write(inst, c.dev, c.vb, 0, verts, sizeof verts), RHIFT_OK);

    RhiftPushConstantsDesc push = { GPU_SHADERS_TRI_PUSH_SIZE, GPU_SHADERS_TRI_PUSH_D3D_SPACE,
                                    GPU_SHADERS_TRI_PUSH_D3D_REGISTER, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, &push, NULL, 0, 0 };
    EXPECT(api->pipeline_layout_create(inst, c.dev, &ld, &c.layout), RHIFT_OK);
    const RhiftColorTarget opaque = { RHIFT_FORMAT_RGBA8_UNORM, RHIFT_BLEND_NONE, 0, 0, 0, 0, 0, 0, 0, 0 };
    const RhiftColorTarget premul = { RHIFT_FORMAT_RGBA8_UNORM, RHIFT_BLEND_PREMULTIPLIED, 0, 0, 0, 0, 0, 0, 0, 0 };
    const RhiftColorTarget srgb = { RHIFT_FORMAT_RGBA8_SRGB, RHIFT_BLEND_NONE, 0, 0, 0, 0, 0, 0, 0, 0 };
    const RhiftColorTarget additive = { RHIFT_FORMAT_RGBA8_UNORM, RHIFT_BLEND_CUSTOM,
                                        RHIFT_BLEND_FACTOR_ONE, RHIFT_BLEND_FACTOR_ONE, RHIFT_BLEND_OP_ADD,
                                        RHIFT_BLEND_FACTOR_ONE, RHIFT_BLEND_FACTOR_ZERO, RHIFT_BLEND_OP_ADD,
                                        RHIFT_WRITE_DISABLE_B, 0 };
    c.cull = make_pipeline(&c, blobs, RHIFT_CULL_BACK, &opaque);
    c.blend = make_pipeline(&c, blobs, RHIFT_CULL_NONE, &premul);
    c.srgb_cull = make_pipeline(&c, blobs, RHIFT_CULL_BACK, &srgb);
    c.additive = make_pipeline(&c, blobs, RHIFT_CULL_NONE, &additive);
    setup_textured(&c, blobs);
    setup_cover(&c, blobs);
    /* base_vertex: ids_vs over the attr_vs stream layout; triangle at elements [5, 8), junk (uv.x 99, far
       position) elsewhere so a fetch without the base lands off-screen too. */
    EXPECT_TRUE(GPU_SHADERS_IDS_VS_VERTEX_STRIDE == GPU_SHADERS_ATTR_VS_VERTEX_STRIDE &&
                GPU_SHADERS_IDS_VS_IN_POSITION_LOCATION == GPU_SHADERS_ATTR_VS_IN_POSITION_LOCATION &&
                GPU_SHADERS_IDS_VS_IN_UV_LOCATION == GPU_SHADERS_ATTR_VS_IN_UV_LOCATION &&
                GPU_SHADERS_IDS_VS_IN_POSITION_OFFSET == GPU_SHADERS_ATTR_VS_IN_POSITION_OFFSET &&
                GPU_SHADERS_IDS_VS_IN_UV_OFFSET == GPU_SHADERS_ATTR_VS_IN_UV_OFFSET);
    c.ids = make_pipeline_vs(&c, &blobs[4], GPU_SHADERS_BLOB_IDS_VS, &blobs[1], RHIFT_CULL_NONE, &opaque);
    gpu_shaders_ids_vs_vertex ids[IDS_VB_COUNT];
    for (uint32_t i = 0; i < IDS_VB_COUNT; i++) {
        ids[i].position[0] = -4.0f;
        ids[i].position[1] = -4.0f;
        ids[i].uv[0] = 99.0f;
        ids[i].uv[1] = 0.0f;
    }
    for (uint32_t k = 0; k < 3; k++) {
        gpu_shaders_ids_vs_vertex *v = &ids[IDS_FIRST_VERTEX + k];
        v->position[0] = (float)(k_ids_tri[k].x / 32.0 - 1.0);
        v->position[1] = (float)(1.0 - k_ids_tri[k].y / 32.0);
        v->uv[0] = (float)k;
    }
    RhiftBufferDesc ibd = { sizeof ibd, RHIFT_BUFFER_USAGE_VERTEX, sizeof ids, RHIFT_MEMORY_UPLOAD, 0 };
    EXPECT(api->buffer_create(inst, c.dev, &ibd, &c.ids_vb), RHIFT_OK);
    EXPECT(api->buffer_write(inst, c.dev, c.ids_vb, 0, ids, sizeof ids), RHIFT_OK);

    static uint8_t img[IMG_BYTES];
    double t0 = now_ms();
    for (int s = 0; s < SCENE_COUNT; s++) {
        if (s == SCENE_SRGB) swap_srgb(&c);
        int w0, w1, e;
        gpu_log_counts(&e, &w0);
        if (render(&c, s, img)) check_scene(s, img);
        gpu_log_counts(&e, &w1);
        printf("    %d new warnings\n", w1 - w0);
        /* H0-2: the clear matches tex's clear value -> no clear WARNING (D3D12 debug layer warns on a mismatch). */
        if (s == SCENE_CLEAR && debug) check_status(w1 - w0, 0, "clear scene: 0 new warnings", __LINE__);
        /* Control: srgb_tex has no clear value, so the D3D12 debug layer warns on its clear (the pre-H0c state of
           every texture): proves the clear scene's 0 would catch a missing / ignored clear value. */
        if (s == SCENE_SRGB && debug && backend == RHIFT_BACKEND_D3D12) EXPECT_TRUE(w1 - w0 >= 1);
        if (s == SCENE_SRGB) swap_srgb(&c);
    }
    printf("  %d scenes (record + submit + wait + readback + compare): %.1f ms\n", SCENE_COUNT, now_ms() - t0);
    /* H.2f: linear / address again through static samplers (same goldens: static == dynamic sampling). */
    c.static_samplers = 1;
    if (render(&c, SCENE_LINEAR, img)) check_scene(SCENE_LINEAR, img);
    if (render(&c, SCENE_ADDRESS, img)) check_scene(SCENE_ADDRESS, img);
    c.static_samplers = 0;
    test_stage_layouts(&c, blobs);
    test_volatile(&c);
    test_uint_clear_range(&c, debug);
    test_mt_pools(&c);

    EXPECT(api->device_destroy(inst, c.dev), RHIFT_OK); /* cascade frees the pool + objects */
    if (debug) {
        EXPECT_TRUE(g_log.live_lines == live_before + 1);
        EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
    return 1;
}

int main(void)
{
    g_test = "gpu_golden";
    gpu_log_init();
    setvbuf(stdout, NULL, _IONBF, 0);
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    if (!api) return 255;
    uint32_t backend = test_backend();
    int hw = test_wants_hw();
    int vk = backend == RHIFT_BACKEND_VULKAN;
    g_record = !strcmp(env_or("RHIFT_GOLDEN_RECORD", ""), "1");

    char config[64];
#ifdef RHIFT_DLL
    const char *link = "dll";
#else
    const char *link = "mt";
#endif
    snprintf(config, sizeof config, "%s-%s-%s", vk ? "vulkan" : "d3d12", hw ? "hw" : "warp", link);
    int have_out = golden_out_dir(g_out, sizeof g_out, config);
    EXPECT_TRUE(have_out);
    if (!have_out) return 1;
    self_test();
    srgb_init();

    /* Geometry sanity: no pixel centre on any edge (analytic() counts ties). */
    static uint8_t scratch[IMG_BYTES];
    g_ties = 0;
    for (int s = 0; s < SCENE_COUNT; s++) analytic(s, scratch);
    EXPECT_TRUE(g_ties == 0);
    /* Textured: quad edges on pixel corners, texel edges every 8 px (centres at +0.5: never on one). */
    EXPECT_TRUE((QUAD_MAX - QUAD_MIN) % TEX == 0);

    Blob blobs[8];
    int loaded = load_blob(GPU_SHADERS_BLOB_ATTR_VS, vk, &blobs[0]);
    loaded &= load_blob(GPU_SHADERS_BLOB_TRI_PS, vk, &blobs[1]);
    loaded &= load_blob(GPU_SHADERS_BLOB_TEX_VS, vk, &blobs[2]);
    loaded &= load_blob(GPU_SHADERS_BLOB_TEX_PS, vk, &blobs[3]);
    loaded &= load_blob(GPU_SHADERS_BLOB_IDS_VS, vk, &blobs[4]);
    loaded &= load_blob(GPU_SHADERS_BLOB_INST_VS, vk, &blobs[5]);
    loaded &= load_blob(GPU_SHADERS_BLOB_INST_PS, vk, &blobs[6]);
    loaded &= load_blob(GPU_SHADERS_BLOB_MRT_PS, vk, &blobs[7]);
    EXPECT_TRUE(loaded);

    RhiftInstanceDesc d = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG);
    RhiftInstance inst = NULL;
    RhiftStatus s = api->instance_create(&d, &inst);
    int debug = s == RHIFT_OK;
    if (s == RHIFT_UNSUPPORTED) {
        printf("  SKIP debug: DEBUG instance unsupported (debug layer not installed?); retry without\n");
        d = instance_desc(backend, 0);
        s = api->instance_create(&d, &inst);
    }
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) {
        fprintf(stderr, "gpu_golden: instance_create failed (%d); %d checks, %d failed\n", s, g_run, g_failed);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : 1;
    }

    uint32_t adapter = UINT32_MAX;
    if (loaded) {
        adapter = pick_adapter(api, inst, hw);
        if (adapter == UINT32_MAX) printf("  SKIP golden: no %s adapter\n", hw ? "hardware" : "software");
    }
    int ran = 0;
    if (adapter != UINT32_MAX) {
        RhiftAdapterInfo info;
        memset(&info, 0, sizeof info);
        info.size = sizeof info;
        api->adapter_info(inst, adapter, &info);
        printf("  testing adapter %u: %s (record %s, out %s)\n", adapter, info.name, g_record ? "on" : "off", g_out);
        ran = test_device(inst, adapter, backend, debug, blobs);
    }
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    for (int i = 0; i < 8; i++) free(blobs[i].bytes);

    int errors, warnings;
    gpu_log_counts(&errors, &warnings);
    EXPECT_TRUE(errors == 0);
    EXPECT_TRUE(g_log.bad_lines == 0);
    printf("gpu_golden: %d checks, %d failed (backend %s, adapter %s, debug %s, device %s, %d errors, %d warnings); "
           "goldens %d compared, %d recorded\n",
           g_run, g_failed, vk ? "vulkan" : "d3d12", hw ? "hw" : "warp", debug ? "on" : "off",
           ran ? "ran" : "skipped", errors, warnings, g_compared, g_recorded);
    if (g_log.live_lines) printf("  last live check: %s\n", g_log.live);
    return g_failed > 200 ? 200 : g_failed;
}
