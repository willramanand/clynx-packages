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
   Env: RHIFT_GOLDEN_RECORD=1 writes build/golden/<backend>-<adapter>-<mt|dll>/<scene>.pam (never tests/: copy by
   hand after looking at it); a missing golden is then not a failure. Gate never sets it (check.ps1 clears it and
   requires "0 recorded"). A mismatch prints the over-tolerance count + first pixel and writes <scene>.actual.pam +
   <scene>.diff.pam (magenta = over tolerance, yellow = within) into the same build dir.
   Backend probe: a backend whose command_pool_create is UNSUPPORTED (Vulkan before VK-1.8) prints SKIP and reports
   the device as skipped; D3D12 must run. The framework self-test runs first on every backend. */
#include "gpu_common.h"
#include "golden_pam.h"
#include "../../gpu/shaders/out/gpu_shaders.h"

static const RhiftApiV1 *api;

#define MAX_BLOB_BYTES (1u << 20)
#define TARGET 64u
#define PITCH 256u
#define IMG_BYTES (TARGET * TARGET * 4u)

typedef struct Blob {
    uint8_t *bytes;
    size_t size;
} Blob;

static int load_blob(const char *name, Blob *out)
{
    out->bytes = NULL;
    out->size = 0;
    char root[GOLDEN_PATH_BYTES], path[GOLDEN_PATH_BYTES];
    if (!golden_root(root, sizeof root) || !golden_join(path, sizeof path, root, "tests/gpu/shaders/out/", name))
        return 0;
    FILE *f = golden_fopen(path, "rb");
    if (!f) {
        fprintf(stderr, "gpu_golden: cannot open %s\n", path);
        return 0;
    }
    uint8_t *buf = (uint8_t *)malloc(MAX_BLOB_BYTES);
    size_t n = buf ? fread(buf, 1, MAX_BLOB_BYTES, f) : 0;
    fclose(f);
    if (!buf || !n || n == MAX_BLOB_BYTES) {
        free(buf);
        return 0;
    }
    out->bytes = buf;
    out->size = n;
    return 1;
}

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

enum { SCENE_CLEAR, SCENE_TRIANGLE, SCENE_BLEND, SCENE_COUNT };
typedef struct Scene {
    const char *name;
    uint32_t tol; /* per-channel tolerance vs golden and vs analytic */
} Scene;
/* Tolerances measured (doc 1.11 P): WARP vs RTX 5090 identical on clear + triangle; blend differs by exactly 1 on
   every quad pixel (blend arithmetic rounding: 191.25 -> 191 WARP / 192 5090), so blend alone gets 1. */
static const Scene k_scenes[SCENE_COUNT] = { { "clear", 0 }, { "triangle", 0 }, { "blend", 1 } };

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

/* Analytic reference: what any correct backend must produce (blend: within 1). */
static void analytic(int scene, uint8_t *img)
{
    for (uint32_t y = 0; y < TARGET; y++) {
        for (uint32_t x = 0; x < TARGET; x++) {
            double cx = x + 0.5, cy = y + 0.5;
            double c[4];
            for (int i = 0; i < 4; i++) c[i] = (double)unorm8(k_clear[i]) / 255.0;
            if (scene >= SCENE_TRIANGLE) {
                if (inside(&k_verts[0], cx, cy))
                    for (int i = 0; i < 4; i++) c[i] = (double)unorm8(k_tri[i]) / 255.0;
                inside(&k_verts[3], cx, cy); /* culled: only the tie check */
            }
            if (scene >= SCENE_BLEND && (inside(&k_verts[6], cx, cy) || inside(&k_verts[9], cx, cy)))
                for (int i = 0; i < 4; i++) c[i] = k_quad[i] + c[i] * (1.0 - k_quad[3]);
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
    RhiftPipeline cull, blend;
    const uint8_t *mapped;
    uint32_t tex_access; /* current access of tex (0 = never used) */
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

/* Record + submit + wait one scene; img = tight 64x64 RGBA8. 1 = rendered. */
static int render(Ctx *c, int scene, uint8_t *img)
{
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
    memcpy(ca.clear, k_clear, sizeof ca.clear);
    RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, TARGET, TARGET }, &ca, 1, 0 };
    EXPECT(api->cmd_begin_rendering(c->inst, l, &rdesc), RHIFT_OK);
    uint64_t off = 0;
    if (scene >= SCENE_TRIANGLE) {
        EXPECT(api->cmd_set_pipeline(c->inst, l, c->cull), RHIFT_OK);
        EXPECT(api->cmd_bind_vertex_buffers(c->inst, l, 0, 1, &c->vb, &off), RHIFT_OK);
        push_color(c, l, k_tri);
        EXPECT(api->cmd_draw(c->inst, l, 3, 1, 0, 0), RHIFT_OK);
        push_color(c, l, k_culled);
        EXPECT(api->cmd_draw(c->inst, l, 3, 1, 3, 0), RHIFT_OK);
    }
    if (scene >= SCENE_BLEND) {
        EXPECT(api->cmd_set_pipeline(c->inst, l, c->blend), RHIFT_OK);
        push_color(c, l, k_quad);
        EXPECT(api->cmd_draw(c->inst, l, 6, 1, 6, 0), RHIFT_OK);
    }
    EXPECT(api->cmd_end_rendering(c->inst, l), RHIFT_OK);
    b = barrier(RHIFT_BARRIER_KIND_TEXTURE, c->tex.v, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
    EXPECT(api->cmd_barrier(c->inst, l, &b, 1), RHIFT_OK);
    c->tex_access = RHIFT_ACCESS_BIT_COPY_SRC;
    EXPECT(api->cmd_copy_texture_to_buffer(c->inst, l, c->tex, 0, NULL, c->rb, 0, PITCH), RHIFT_OK);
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

static RhiftPipeline make_pipeline(Ctx *c, const Blob *blobs, uint32_t cull, uint32_t blend)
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
    pd.vertex = shader(&blobs[0], GPU_SHADERS_BLOB_ATTR_VS);
    pd.fragment = shader(&blobs[1], GPU_SHADERS_BLOB_TRI_PS);
    pd.streams = &stream;
    pd.stream_count = 1;
    pd.attrs = attrs;
    pd.attr_count = 2;
    pd.cull_mode = cull;
    pd.front_face = RHIFT_FRONT_FACE_CW;
    pd.color_count = 1;
    pd.colors[0].format = RHIFT_FORMAT_RGBA8_UNORM;
    pd.colors[0].blend = blend;
    RhiftPipeline p = { 0 };
    EXPECT(api->graphics_pipeline_create(c->inst, c->dev, &pd, &p), RHIFT_OK);
    return p;
}

/* 1 = scenes ran, 0 = backend cannot record yet (SKIP printed). */
static int test_device(RhiftInstance inst, uint32_t adapter, uint32_t backend, int debug, const Blob *blobs)
{
    Ctx c;
    memset(&c, 0, sizeof c);
    c.inst = inst;
    RhiftDeviceDesc dd = device_desc(adapter);
    int live_before = g_log.live_lines;
    EXPECT(api->device_create(inst, &dd, &c.dev), RHIFT_OK);
    EXPECT(api->device_queue(inst, c.dev, RHIFT_QUEUE_GRAPHICS, 0, &c.q), RHIFT_OK);
    RhiftStatus ps = api->command_pool_create(inst, c.dev, RHIFT_QUEUE_GRAPHICS, &c.pool);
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
    EXPECT(api->texture_create(inst, c.dev, &td, &c.tex), RHIFT_OK);
    RhiftTextureViewDesc vd = { sizeof vd, 0, 0, 0, 0, 0 };
    EXPECT(api->texture_view_create(inst, c.dev, c.tex, &vd, &c.view), RHIFT_OK);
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
    c.cull = make_pipeline(&c, blobs, RHIFT_CULL_BACK, RHIFT_BLEND_NONE);
    c.blend = make_pipeline(&c, blobs, RHIFT_CULL_NONE, RHIFT_BLEND_PREMULTIPLIED);

    static uint8_t img[IMG_BYTES];
    double t0 = now_ms();
    for (int s = 0; s < SCENE_COUNT; s++)
        if (render(&c, s, img)) check_scene(s, img);
    printf("  %d scenes (record + submit + wait + readback + compare): %.1f ms\n", SCENE_COUNT, now_ms() - t0);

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

    /* Geometry sanity: no pixel centre on any edge (analytic() counts ties). */
    static uint8_t scratch[IMG_BYTES];
    g_ties = 0;
    for (int s = 0; s < SCENE_COUNT; s++) analytic(s, scratch);
    EXPECT_TRUE(g_ties == 0);

#define BLOB_FILE(i) (vk ? gpu_shaders_blobs[i].spirv : gpu_shaders_blobs[i].dxil)
    Blob blobs[2];
    int loaded = load_blob(BLOB_FILE(GPU_SHADERS_BLOB_ATTR_VS), &blobs[0]);
    loaded &= load_blob(BLOB_FILE(GPU_SHADERS_BLOB_TRI_PS), &blobs[1]);
#undef BLOB_FILE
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
    for (int i = 0; i < 2; i++) free(blobs[i].bytes);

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
