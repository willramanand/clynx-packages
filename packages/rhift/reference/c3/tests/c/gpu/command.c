/* M1 steps 1.8 P + 1.9 P GPU test: command pools / lists, dynamic rendering, draws, copies + barriers on a real
   backend, through rhift.h only (static lib or RHIFT_DLL). Renders the 1.7 triangle (tri.slang tri_vs / tri_ps, flat
   colour from push constants) offscreen into a 64x64 RGBA8 target, copies it to a READBACK buffer and checks pixels
   well inside / outside each shape (exact bytes: positions are binary fractions, colours 0 / 1).
   Frame 1 (one list): barrier none -> COLOR_ATTACHMENT, CLEAR blue, green triangle, barrier -> COPY_SRC, full copy.
   Frame 2 (two lists, one submit; frame 1's pool entry reused): list A = barrier COPY_SRC -> COLOR_ATTACHMENT, LOAD,
   scissor top-left quadrant + red big triangle, full scissor + yellow triangle from a vertex buffer (attr_vs);
   + two small back-face-culled magenta triangles (CCW on screen: front face CCW -> drawn, CW -> culled; proves the
   Vulkan negative-height viewport keeps D3D12's winding, VK-1.7); list B = barrier -> COPY_SRC + a partial copy (rect
   16,16 40x40). Identical pixels on D3D12 and Vulkan (SPIR-V blobs there: ABI viewport = D3D convention, VK-1.8).
   0 errors (D3D12 debug layer / Vulkan validation layer check the barrier states; D3D12: 1 WARNING per device,
   ClearRenderTargetView without an optimized clear value, M1-OC4); clean live check. */
#include "gpu_common.h"
#include "gpu_blob.h"
#include "alloc_sweep.h"

static const RhiftApiV1 *api;
static const RhiftCommandPoolDesc g_pool_desc = { sizeof(RhiftCommandPoolDesc), 0, RHIFT_QUEUE_GRAPHICS, 0, 0 };

#define TARGET 64u
#define PITCH 256u

static RhiftShaderBlob shader(const Blob *b, uint32_t index)
{
    RhiftShaderBlob s;
    s.bytes = b->bytes;
    s.byte_size = b->size;
    s.entry = gpu_shaders_blobs[index].entry;
    return s;
}

typedef struct Push {
    float color[4];
    float offset[2];
    float scale[2];
} Push;

static RhiftBarrier tex_barrier(RhiftTexture t, uint32_t before, uint32_t after)
{
    RhiftBarrier b;
    memset(&b, 0, sizeof b);
    b.kind = RHIFT_BARRIER_KIND_TEXTURE;
    b.handle = t.v;
    b.access_before = before;
    b.access_after = after;
    return b;
}

/* Pixel (x, y) of a readback image whose row 0 / column 0 is texel (x0, y0). */
static void expect_pixel(const uint8_t *img, uint32_t x0, uint32_t y0, uint32_t x, uint32_t y, uint32_t rgba,
                         int line)
{
    const uint8_t *p = img + (size_t)(y - y0) * PITCH + (size_t)(x - x0) * 4;
    uint32_t got = (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3];
    if (got != rgba) printf("  pixel (%u, %u): got %08X, want %08X\n", x, y, got, rgba);
    check_status(got == rgba ? 0 : 1, 0, "expect_pixel", line);
}

#define BLUE 0x0000FFFFu
#define GREEN 0x00FF00FFu
#define RED 0xFF0000FFu
#define YELLOW 0xFFFF00FFu
#define MAGENTA 0xFF00FFFFu

static void test_render(RhiftInstance inst, RhiftDevice dev, const Blob *blobs)
{
    RhiftQueue q = { 0 };
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    RhiftCommandPool pool = { 0 };
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &pool), RHIFT_OK);

    /* Target, readback, vertex buffer. */
    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.format = RHIFT_FORMAT_RGBA8_UNORM;
    td.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT | RHIFT_TEXTURE_USAGE_COPY_SRC;
    td.width = TARGET;
    td.height = TARGET;
    RhiftTexture tex = { 0 };
    EXPECT(api->texture_create(inst, dev, &td, &tex), RHIFT_OK);
    RhiftTextureViewDesc vd = { sizeof vd, 0, 0, 0, 0, 0 };
    RhiftTextureView view = { 0 };
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &view), RHIFT_OK);
    RhiftBufferDesc rd = { sizeof rd, RHIFT_BUFFER_USAGE_COPY_DST, PITCH * TARGET, RHIFT_MEMORY_READBACK, 0 };
    RhiftBuffer rb = { 0 };
    EXPECT(api->buffer_create(inst, dev, &rd, &rb), RHIFT_OK);
    void *mapped = NULL;
    EXPECT(api->buffer_map(inst, dev, rb, &mapped), RHIFT_OK);
    /* attr_vs: position + uv per vertex; a small triangle in the bottom-right quadrant -> pixels (40,56) (56,56)
       (48,40). */
    const float verts[12] = { 0.25f, -0.75f, 0, 0, 0.75f, -0.75f, 0, 0, 0.5f, -0.25f, 0, 0 };
    RhiftBufferDesc vbd = { sizeof vbd, RHIFT_BUFFER_USAGE_VERTEX, sizeof verts, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer vb = { 0 };
    EXPECT(api->buffer_create(inst, dev, &vbd, &vb), RHIFT_OK);
    EXPECT(api->buffer_write(inst, dev, vb, 0, verts, sizeof verts), RHIFT_OK);

    /* Pipelines: tri (vertex id) + attr (vertex stream), one push layout. */
    RhiftPushConstantsDesc push = { GPU_SHADERS_TRI_PUSH_SIZE, GPU_SHADERS_TRI_PUSH_D3D_SPACE,
                                    GPU_SHADERS_TRI_PUSH_D3D_REGISTER, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, &push, NULL, 0, 0 };
    RhiftPipelineLayout layout = { 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &layout), RHIFT_OK);
    RhiftGraphicsPipelineDesc pd;
    memset(&pd, 0, sizeof pd);
    pd.size = sizeof pd;
    pd.layout = layout;
    pd.vertex = shader(&blobs[0], GPU_SHADERS_BLOB_TRI_VS);
    pd.fragment = shader(&blobs[2], GPU_SHADERS_BLOB_TRI_PS);
    pd.color_count = 1;
    pd.colors[0].format = RHIFT_FORMAT_RGBA8_UNORM;
    RhiftPipeline tri = { 0 }, attr = { 0 }, cull_ccw = { 0 }, cull_cw = { 0 };
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &tri), RHIFT_OK);
    pd.cull_mode = RHIFT_CULL_BACK;
    pd.front_face = RHIFT_FRONT_FACE_CCW;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &cull_ccw), RHIFT_OK);
    pd.front_face = RHIFT_FRONT_FACE_CW;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &cull_cw), RHIFT_OK);
    pd.cull_mode = RHIFT_CULL_NONE;
    pd.front_face = RHIFT_FRONT_FACE_CCW;
    RhiftVertexStream stream = { GPU_SHADERS_ATTR_VS_VERTEX_STRIDE, 0, 0 };
    RhiftVertexAttr attrs[2] = {
        { GPU_SHADERS_ATTR_VS_IN_POSITION_LOCATION, GPU_SHADERS_ATTR_VS_IN_POSITION_SEMANTIC_INDEX,
          GPU_SHADERS_ATTR_VS_IN_POSITION_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_ATTR_VS_IN_POSITION_OFFSET,
          0, 0 },
        { GPU_SHADERS_ATTR_VS_IN_UV_LOCATION, GPU_SHADERS_ATTR_VS_IN_UV_SEMANTIC_INDEX, GPU_SHADERS_ATTR_VS_IN_UV_SEMANTIC,
          RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_ATTR_VS_IN_UV_OFFSET, 0, 0 },
    };
    pd.vertex = shader(&blobs[1], GPU_SHADERS_BLOB_ATTR_VS);
    pd.streams = &stream; pd.stream_count = 1;
    pd.attrs = attrs; pd.attr_count = 2;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &attr), RHIFT_OK);

    RhiftColorAttachment ca;
    memset(&ca, 0, sizeof ca);
    ca.view = view;
    ca.load_op = RHIFT_LOAD_OP_CLEAR;
    ca.store_op = RHIFT_STORE_OP_STORE;
    ca.clear[2] = 1.0f; ca.clear[3] = 1.0f; /* blue */
    RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, TARGET, TARGET }, &ca, 1, 0 };
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftSubmitDesc sub;
    memset(&sub, 0, sizeof sub);
    sub.size = sizeof sub;
    uint64_t serial = 0;
    double t0 = now_ms();

    /* Frame 1. */
    RhiftCommandList list = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    RhiftBarrier b = tex_barrier(tex, 0, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
    b.flags = RHIFT_BARRIER_FLAG_DISCARD;
    EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
    EXPECT(api->cmd_begin_rendering(inst, list, &rdesc), RHIFT_OK);
    EXPECT(api->cmd_set_pipeline(inst, list, tri), RHIFT_OK);
    Push green = { { 0, 1, 0, 1 }, { 0, 0 }, { 1, 1 } }; /* pixels (16,48) (48,48) (32,16) */
    EXPECT(api->cmd_push_constants(inst, list, 0, sizeof green, &green), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_OK);
    EXPECT(api->cmd_end_rendering(inst, list), RHIFT_OK);
    b = tex_barrier(tex, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
    EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &(RhiftBufferTextureCopy){
            .size = sizeof(RhiftBufferTextureCopy), .texture = tex, .buffer = rb, .row_pitch = PITCH }), RHIFT_OK);
    RhiftBarrier hb;
    memset(&hb, 0, sizeof hb);
    hb.kind = RHIFT_BARRIER_KIND_BUFFER; hb.handle = rb.v;
    hb.access_before = RHIFT_ACCESS_BIT_COPY_DST; hb.access_after = RHIFT_ACCESS_BIT_HOST_READ;
    EXPECT(api->cmd_barrier(inst, list, &hb, 1), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    sub.lists = &list; sub.list_count = 1;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    const uint8_t *img = (const uint8_t *)mapped;
    if (img) {
        expect_pixel(img, 0, 0, 32, 40, GREEN, __LINE__); /* inside */
        expect_pixel(img, 0, 0, 32, 20, GREEN, __LINE__); /* near the apex */
        expect_pixel(img, 0, 0, 2, 2, BLUE, __LINE__);
        expect_pixel(img, 0, 0, 61, 61, BLUE, __LINE__);
        expect_pixel(img, 0, 0, 32, 8, BLUE, __LINE__);   /* above the apex */
        expect_pixel(img, 0, 0, 32, 52, BLUE, __LINE__);  /* below the base */
        expect_pixel(img, 0, 0, 12, 40, BLUE, __LINE__);  /* left of the left edge */
    }

    /* Frame 2: two lists in one submit; frame 1's entry comes back (its serial completed). */
    RhiftCommandList la = { 0 }, lb = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &la), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, &cd, &lb), RHIFT_OK);
    b = tex_barrier(tex, RHIFT_ACCESS_BIT_COPY_SRC, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
    EXPECT(api->cmd_barrier(inst, la, &b, 1), RHIFT_OK);
    ca.load_op = RHIFT_LOAD_OP_LOAD;
    EXPECT(api->cmd_begin_rendering(inst, la, &rdesc), RHIFT_OK);
    RhiftRect2D quadrant = { 0, 0, TARGET / 2, TARGET / 2 };
    EXPECT(api->cmd_set_scissor(inst, la, &quadrant), RHIFT_OK);
    RhiftViewport vp = { 0, 0, (float)TARGET, (float)TARGET, 0, 1 };
    EXPECT(api->cmd_set_viewport(inst, la, &vp), RHIFT_OK);
    EXPECT(api->cmd_set_pipeline(inst, la, tri), RHIFT_OK);
    Push red = { { 1, 0, 0, 1 }, { 0, 0 }, { 2, 2 } }; /* (-1,-1) (1,-1) (0,1): clipped to the quadrant */
    EXPECT(api->cmd_push_constants(inst, la, 0, sizeof red, &red), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, la, 3, 1, 0, 0), RHIFT_OK);
    RhiftRect2D full = { 0, 0, TARGET, TARGET };
    EXPECT(api->cmd_set_scissor(inst, la, &full), RHIFT_OK);
    EXPECT(api->cmd_set_pipeline(inst, la, attr), RHIFT_OK);
    Push yellow = { { 1, 1, 0, 1 }, { 0, 0 }, { 1, 1 } };
    EXPECT(api->cmd_push_constants(inst, la, 0, sizeof yellow, &yellow), RHIFT_OK);
    uint64_t off = 0;
    EXPECT(api->cmd_bind_vertex_buffers(inst, la, 0, 1, &vb, &off), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, la, 3, 1, 0, 0), RHIFT_OK);
    /* tri_vs winds counter-clockwise on screen (bottom-left, bottom-right, top). Culled back faces: drawn as front
       (CCW) around pixel (52, 24), culled as back (CW) around (42, 24). */
    Push magenta = { { 1, 0, 1, 1 }, { 0.625f, 0.25f }, { 0.25f, 0.25f } };
    EXPECT(api->cmd_set_pipeline(inst, la, cull_ccw), RHIFT_OK);
    EXPECT(api->cmd_push_constants(inst, la, 0, sizeof magenta, &magenta), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, la, 3, 1, 0, 0), RHIFT_OK);
    magenta.offset[0] = 0.3125f;
    EXPECT(api->cmd_set_pipeline(inst, la, cull_cw), RHIFT_OK);
    EXPECT(api->cmd_push_constants(inst, la, 0, sizeof magenta, &magenta), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, la, 3, 1, 0, 0), RHIFT_OK);
    EXPECT(api->cmd_end_rendering(inst, la), RHIFT_OK);
    EXPECT(api->command_list_end(inst, la), RHIFT_OK);
    b = tex_barrier(tex, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
    EXPECT(api->cmd_barrier(inst, lb, &b, 1), RHIFT_OK);
    RhiftBufferTextureCopy part = { .size = sizeof part, .texture = tex, .x = 16, .y = 16, .width = 40, .height = 40,
                                    .buffer = rb, .row_pitch = PITCH };
    EXPECT(api->cmd_copy_texture_to_buffer(inst, lb, &part), RHIFT_OK);
    EXPECT(api->command_list_end(inst, lb), RHIFT_OK);
    RhiftCommandList two[2] = { la, lb };
    sub.lists = two; sub.list_count = 2;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_STALE_HANDLE); /* consumed */
    if (img) {
        expect_pixel(img, 16, 16, 28, 28, RED, __LINE__);     /* big triangle, inside the scissor */
        expect_pixel(img, 16, 16, 17, 17, BLUE, __LINE__);    /* scissor, outside the big triangle */
        expect_pixel(img, 16, 16, 32, 40, GREEN, __LINE__);   /* frame 1 kept (LOAD), outside the scissor */
        expect_pixel(img, 16, 16, 40, 24, BLUE, __LINE__);    /* outside the scissor: big triangle clipped */
        expect_pixel(img, 16, 16, 48, 52, YELLOW, __LINE__);  /* vertex-buffer triangle */
        expect_pixel(img, 16, 16, 54, 42, BLUE, __LINE__);    /* right of it */
        expect_pixel(img, 16, 16, 52, 25, MAGENTA, __LINE__); /* front face (CCW) kept */
        expect_pixel(img, 16, 16, 52, 18, BLUE, __LINE__);    /* above it */
        expect_pixel(img, 16, 16, 42, 25, BLUE, __LINE__);    /* back face (CW front) culled */
    }
    printf("  two frames (record + submit + wait + readback): %.1f ms\n", now_ms() - t0);

    /* Frame 3 (2.4e, F18): DISCARD barrier COPY_SRC -> COLOR_ATTACHMENT (D3D12: DiscardResource after the transition)
       and a LOAD_OP_DONT_CARE sub-area (D3D12: DiscardResource of the area rect), then a draw covering the area. Only
       pixels drawn after the discard are read: discard legality is the debug layer / syncval's call. */
    RhiftCommandList l3 = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &l3), RHIFT_OK);
    b = tex_barrier(tex, RHIFT_ACCESS_BIT_COPY_SRC, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
    b.flags = RHIFT_BARRIER_FLAG_DISCARD;
    EXPECT(api->cmd_barrier(inst, l3, &b, 1), RHIFT_OK);
    ca.load_op = RHIFT_LOAD_OP_DONT_CARE;
    RhiftRenderingDesc rd3 = rdesc;
    rd3.area = (RhiftRect2D){ 8, 8, 48, 48 };
    EXPECT(api->cmd_begin_rendering(inst, l3, &rd3), RHIFT_OK);
    EXPECT(api->cmd_set_pipeline(inst, l3, tri), RHIFT_OK);
    Push cover = { { 1, 0, 0, 1 }, { 0, 0 }, { 8, 8 } }; /* (-4,-4) (4,-4) (0,4): covers the whole area */
    EXPECT(api->cmd_push_constants(inst, l3, 0, sizeof cover, &cover), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, l3, 3, 1, 0, 0), RHIFT_OK);
    EXPECT(api->cmd_end_rendering(inst, l3), RHIFT_OK);
    b = tex_barrier(tex, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
    EXPECT(api->cmd_barrier(inst, l3, &b, 1), RHIFT_OK);
    RhiftBufferTextureCopy area3 = { .size = sizeof area3, .texture = tex, .x = 8, .y = 8, .width = 48, .height = 48,
                                     .buffer = rb, .row_pitch = PITCH };
    EXPECT(api->cmd_copy_texture_to_buffer(inst, l3, &area3), RHIFT_OK);
    EXPECT(api->command_list_end(inst, l3), RHIFT_OK);
    sub.lists = &l3; sub.list_count = 1;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    if (img) {
        expect_pixel(img, 8, 8, 8, 8, RED, __LINE__); /* area corners + centre: drawn after the discard */
        expect_pixel(img, 8, 8, 55, 8, RED, __LINE__);
        expect_pixel(img, 8, 8, 8, 55, RED, __LINE__);
        expect_pixel(img, 8, 8, 55, 55, RED, __LINE__);
        expect_pixel(img, 8, 8, 32, 32, RED, __LINE__);
    }

    /* Live pool + recording list + objects at device destroy (the cascade drains + frees them). */
    RhiftCommandList open = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &open), RHIFT_OK);
    EXPECT(api->cmd_barrier(inst, open, &b, 0), RHIFT_OK);
}

/* 2.4b: buffer -> texture -> buffer round trip through mip 1 (B1 copy struct). A 16x16 RGBA8 texture with 2 mips:
   distinct patterns uploaded to mip 0 (staging offset 0) and mip 1 (offset 4096), then mip 0, mip 1 and a mip-1
   sub-rect (2,3 4x2, zero width / height elsewhere = to the edge) read back at offsets 0 / 4096 / 6144. A backend that
   ignored `mip` would read mip 0's pattern (or garbage) for mip 1. */
#define MIP_TEX 16u
static uint32_t mip_texel(uint32_t mip, uint32_t x, uint32_t y)
{
    return (uint32_t)(0x5A + mip) | (x << 8) | (y << 16) | ((mip + 1u) << 24);
}

static void expect_mip_rows(const uint8_t *img, uint32_t mip, uint32_t x0, uint32_t y0, uint32_t w, uint32_t h,
                            int line)
{
    int bad = 0;
    for (uint32_t y = 0; y < h; y++)
        for (uint32_t x = 0; x < w; x++) {
            uint32_t got;
            memcpy(&got, img + (size_t)y * PITCH + (size_t)x * 4, 4);
            if (got != mip_texel(mip, x0 + x, y0 + y) && !bad++)
                fprintf(stderr, "%s:%d: mip %u texel (%u,%u) = %08x, want %08x\n", __FILE__, line, mip, x0 + x,
                        y0 + y, got, mip_texel(mip, x0 + x, y0 + y));
        }
    EXPECT_TRUE(bad == 0);
}

static void test_mip_copy(RhiftInstance inst, RhiftDevice dev)
{
    RhiftQueue q = { 0 };
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    RhiftCommandPool pool = { 0 };
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &pool), RHIFT_OK);
    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.format = RHIFT_FORMAT_RGBA8_UNORM;
    td.usage = RHIFT_TEXTURE_USAGE_COPY_DST | RHIFT_TEXTURE_USAGE_COPY_SRC;
    td.width = MIP_TEX;
    td.height = MIP_TEX;
    td.mip_count = 2;
    RhiftTexture tex = { 0 };
    EXPECT(api->texture_create(inst, dev, &td, &tex), RHIFT_OK);
    RhiftBufferDesc sd = { sizeof sd, RHIFT_BUFFER_USAGE_COPY_SRC, 8192, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer staging = { 0 };
    EXPECT(api->buffer_create(inst, dev, &sd, &staging), RHIFT_OK);
    RhiftBufferDesc rd = { sizeof rd, RHIFT_BUFFER_USAGE_COPY_DST, 8192, RHIFT_MEMORY_READBACK, 0 };
    RhiftBuffer rb = { 0 };
    EXPECT(api->buffer_create(inst, dev, &rd, &rb), RHIFT_OK);
    void *mapped = NULL;
    EXPECT(api->buffer_map(inst, dev, rb, &mapped), RHIFT_OK);
    uint32_t row[MIP_TEX];
    for (uint32_t mip = 0; mip < 2; mip++) {
        uint32_t n = MIP_TEX >> mip;
        for (uint32_t y = 0; y < n; y++) {
            for (uint32_t x = 0; x < n; x++) row[x] = mip_texel(mip, x, y);
            EXPECT(api->buffer_write(inst, dev, staging, mip * 4096ull + (uint64_t)y * PITCH, row, n * 4), RHIFT_OK);
        }
    }

    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList list = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    RhiftBarrier b = tex_barrier(tex, 0, RHIFT_ACCESS_BIT_COPY_DST);
    b.flags = RHIFT_BARRIER_FLAG_DISCARD;
    EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
    RhiftBufferTextureCopy c;
    memset(&c, 0, sizeof c);
    c.size = sizeof c;
    c.texture = tex;
    c.buffer = staging;
    c.row_pitch = PITCH;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &c), RHIFT_OK); /* mip 0, whole */
    c.mip = 1; c.offset = 4096;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &c), RHIFT_OK); /* mip 1, whole (8x8) */
    c.width = 9;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &c), RHIFT_INVALID_ARG); /* past mip 1 */
    c.width = 0;
    b = tex_barrier(tex, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_COPY_SRC);
    EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
    c.buffer = rb;
    c.mip = 0; c.offset = 0;
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &c), RHIFT_OK);
    c.mip = 1; c.offset = 4096;
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &c), RHIFT_OK);
    c.offset = 6144; c.x = 2; c.y = 3; c.width = 4; c.height = 2;
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &c), RHIFT_OK);
    RhiftBarrier hb;
    memset(&hb, 0, sizeof hb);
    hb.kind = RHIFT_BARRIER_KIND_BUFFER; hb.handle = rb.v;
    hb.access_before = RHIFT_ACCESS_BIT_COPY_DST; hb.access_after = RHIFT_ACCESS_BIT_HOST_READ;
    EXPECT(api->cmd_barrier(inst, list, &hb, 1), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    RhiftSubmitDesc sub;
    memset(&sub, 0, sizeof sub);
    sub.size = sizeof sub;
    sub.lists = &list; sub.list_count = 1;
    uint64_t serial = 0;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    const uint8_t *img = (const uint8_t *)mapped;
    if (img) {
        expect_mip_rows(img, 0, 0, 0, MIP_TEX, MIP_TEX, __LINE__);
        expect_mip_rows(img + 4096, 1, 0, 0, MIP_TEX / 2, MIP_TEX / 2, __LINE__);
        expect_mip_rows(img + 6144, 1, 2, 3, 4, 2, __LINE__);
    }
    EXPECT(api->command_pool_destroy(inst, dev, pool), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, dev, rb), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, dev, staging), RHIFT_OK);
    EXPECT(api->texture_destroy(inst, dev, tex), RHIFT_OK);
}

static RhiftBarrier buf_barrier(RhiftBuffer b, uint32_t before, uint32_t after)
{
    RhiftBarrier r;
    memset(&r, 0, sizeof r);
    r.kind = RHIFT_BARRIER_KIND_BUFFER;
    r.handle = b.v;
    r.access_before = before;
    r.access_after = after;
    return r;
}

/* Frame `frame` of test_buffer_decay into `list`: dev -> rb[frame * 16] (what the previous frame wrote), then
   dev <- staging[(frame + 1) * 16], leaving the buffer in COPY_DST (a write state) across the submit. Frame 0 first
   fills it from staging[0] (before = 0: never used). */
static void decay_frame(RhiftInstance inst, RhiftCommandList list, RhiftBuffer dev_buf, RhiftBuffer staging,
                        RhiftBuffer rb, uint32_t frame)
{
    RhiftBarrier b;
    if (frame == 0) {
        b = buf_barrier(dev_buf, 0, RHIFT_ACCESS_BIT_COPY_DST);
        EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
        EXPECT(api->cmd_copy_buffer(inst, list, staging, 0, dev_buf, 0, 16), RHIFT_OK);
    }
    b = buf_barrier(dev_buf, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_COPY_SRC);
    EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, dev_buf, 0, rb, frame * 16ull, 16), RHIFT_OK);
    b = buf_barrier(dev_buf, RHIFT_ACCESS_BIT_COPY_SRC, RHIFT_ACCESS_BIT_COPY_DST);
    EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, staging, (frame + 1) * 16ull, dev_buf, 0, 16), RHIFT_OK);
}

/* H.1 B2: a DEVICE buffer barriered across submits. D3D12 legacy barriers: buffers decay to COMMON after every
   ExecuteCommandLists, so the host's `before` (COPY_SRC, the last state it recorded) is not the buffer's state at the
   next submit; the backend must use COMMON for the first barrier per buffer per list (debug layer: before-state
   mismatch ERROR otherwise). Three submits (frames 1, 2 alone; frames 3 + 4 two lists in one submit), each frame
   writes a distinct 16-byte pattern through the buffer into its own readback slot. */
static void test_buffer_decay(RhiftInstance inst, RhiftDevice dev)
{
    RhiftQueue q = { 0 };
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    RhiftCommandPool pool = { 0 };
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &pool), RHIFT_OK);
    RhiftBufferDesc dd = { sizeof dd, RHIFT_BUFFER_USAGE_COPY_SRC | RHIFT_BUFFER_USAGE_COPY_DST, 256, RHIFT_MEMORY_DEVICE, 0 };
    RhiftBuffer dev_buf = { 0 };
    EXPECT(api->buffer_create(inst, dev, &dd, &dev_buf), RHIFT_OK);
    RhiftBufferDesc sd = { sizeof sd, RHIFT_BUFFER_USAGE_COPY_SRC, 256, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer staging = { 0 };
    EXPECT(api->buffer_create(inst, dev, &sd, &staging), RHIFT_OK);
    RhiftBufferDesc rd = { sizeof rd, RHIFT_BUFFER_USAGE_COPY_DST, 256, RHIFT_MEMORY_READBACK, 0 };
    RhiftBuffer rb = { 0 };
    EXPECT(api->buffer_create(inst, dev, &rd, &rb), RHIFT_OK);
    uint8_t pattern[80];
    for (int i = 0; i < 80; i++) pattern[i] = (uint8_t)(0x10 + i * 3);
    EXPECT(api->buffer_write(inst, dev, staging, 0, pattern, sizeof pattern), RHIFT_OK);
    void *mapped = NULL;
    EXPECT(api->buffer_map(inst, dev, rb, &mapped), RHIFT_OK);
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    uint64_t serial = 0;
    int errors0, warnings0;
    gpu_log_counts(&errors0, &warnings0);
    for (int submit = 0; submit < 3; submit++) {
        RhiftCommandList lists[2] = { { 0 }, { 0 } };
        uint32_t n = submit == 2 ? 2 : 1;
        for (uint32_t i = 0; i < n; i++) {
            uint32_t frame = (uint32_t)submit + i; /* 0, 1, 2 + 3 */
            EXPECT(api->command_list_begin(inst, pool, &cd, &lists[i]), RHIFT_OK);
            decay_frame(inst, lists[i], dev_buf, staging, rb, frame);
            if (frame == 3) {
                RhiftBarrier hb = buf_barrier(rb, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
                EXPECT(api->cmd_barrier(inst, lists[i], &hb, 1), RHIFT_OK);
            }
            EXPECT(api->command_list_end(inst, lists[i]), RHIFT_OK);
        }
        RhiftSubmitDesc sub;
        memset(&sub, 0, sizeof sub);
        sub.size = sizeof sub;
        sub.lists = lists; sub.list_count = n;
        EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
        EXPECT(api->queue_wait(inst, dev, q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    }
    int errors1, warnings1;
    gpu_log_counts(&errors1, &warnings1);
    EXPECT_TRUE(errors1 == errors0); /* debug layer: no before-state mismatch */
    EXPECT_TRUE(mapped && memcmp(mapped, pattern, 64) == 0);
    EXPECT(api->command_pool_destroy(inst, dev, pool), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, dev, rb), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, dev, staging), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, dev, dev_buf), RHIFT_OK);
}

/* H.1 C1: a CLEAR of an integer (R32_UINT) target takes RhiftColorAttachment.clear by the D3D rule: truncate toward
   zero, clamp to the format's range, NaN -> 0. Vulkan used to write the float bits (1.0 -> 0x3F800000). One list: per
   case clear a 4x4 target, copy it to its own 1 KiB readback slot; every texel of slot k must equal want[k]. One
   target per case created with that case's clear value (H.1 B10: canonicalized like the clear), so the D3D12 debug
   layer raises no "no clear value" / mismatch WARNING. */
static void test_uint_clear(RhiftInstance inst, RhiftDevice dev)
{
    enum { CASES = 7, SLOT = 1024 };
    /* In range here; the saturating cases are golden.c test_uint_clear_range (H.1 B10). */
    static const float clear[CASES] = { 1.0f, 7.0f, 2147483648.0f, 7.9f, -3.0f, 4294967040.0f, 0.0f };
    static const uint32_t want[CASES] = { 1u, 7u, 0x80000000u, 7u, 0u, 0xFFFFFF00u, 0u };
    RhiftQueue q = { 0 };
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    RhiftCommandPool pool = { 0 };
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &pool), RHIFT_OK);
    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.format = RHIFT_FORMAT_R32_UINT;
    td.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT | RHIFT_TEXTURE_USAGE_COPY_SRC;
    td.width = 4;
    td.height = 4;
    td.flags = RHIFT_TEXTURE_FLAG_CLEAR_VALUE;
    RhiftTextureViewDesc vd;
    memset(&vd, 0, sizeof vd);
    vd.size = sizeof vd;
    RhiftTexture texs[CASES];
    RhiftTextureView views[CASES];
    memset(texs, 0, sizeof texs);
    memset(views, 0, sizeof views);
    for (uint32_t k = 0; k < CASES; k++) {
        td.clear_color[0] = clear[k];
        EXPECT(api->texture_create(inst, dev, &td, &texs[k]), RHIFT_OK);
        EXPECT(api->texture_view_create(inst, dev, texs[k], &vd, &views[k]), RHIFT_OK);
    }
    RhiftBufferDesc rd = { sizeof rd, RHIFT_BUFFER_USAGE_COPY_DST, CASES * SLOT, RHIFT_MEMORY_READBACK, 0 };
    RhiftBuffer rb = { 0 };
    EXPECT(api->buffer_create(inst, dev, &rd, &rb), RHIFT_OK);
    void *mapped = NULL;
    EXPECT(api->buffer_map(inst, dev, rb, &mapped), RHIFT_OK);

    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList list = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    int e0, w0, e1, w1;
    gpu_log_counts(&e0, &w0);
    for (uint32_t k = 0; k < CASES; k++) {
        RhiftTexture tex = texs[k];
        RhiftBarrier b = tex_barrier(tex, 0, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
        b.flags = RHIFT_BARRIER_FLAG_DISCARD;
        EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
        RhiftColorAttachment ca;
        memset(&ca, 0, sizeof ca);
        ca.view = views[k];
        ca.load_op = RHIFT_LOAD_OP_CLEAR;
        ca.store_op = RHIFT_STORE_OP_STORE;
        ca.clear[0] = clear[k];
        RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, 4, 4 }, &ca, 1, 0 };
        EXPECT(api->cmd_begin_rendering(inst, list, &rdesc), RHIFT_OK);
        EXPECT(api->cmd_end_rendering(inst, list), RHIFT_OK);
        b = tex_barrier(tex, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
        EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
        RhiftBufferTextureCopy c;
        memset(&c, 0, sizeof c);
        c.size = sizeof c;
        c.texture = tex;
        c.buffer = rb;
        c.row_pitch = PITCH;
        c.offset = (uint64_t)k * SLOT;
        EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &c), RHIFT_OK);
    }
    gpu_log_counts(&e1, &w1);
    EXPECT_TRUE(w1 == w0); /* every clear matches its target's clear value */
    RhiftBarrier hb;
    memset(&hb, 0, sizeof hb);
    hb.kind = RHIFT_BARRIER_KIND_BUFFER; hb.handle = rb.v;
    hb.access_before = RHIFT_ACCESS_BIT_COPY_DST; hb.access_after = RHIFT_ACCESS_BIT_HOST_READ;
    EXPECT(api->cmd_barrier(inst, list, &hb, 1), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    RhiftSubmitDesc sub;
    memset(&sub, 0, sizeof sub);
    sub.size = sizeof sub;
    sub.lists = &list; sub.list_count = 1;
    uint64_t serial = 0;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    if (mapped) {
        for (uint32_t k = 0; k < CASES; k++) {
            int bad = 0;
            uint32_t got = 0;
            for (uint32_t y = 0; y < 4; y++) {
                for (uint32_t x = 0; x < 4; x++) {
                    memcpy(&got, (const uint8_t *)mapped + k * SLOT + y * PITCH + x * 4, 4);
                    bad += got != want[k];
                }
            }
            if (bad) printf("  R32_UINT clear %g: got %08X, want %08X\n", (double)clear[k], got, want[k]);
            EXPECT_TRUE(bad == 0);
        }
    }
    EXPECT(api->command_pool_destroy(inst, dev, pool), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, dev, rb), RHIFT_OK);
    for (uint32_t k = 0; k < CASES; k++) {
        EXPECT(api->texture_view_destroy(inst, dev, views[k]), RHIFT_OK);
        EXPECT(api->texture_destroy(inst, dev, texs[k]), RHIFT_OK);
    }
}

/* live: device_destroy logs a live-object check (D3D12: DEBUG only; Vulkan: always). */
/* live: device_destroy logs a live-object check (D3D12: DEBUG only; Vulkan: always). */
static const Blob *g_sweep_blobs;
static void sweep_render(RhiftInstance inst, RhiftDevice dev) { test_render(inst, dev, g_sweep_blobs); }

static void test_device(RhiftInstance inst, uint32_t adapter, int live, const Blob *blobs)
{
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice dev = { 0 };
    int live_before = g_log.live_lines;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    report_barrier_model(api, inst, dev, test_backend());
    test_render(inst, dev, blobs);
    test_mip_copy(inst, dev);
    test_buffer_decay(inst, dev);
    test_uint_clear(inst, dev);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    if (live) {
        EXPECT_TRUE(g_log.live_lines == live_before + 1);
        EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
}

int main(void)
{
    g_test = "gpu_command";
    gpu_log_init();
    setvbuf(stdout, NULL, _IONBF, 0);
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    if (!api) return 255;
    uint32_t backend = test_backend();
    int hw = test_wants_hw();

    /* Blobs in the backend's container: SPIR-V on Vulkan, DXIL on D3D12. */
    int vk = backend == RHIFT_BACKEND_VULKAN;
    Blob blobs[3];
    int loaded = load_blob(GPU_SHADERS_BLOB_TRI_VS, vk, &blobs[0]);
    loaded &= load_blob(GPU_SHADERS_BLOB_ATTR_VS, vk, &blobs[1]);
    loaded &= load_blob(GPU_SHADERS_BLOB_TRI_PS, vk, &blobs[2]);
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
    if (s == RHIFT_OK && loaded && sweep_env_on("RHIFT_TEST_ALLOC_SWEEP")) {
        EXPECT(api->instance_destroy(inst), RHIFT_OK);
        g_sweep_blobs = blobs;
        static const char *const names[] = { "render", "mip_copy", "buffer_decay", "uint_clear" };
        static const SweepBody bodies[] = { sweep_render, test_mip_copy, test_buffer_decay, test_uint_clear };
        int f = sweep_all(api, backend, debug ? RHIFT_INSTANCE_FLAG_DEBUG : 0, hw, names, bodies, 4);
        for (int i = 0; i < 3; i++) free(blobs[i].bytes);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : f;
    }
    if (s != RHIFT_OK) {
        fprintf(stderr, "gpu_command: instance_create failed (%d); %d checks, %d failed\n", s, g_run, g_failed);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : 1;
    }

    uint32_t adapter = UINT32_MAX;
    if (loaded) {
        adapter = pick_adapter(api, inst, hw);
        if (adapter == UINT32_MAX) printf("  SKIP command: no %s adapter\n", hw ? "hardware" : "software");
    }
    int ran = adapter != UINT32_MAX;
    if (ran) {
        RhiftAdapterInfo info;
        memset(&info, 0, sizeof info);
        info.size = sizeof info;
        api->adapter_info(inst, adapter, &info);
        printf("  testing adapter %u: %s\n", adapter, info.name);
        test_device(inst, adapter, debug || vk, blobs);
    }
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    for (int i = 0; i < 3; i++) free(blobs[i].bytes);

    int errors, warnings;
    gpu_log_counts(&errors, &warnings);
    EXPECT_TRUE(errors == 0);
    EXPECT_TRUE(g_log.bad_lines == 0);
    printf("gpu_command: %d checks, %d failed (backend %s, adapter %s, debug %s, device %s, %d errors, %d warnings)\n",
           g_run, g_failed, backend == RHIFT_BACKEND_D3D12 ? "d3d12" : "vulkan", hw ? "hw" : "warp",
           debug ? "on" : "off", ran ? "ran" : "skipped", errors, warnings);
    if (g_log.live_lines) printf("  last live check: %s\n", g_log.live);
    return g_failed > 200 ? 200 : g_failed;
}
