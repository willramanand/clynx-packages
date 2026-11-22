/* M1 step 1.10 P manual demo: a triangle in a host-owned, resizable Win32 window, presented through rhift.h only.
   The gate compiles + import-checks it and runs only its `blobs` mode (sha256-verified blob load, no window). Run: pwsh -NoProfile -File tools/demo.ps1 [-Adapter hw]
   [-Backend d3d12|vulkan] [-Frames N]. Close the window (or Esc) to quit. Resize / minimize the window: WM_SIZE ->
   swapchain_resize; an OUT_OF_DATE acquire / present / resize (Vulkan surface moved on) -> resize again.
   Environment as the GPU tests: RHIFT_TEST_BACKEND (d3d12 | vulkan), RHIFT_TEST_ADAPTER (warp | hw). Optional argv[1] =
   frame count, then exit (0 = until closed); argv[1] = blobs: verify the shader blobs, then exit. Exit code 0 = clean (no failed calls, no ERROR log lines).
   H0d options (environment, set by tools/demo.ps1): RHIFT_DEMO_PRESENT fifo | mailbox | immediate (-Present),
   RHIFT_DEMO_WAITABLE=1 (-Waitable: WAITABLE max_latency 1, acquire waits with a 2 s timeout; wait_ns stats printed),
   RHIFT_DEMO_DCOMP=1 (-DComp: WS_EX_NOREDIRECTIONBITMAP window, composition DCOMP + PREMULTIPLIED, a half-transparent
   clear: the desktop shows through around the opaque triangle). A refused shape prints its status (create = query). */
#include "../gpu/gpu_common.h"
#include "../gpu/gpu_blob.h"
#include <math.h>

static const RhiftApiV1 *api;
static const RhiftCommandPoolDesc g_pool_desc = { sizeof(RhiftCommandPoolDesc), 0, RHIFT_QUEUE_GRAPHICS, 0, 0 };
static int g_quit, g_resized;
static uint32_t g_w = 640, g_h = 480;

static LRESULT CALLBACK wnd_proc(HWND h, UINT m, WPARAM w, LPARAM l)
{
    switch (m) {
    case WM_SIZE:
        g_w = LOWORD(l);
        g_h = HIWORD(l);
        g_resized = 1;
        return 0;
    case WM_KEYDOWN:
        if (w == VK_ESCAPE) g_quit = 1;
        return 0;
    case WM_CLOSE: /* the window outlives the swapchain (host contract): quit the loop, destroy after the device */
        g_quit = 1;
        return 0;
    default: return DefWindowProcW(h, m, w, l);
    }
}

static void pump(void)
{
    MSG msg;
    while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
}

/* Shader blobs load through gpu_blob.h (H.2c, R135): read + SHA-256 checked against gpu_shaders.h's generated
   table, so a stale or edited blob is refused before it reaches the driver. Container per backend. */
static int demo_blob(uint32_t index, int vk, RhiftShaderBlob *out)
{
    Blob b;
    if (!load_blob(index, vk, &b)) return 0;
    out->bytes = b.bytes;
    out->byte_size = b.size;
    out->entry = gpu_shaders_blobs[index].entry;
    return 1;
}

/* `triangle_window blobs`: load + verify every blob the demo uses in both containers, then exit (no window, no
   device). The gate runs it on the committed blobs (exit 0) and on a tampered copy (refused, exit 1). */
static int check_blobs(void)
{
    static const uint32_t used[2] = { GPU_SHADERS_BLOB_ATTR_VS, GPU_SHADERS_BLOB_TRI_PS };
    int ok = 0;
    for (int i = 0; i < 2; i++)
        for (int vk = 0; vk < 2; vk++) {
            RhiftShaderBlob blob;
            if (demo_blob(used[i], vk, &blob)) {
                ok++;
                free((void *)blob.bytes);
            }
        }
    printf("demo blobs: %d of 4 verified\n", ok);
    return ok == 4 ? 0 : 1;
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

int main(int argc, char **argv)
{
    g_test = "demo";
    gpu_log_init();
    if (argc > 1 && !strcmp(argv[1], "blobs")) return check_blobs();
    long frames_wanted = argc > 1 ? strtol(argv[1], NULL, 10) : 0;
    const char *mode_env = env_or("RHIFT_DEMO_PRESENT", "fifo");
    uint32_t mode = RHIFT_PRESENT_FIFO;
    if (!strcmp(mode_env, "mailbox")) mode = RHIFT_PRESENT_MAILBOX;
    else if (!strcmp(mode_env, "immediate")) mode = RHIFT_PRESENT_IMMEDIATE;
    int waitable = !strcmp(env_or("RHIFT_DEMO_WAITABLE", "0"), "1");
    int dcomp = !strcmp(env_or("RHIFT_DEMO_DCOMP", "0"), "1");
    static const char *mode_names[3] = { "fifo", "mailbox", "immediate" };
    printf("demo: present %s%s%s\n", mode_names[mode], waitable ? ", waitable (latency 1)" : "",
           dcomp ? ", dcomp + premultiplied" : "");
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    if (!api) return 1;
    uint32_t backend = test_backend();
    int vk = backend == RHIFT_BACKEND_VULKAN;
    RhiftShaderBlob vs, ps;
    memset(&vs, 0, sizeof vs);
    memset(&ps, 0, sizeof ps);
    if (!demo_blob(GPU_SHADERS_BLOB_ATTR_VS, vk, &vs) || !demo_blob(GPU_SHADERS_BLOB_TRI_PS, vk, &ps)) {
        free((void *)vs.bytes);
        return 1;
    }

    RhiftInstanceDesc id = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG);
    RhiftInstance inst = NULL;
    RhiftStatus s = api->instance_create(&id, &inst);
    if (s == RHIFT_UNSUPPORTED) {
        id = instance_desc(backend, 0);
        s = api->instance_create(&id, &inst);
    }
    if (s != RHIFT_OK) {
        fprintf(stderr, "demo: instance_create -> %d\n", s);
        return 1;
    }
    uint32_t adapter = pick_adapter(api, inst, test_wants_hw());
    if (adapter == UINT32_MAX) {
        fprintf(stderr, "demo: no matching adapter (RHIFT_TEST_ADAPTER)\n");
        api->instance_destroy(inst);
        return 1;
    }
    RhiftAdapterInfo info;
    memset(&info, 0, sizeof info);
    info.size = sizeof info;
    api->adapter_info(inst, adapter, &info);
    printf("demo: adapter %u: %s\n", adapter, info.name);

    /* Host window: Rhift never makes one. Client area g_w x g_h. */
    WNDCLASSEXW wc;
    memset(&wc, 0, sizeof wc);
    wc.cbSize = sizeof wc;
    wc.lpfnWndProc = wnd_proc;
    wc.hInstance = GetModuleHandleW(NULL);
    wc.hCursor = LoadCursorW(NULL, (LPCWSTR)IDC_ARROW);
    wc.lpszClassName = L"RhiftTriangleDemo";
    RegisterClassExW(&wc);
    RECT r = { 0, 0, (LONG)g_w, (LONG)g_h };
    AdjustWindowRect(&r, WS_OVERLAPPEDWINDOW, FALSE);
    HWND wnd = CreateWindowExW(dcomp ? WS_EX_NOREDIRECTIONBITMAP : 0, wc.lpszClassName, L"Rhift triangle (1.10 P, H0d)",
                               WS_OVERLAPPEDWINDOW, CW_USEDEFAULT,
                               CW_USEDEFAULT, r.right - r.left, r.bottom - r.top, NULL, NULL, wc.hInstance, NULL);
    if (!wnd) {
        fprintf(stderr, "demo: CreateWindowExW failed\n");
        api->instance_destroy(inst);
        return 1;
    }
    ShowWindow(wnd, SW_SHOW);
    pump();
    g_resized = 0;
    RECT cr;
    GetClientRect(wnd, &cr);
    g_w = (uint32_t)cr.right;
    g_h = (uint32_t)cr.bottom;

    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice dev = { 0 };
    RhiftQueue q = { 0 };
    RhiftCommandPool pool = { 0 };
    RhiftBuffer vb = { 0 };
    RhiftPipelineLayout layout = { 0 };
    RhiftPipeline pipe = { 0 };
    RhiftSwapchain sc = { 0 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &pool), RHIFT_OK);

    gpu_shaders_attr_vs_vertex verts[3];
    memset(verts, 0, sizeof verts);
    const float pos[3][2] = { { 0.0f, 0.6f }, { 0.52f, -0.3f }, { -0.52f, -0.3f } }; /* clockwise on screen */
    for (int i = 0; i < 3; i++) {
        verts[i].position[0] = pos[i][0];
        verts[i].position[1] = pos[i][1];
    }
    RhiftBufferDesc vbd = { sizeof vbd, RHIFT_BUFFER_USAGE_VERTEX, sizeof verts, RHIFT_MEMORY_UPLOAD, 0 };
    EXPECT(api->buffer_create(inst, dev, &vbd, &vb), RHIFT_OK);
    EXPECT(api->buffer_write(inst, dev, vb, 0, verts, sizeof verts), RHIFT_OK);
    RhiftPushConstantsDesc push = { GPU_SHADERS_TRI_PUSH_SIZE, GPU_SHADERS_TRI_PUSH_D3D_SPACE,
                                    GPU_SHADERS_TRI_PUSH_D3D_REGISTER, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, &push, NULL, 0, 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &layout), RHIFT_OK);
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
    pd.layout = layout;
    pd.vertex = vs;
    pd.fragment = ps;
    pd.streams = &stream;
    pd.stream_count = 1;
    pd.attrs = attrs;
    pd.attr_count = 2;
    pd.cull_mode = RHIFT_CULL_NONE;
    pd.front_face = RHIFT_FRONT_FACE_CW;
    pd.color_count = 1;
    pd.colors[0].format = RHIFT_FORMAT_BGRA8_SRGB;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pipe), RHIFT_OK);

    RhiftSwapchainDesc sd;
    memset(&sd, 0, sizeof sd);
    sd.size = sizeof sd;
    sd.window.kind = RHIFT_WINDOW_WIN32_HWND;
    sd.window.window = wnd;
    sd.window.display = GetModuleHandleW(NULL);
    sd.width = g_w ? g_w : 1;
    sd.height = g_h ? g_h : 1;
    sd.format = RHIFT_FORMAT_BGRA8_UNORM;
    sd.view_format = RHIFT_FORMAT_BGRA8_SRGB; /* sRGB view on UNORM images: the flip-model sRGB path */
    sd.view_formats[0] = RHIFT_FORMAT_BGRA8_SRGB;
    sd.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT;
    sd.present_mode = mode;
    if (waitable) {
        sd.flags = RHIFT_SWAPCHAIN_FLAG_WAITABLE;
        sd.max_latency = 1;
    }
    if (dcomp) {
        sd.composition = RHIFT_COMPOSITION_DCOMP;
        sd.alpha = RHIFT_ALPHA_PREMULTIPLIED;
    }
    s = api->swapchain_create(inst, dev, q, &sd, &sc);
    if (s == RHIFT_UNSUPPORTED) printf("demo: swapchain_create UNSUPPORTED for this shape (reason in the INFO line above)\n");
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK || g_failed) g_quit = 1;

    uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 }; /* per image: 0 after create / resize, PRESENT after use */
    long frames = 0, skipped = 0, suboptimal = 0;
    uint64_t wait_total = 0, wait_max = 0;
    const uint64_t timeout = waitable ? 2000000000ull : RHIFT_TIMEOUT_INFINITE; /* WAITABLE: acquire waits, bounded */
    double t0 = now_ms(), last_report = t0;
    while (!g_quit && (!frames_wanted || frames < frames_wanted)) {
        pump();
        if (g_quit) break;
        if (g_resized) {
            g_resized = 0;
            s = api->swapchain_resize(inst, dev, sc, g_w, g_h); /* 0 x 0 (minimized): NOT_READY after */
            memset(access, 0, sizeof access);
            if (s == RHIFT_OUT_OF_DATE) { /* window moved on during a drag (Vulkan): retry with the next size */
                g_resized = 1;
                gpu_sleep_ms(1);
                continue;
            }
            EXPECT(s, RHIFT_OK);
        }
        RhiftSwapchainImage im;
        memset(&im, 0, sizeof im);
        im.size = sizeof im;
        s = api->swapchain_acquire(inst, dev, sc, timeout, &im);
        if (s == RHIFT_NOT_READY) { /* minimized / occluded */
            skipped++;
            gpu_sleep_ms(16);
            continue;
        }
        if (s == RHIFT_OUT_OF_DATE) { /* surface changed under the swapchain (Vulkan): resize to the window's extent */
            g_resized = 1;
            continue;
        }
        EXPECT(s, RHIFT_OK);
        if (s != RHIFT_OK) break;
        wait_total += im.wait_ns;
        if (im.wait_ns > wait_max) wait_max = im.wait_ns;
        if (im.flags & RHIFT_SWAPCHAIN_IMAGE_FLAG_SUBOPTIMAL) {
            suboptimal++;
            g_resized = 1; /* the window extent moved on: resize at the next frame */
        }
        uint32_t slot = im.index % RHIFT_MAX_SWAPCHAIN_IMAGES;

        double t = (now_ms() - t0) / 1000.0;
        RhiftCommandListDesc cd = { sizeof cd, 0 };
        RhiftCommandList l = { 0 };
        EXPECT(api->command_list_begin(inst, pool, &cd, &l), RHIFT_OK);
        RhiftBarrier b = tex_barrier(im.texture, access[slot], RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
        b.flags = RHIFT_BARRIER_FLAG_DISCARD;
        EXPECT(api->cmd_barrier(inst, l, &b, 1), RHIFT_OK);
        RhiftColorAttachment ca;
        memset(&ca, 0, sizeof ca);
        ca.view = im.view;
        ca.load_op = RHIFT_LOAD_OP_CLEAR;
        ca.store_op = RHIFT_STORE_OP_STORE;
        ca.clear[0] = 0.02f;
        ca.clear[1] = 0.03f;
        ca.clear[2] = 0.06f;
        ca.clear[3] = 1.0f;
        if (dcomp) { /* premultiplied: rgb already times alpha */
            for (int c = 0; c < 3; c++) ca.clear[c] *= 0.5f;
            ca.clear[3] = 0.5f;
        }
        RhiftRenderingDesc rd = { sizeof rd, 0, { 0, 0, g_w, g_h }, &ca, 1, 0 };
        EXPECT(api->cmd_begin_rendering(inst, l, &rd), RHIFT_OK);
        uint64_t off = 0;
        EXPECT(api->cmd_set_pipeline(inst, l, pipe), RHIFT_OK);
        EXPECT(api->cmd_bind_vertex_buffers(inst, l, 0, 1, &vb, &off), RHIFT_OK);
        Push p;
        memset(&p, 0, sizeof p);
        p.color[0] = 0.5f + 0.5f * (float)sin(t * 1.3);
        p.color[1] = 0.5f + 0.5f * (float)sin(t * 1.7 + 2.0);
        p.color[2] = 0.5f + 0.5f * (float)sin(t * 2.1 + 4.0);
        p.color[3] = 1.0f;
        float aspect = g_h ? (float)g_w / (float)g_h : 1.0f;
        p.scale[0] = aspect > 1.0f ? 1.0f / aspect : 1.0f; /* keep the triangle's shape on any window extent */
        p.scale[1] = aspect > 1.0f ? 1.0f : aspect;
        p.offset[0] = 0.25f * (float)cos(t) * p.scale[0];
        p.offset[1] = 0.25f * (float)sin(t) * p.scale[1];
        EXPECT(api->cmd_push_constants(inst, l, 0, sizeof p, &p), RHIFT_OK);
        EXPECT(api->cmd_draw(inst, l, 3, 1, 0, 0), RHIFT_OK);
        EXPECT(api->cmd_end_rendering(inst, l), RHIFT_OK);
        b = tex_barrier(im.texture, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_PRESENT);
        EXPECT(api->cmd_barrier(inst, l, &b, 1), RHIFT_OK);
        EXPECT(api->command_list_end(inst, l), RHIFT_OK);
        RhiftSubmitDesc sub;
        memset(&sub, 0, sizeof sub);
        sub.size = sizeof sub;
        sub.lists = &l;
        sub.list_count = 1;
        sub.swapchains = &sc;
        sub.swapchain_count = 1;
        uint64_t serial = 0;
        EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
        access[slot] = RHIFT_ACCESS_BIT_PRESENT;
        s = api->swapchain_present(inst, dev, sc); /* FIFO: paces to the display */
        if (s == RHIFT_OUT_OF_DATE) g_resized = 1;
        else if (s != RHIFT_NOT_READY) EXPECT(s, RHIFT_OK);
        frames++;
        if (g_failed) break;
        double now = now_ms();
        if (now - last_report >= 2000.0) {
            printf("demo: %ld frames, %ld skipped (minimized / occluded), %u x %u", frames, skipped, g_w, g_h);
            if (waitable && frames)
                printf(", acquire wait avg %.3f ms max %.3f ms", (double)wait_total / (double)frames / 1e6, (double)wait_max / 1e6);
            printf("\n");
            last_report = now;
        }
    }

    EXPECT(api->device_destroy(inst, dev), RHIFT_OK); /* cascade: swapchain + images, pipeline, buffer, pool */
    DestroyWindow(wnd); /* after the swapchain: the host's window outlives it */
    pump();
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    free((void *)vs.bytes);
    free((void *)ps.bytes);
    int errors, warnings;
    gpu_log_counts(&errors, &warnings);
    double secs = (now_ms() - t0) / 1000.0;
    printf("demo: %ld frames (%.1f fps), %ld suboptimal, %d failed calls, %d errors, %d warnings\n", frames,
           secs > 0 ? (double)frames / secs : 0.0, suboptimal, g_failed, errors, warnings);
    if (waitable && frames)
        printf("demo: acquire wait avg %.3f ms max %.3f ms over %ld frames\n", (double)wait_total / (double)frames / 1e6,
               (double)wait_max / 1e6, frames);
    return g_failed || errors ? 1 : 0;
}
