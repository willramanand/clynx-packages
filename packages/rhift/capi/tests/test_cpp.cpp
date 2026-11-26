// G4 Modern C++20/C++23 RAII Wrapper Host Test
// Compiled TWICE: -std=c++20 -fno-exceptions -Wall -Wextra -Werror
//             and -std=c++23 -fno-exceptions -Wall -Wextra -Werror
#include "rhift.hpp"

#include <array>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

#define CHECK(cond, msg)                                                                           \
    do {                                                                                           \
        if (!(cond)) {                                                                             \
            std::fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, (msg));                   \
            std::exit(1);                                                                          \
        }                                                                                          \
    } while (0)

static std::vector<uint8_t> read_file(const char *path) {
    std::FILE *f = std::fopen(path, "rb");
    CHECK(f != nullptr, path);
    CHECK(std::fseek(f, 0, SEEK_END) == 0, "fseek");
    const long sz = std::ftell(f);
    CHECK(sz > 0, "ftell");
    std::rewind(f);
    std::vector<uint8_t> out(static_cast<size_t>(sz));
    CHECK(std::fread(out.data(), 1, out.size(), f) == out.size(), "fread");
    std::fclose(f);
    return out;
}

static std::span<const uint8_t> pam_pixels(std::span<const uint8_t> pam) {
    static constexpr char kMarker[7] = {'E', 'N', 'D', 'H', 'D', 'R', '\n'};
    for (size_t i = 0; i + 7 <= pam.size(); ++i) {
        if (std::memcmp(pam.data() + i, kMarker, 7) == 0) {
            return pam.subspan(i + 7);
        }
    }
    return {};
}

static void push_f32(std::array<uint8_t, 40> &dst, size_t idx, float v) {
    std::memcpy(dst.data() + idx * 4, &v, 4);
}

static void run_cpp_golden(
    rhift::Backend backend,
    bool want_software,
    bool verify_pixels,
    std::span<const uint8_t> vs_dxil,
    std::span<const uint8_t> ps_dxil,
    std::span<const uint8_t> vs_spv,
    std::span<const uint8_t> ps_spv,
    std::span<const uint8_t> golden_rgba) {
    auto inst_r = rhift::Instance::create({
        .backend = backend,
        .debug = rhift::DebugLevel::Validation,
        .allow_software = true,
    });
    CHECK(inst_r.has_value(), "Instance::create");
    auto inst = std::move(inst_r).value();

    auto count_r = inst.adapter_count();
    CHECK(count_r.has_value() && count_r.value() > 0u, "adapter_count");
    uint32_t chosen = 0u;
    if (want_software) {
        bool found = false;
        for (uint32_t i = 0u; i < count_r.value(); ++i) {
            auto info = inst.adapter_info(i);
            CHECK(info.has_value(), "adapter_info");
            if (info.value().kind == rhift::AdapterKind::Software) {
                chosen = i;
                found = true;
                break;
            }
        }
        CHECK(found, "software adapter found");
    }

    auto dev_r = inst.open_device({.adapter_index = chosen, .frames_in_flight = 2u});
    CHECK(dev_r.has_value(), "open_device");
    auto dev = std::move(dev_r).value();

    // Verify negative error path returns clean Expected error without exceptions.
    auto bad_buf = dev.create_buffer({.size = 0u, .usage = rhift::BufferUsage::CopySrc, .memory = rhift::MemoryUsage::Upload});
    CHECK(!bad_buf.has_value() && bad_buf.error() == rhift::Status::InvalidArg, "zero-size buffer Expected error");

    auto tex_r = dev.create_texture({
        .width = 64u,
        .height = 64u,
        .format = rhift::Format::Rgba8Unorm,
        .usage = rhift::TextureUsage::ColorAttachment | rhift::TextureUsage::CopySrc,
        .clear_color = {0.2f, 0.4f, 0.6f, 1.0f},
    });
    CHECK(tex_r.has_value(), "create_texture");
    auto tex = std::move(tex_r).value();

    auto view_r = dev.create_texture_view(tex);
    CHECK(view_r.has_value(), "create_texture_view");
    auto view = std::move(view_r).value();

    auto rb_r = dev.create_buffer({
        .size = 64u * 256u,
        .usage = rhift::BufferUsage::CopyDst,
        .memory = rhift::MemoryUsage::Readback,
    });
    CHECK(rb_r.has_value(), "create_buffer readback");
    auto rb = std::move(rb_r).value();

    auto pipe_r = dev.create_graphics_pipeline({
        .vs_dxil = vs_dxil,
        .ps_dxil = ps_dxil,
        .vs_spirv = vs_spv,
        .ps_spirv = ps_spv,
        .color_format = rhift::Format::Rgba8Unorm,
        .topology = rhift::Topology::TriangleList,
        .cull = rhift::CullMode::Back,
        .front_face = rhift::FrontFace::CW,
        .push_constant_bytes = 40u,
    });
    CHECK(pipe_r.has_value(), "create_graphics_pipeline");
    auto pipe = std::move(pipe_r).value();

    auto pool_r = dev.create_command_pool(rhift::QueueKind::Graphics);
    CHECK(pool_r.has_value(), "create_command_pool");
    auto pool = std::move(pool_r).value();

    auto cl_r = pool.begin();
    CHECK(cl_r.has_value(), "pool.begin");
    auto cl = std::move(cl_r).value();

    CHECK(cl.texture_barrier(tex, rhift::ResourceState::Undefined, rhift::ResourceState::RenderTarget).has_value(), "barrier rt");
    {
        auto rp_r = cl.begin_render_pass({
            .width = 64u,
            .height = 64u,
            .color_view = view.native(),
            .color_load = rhift::LoadOp::Clear,
            .color_store = rhift::StoreOp::Store,
            .clear_color = {0.2f, 0.4f, 0.6f, 1.0f},
        });
        CHECK(rp_r.has_value(), "begin_render_pass");
        auto rp = std::move(rp_r).value();
        CHECK(rp.set_viewport({.width = 64.0f, .height = 64.0f}).has_value(), "set_viewport");
        CHECK(rp.set_scissor({.width = 64u, .height = 64u}).has_value(), "set_scissor");
        CHECK(rp.set_pipeline(pipe).has_value(), "set_pipeline");

        std::array<uint8_t, 40> pc{};
        push_f32(pc, 0, 1.0f);
        push_f32(pc, 1, 0.8f);
        push_f32(pc, 2, 0.0f);
        push_f32(pc, 3, 1.0f);
        push_f32(pc, 4, -0.75f);
        push_f32(pc, 5, 0.75f);
        push_f32(pc, 6, 0.25f);
        push_f32(pc, 7, 0.75f);
        push_f32(pc, 8, -0.75f);
        push_f32(pc, 9, -0.50f);
        CHECK(rp.set_push_constants(0u, pc).has_value(), "set_push_constants");
        CHECK(rp.draw({.vertex_count = 3u}).has_value(), "draw");
        // ~RenderPass() automatically ends render pass at scope exit!
    }
    CHECK(cl.texture_barrier(tex, rhift::ResourceState::RenderTarget, rhift::ResourceState::CopySrc).has_value(), "barrier copy_src");
    CHECK(cl.copy_texture_to_buffer(tex, rb, 64u, 64u, 256u).has_value(), "copy_texture_to_buffer");

    auto sub_r = dev.submit(std::move(cl));
    CHECK(sub_r.has_value(), "dev.submit");
    const auto sub = sub_r.value();
    CHECK(dev.wait(sub).has_value(), "dev.wait");

    if (verify_pixels) {
        std::array<uint8_t, 64u * 256u> pixels{};
        CHECK(rb.read(0u, pixels).has_value(), "rb.read");
        for (size_t i = 0; i < pixels.size(); ++i) {
            if (pixels[i] != golden_rgba[i]) {
                std::fprintf(stderr, "C++ golden mismatch at byte %zu: got %u want %u\n", i, pixels[i], golden_rgba[i]);
                std::exit(1);
            }
        }
    }

    // Explicit retire (view before texture) + RAII destructors handle pool/device/instance cleanly.
    CHECK(pipe.retire(sub).has_value(), "pipe.retire");
    CHECK(rb.retire(sub).has_value(), "rb.retire");
    CHECK(view.retire(sub).has_value(), "view.retire");
    CHECK(tex.retire(sub).has_value(), "tex.retire");
    auto freed = dev.collect_retired();
    CHECK(freed.has_value() && freed.value() >= 4u, "collect_retired");
    auto pending = dev.pending_retire_count();
    CHECK(pending.has_value() && pending.value() == 0u, "pending == 0");
    auto dbg = dev.debug_message_count();
    CHECK(dbg.has_value() && dbg.value() == 0u, "0 debug messages");
}

static void test_cpp_edge_cases(
    std::span<const uint8_t> vs_dxil,
    std::span<const uint8_t> ps_dxil,
    std::span<const uint8_t> vs_spv,
    std::span<const uint8_t> ps_spv) {
    // Compile-time check: begin_render_pass cannot be called on an rvalue CommandList.
    static_assert(!std::is_invocable_v<
                  decltype(&rhift::CommandList::begin_render_pass),
                  rhift::CommandList &&,
                  const rhift::RenderPassDesc &>);

    auto inst = rhift::Instance::create({
        .backend = rhift::Backend::Null,
        .debug = rhift::DebugLevel::Validation,
        .allow_software = true,
    });
    CHECK(inst.has_value(), "cpp edge inst");
    auto dev_r = inst.value().open_device({.adapter_index = 0u, .frames_in_flight = 2u});
    CHECK(dev_r.has_value(), "cpp edge dev");
    auto dev = std::move(dev_r).value();

    auto sampler_r = dev.create_sampler({
        .min_filter = rhift::FilterMode::Nearest,
        .mag_filter = rhift::FilterMode::Linear,
    });
    CHECK(sampler_r.has_value(), "cpp sampler create");
    auto sampler = std::move(sampler_r).value();

    auto buf_r = dev.create_buffer({
        .size = 256u,
        .usage = rhift::BufferUsage::Vertex | rhift::BufferUsage::Index | rhift::BufferUsage::CopySrc |
                 rhift::BufferUsage::CopyDst,
        .memory = rhift::MemoryUsage::Upload,
    });
    CHECK(buf_r.has_value(), "cpp buf create");
    auto buf = std::move(buf_r).value();

    // Failed retire with forged queue_id must preserve Buffer ownership (not leak handle).
    const rhift::Submission forged{9999u, 0u, 1ull};
    auto bad_ret = buf.retire(forged);
    CHECK(!bad_ret.has_value() && bad_ret.error() == rhift::Status::QueueMismatch, "forged retire QueueMismatch");
    CHECK(static_cast<bool>(buf), "buf still owned after failed retire");

    auto tex = dev.create_texture({
        .width = 16u,
        .height = 16u,
        .format = rhift::Format::Rgba8Unorm,
        .usage = rhift::TextureUsage::ColorAttachment,
    }).value();
    auto view = dev.create_texture_view(tex).value();
    auto pipe = dev.create_graphics_pipeline({
        .vs_dxil = vs_dxil,
        .ps_dxil = ps_dxil,
        .vs_spirv = vs_spv,
        .ps_spirv = ps_spv,
        .color_format = rhift::Format::Rgba8Unorm,
    }).value();
    auto pool = dev.create_command_pool().value();
    auto cl = pool.begin().value();

    // Active render pass causes Device::submit to fail with InvalidState while preserving CommandList!
    auto rp = cl.begin_render_pass({
        .width = 16u,
        .height = 16u,
        .color_view = view.native(),
    }).value();

    std::array<uint8_t, 132> oversized_pc{};
    auto pc_err = rp.set_push_constants(0u, oversized_pc);
    CHECK(!pc_err.has_value() && pc_err.error() == rhift::Status::InvalidArg, "oversized push constants rejected");

    CHECK(rp.set_pipeline(pipe).has_value(), "rp set_pipeline");
    CHECK(rp.set_vertex_buffer(0u, buf, 0u, 16u).has_value(), "rp set_vb");
    CHECK(rp.set_index_buffer(buf, 32u, rhift::IndexFormat::U16).has_value(), "rp set_ib");
    CHECK(rp.draw_indexed({.index_count = 3u}).has_value(), "rp draw_indexed");

    auto bad_sub = dev.submit(std::move(cl));
    CHECK(!bad_sub.has_value() && bad_sub.error() == rhift::Status::InvalidState, "submit with open pass rejected");
    CHECK(static_cast<bool>(cl), "CommandList preserved on submit error");

    // Explicit RenderPass::end() succeeds and leaves RenderPass inactive (subsequent draw -> InvalidState).
    CHECK(rp.end().has_value(), "rp.end() ok");
    auto post_end = rp.draw({.vertex_count = 3u});
    CHECK(!post_end.has_value() && post_end.error() == rhift::Status::InvalidState, "draw after end() -> InvalidState");

    CHECK(cl.buffer_barrier(buf, rhift::ResourceState::CopyDst, rhift::ResourceState::VertexBuffer).has_value(),
          "cpp buffer_barrier");
    auto good_sub = dev.submit(std::move(cl));
    CHECK(good_sub.has_value(), "submit after end() succeeds");
    CHECK(!static_cast<bool>(cl), "CommandList consumed on successful submit");
    CHECK(dev.wait_idle().has_value(), "cpp wait_idle");
    CHECK(sampler.retire(good_sub.value()).has_value(), "cpp sampler retire");
}

static void run_cpp_compute_and_swapchain(
    rhift::Backend backend,
    bool want_software,
    bool verify_compute,
    std::span<const uint8_t> cs_dxil,
    std::span<const uint8_t> cs_spv) {
    auto inst = rhift::Instance::create({
        .backend = backend,
        .debug = rhift::DebugLevel::Validation,
        .allow_software = true,
    }).value();
    auto ac = inst.adapter_count().value();
    uint32_t chosen = 0u;
    if (want_software) {
        for (uint32_t i = 0u; i < ac; ++i) {
            if (inst.adapter_info(i).value().kind == rhift::AdapterKind::Software) {
                chosen = i;
                break;
            }
        }
    }
    const uint32_t feat = static_cast<uint32_t>(
        rhift::FeatureBits::Depth | rhift::FeatureBits::Compute | rhift::FeatureBits::Timeline |
        rhift::FeatureBits::DynamicRendering | rhift::FeatureBits::Swapchain);
    auto dev = inst.open_device({.adapter_index = chosen, .frames_in_flight = 2u, .features_mask = feat}).value();

    auto ubuf = dev.create_buffer({
        .size = 256u * 4u,
        .usage = rhift::BufferUsage::CopySrc,
        .memory = rhift::MemoryUsage::Upload,
    }).value();
    std::array<uint8_t, 256u * 4u> init_bytes{};
    for (uint32_t i = 0u; i < 256u; ++i) {
        const uint32_t v = i * 5u + 1u;
        std::memcpy(init_bytes.data() + i * 4u, &v, 4u);
    }
    CHECK(ubuf.write(0u, init_bytes).has_value(), "cpp cs upload write");

    auto pbuf = dev.create_buffer({
        .size = 256u,
        .usage = rhift::BufferUsage::Uniform,
        .memory = rhift::MemoryUsage::Upload,
    }).value();
    std::array<uint8_t, 256u> pbytes{};
    const uint32_t mul_val = 3u;
    std::memcpy(pbytes.data(), &mul_val, 4u);
    CHECK(pbuf.write(0u, pbytes).has_value(), "cpp cs params write");

    auto sbuf = dev.create_buffer({
        .size = 256u * 4u,
        .usage = rhift::BufferUsage::Storage | rhift::BufferUsage::CopySrc | rhift::BufferUsage::CopyDst,
        .memory = rhift::MemoryUsage::Device,
    }).value();
    auto rbuf = dev.create_buffer({
        .size = 256u * 4u,
        .usage = rhift::BufferUsage::CopyDst,
        .memory = rhift::MemoryUsage::Readback,
    }).value();

    const std::array<rhift::BindGroupLayoutEntry, 2> lay_entries = {{
        {.binding = 0u, .kind = rhift::BindingKind::UniformBuffer, .stages = rhift::ShaderStage::Compute},
        {.binding = 1u, .kind = rhift::BindingKind::StorageBuffer, .stages = rhift::ShaderStage::Compute},
    }};
    auto bgl = dev.create_bind_group_layout(lay_entries).value();
    const std::array<rhift::BindGroupEntry, 2> grp_entries = {{
        {.binding = 0u, .kind = rhift::BindingKind::UniformBuffer, .buffer = pbuf.native(), .buffer_offset = 0u, .buffer_size = 256u},
        {.binding = 1u, .kind = rhift::BindingKind::StorageBuffer, .buffer = sbuf.native(), .buffer_offset = 0u, .buffer_size = 256u * 4u},
    }};
    auto bg = dev.create_bind_group(bgl, grp_entries).value();
    const std::array<RhiftBindGroupLayout, 1> layouts = {bgl.native()};
    auto cpipe = dev.create_compute_pipeline({
        .cs_dxil = cs_dxil,
        .cs_spirv = cs_spv,
        .push_constant_bytes = 8u,
        .bind_group_layouts = layouts,
    }).value();

    auto pool = dev.create_command_pool(rhift::QueueKind::Graphics).value();
    auto cl = pool.begin().value();
    CHECK(cl.buffer_barrier(sbuf, rhift::ResourceState::Common, rhift::ResourceState::CopyDst).has_value(), "cpp cs copy_dst");
    CHECK(cl.copy_buffer(ubuf, 0u, sbuf, 0u, 256u * 4u).has_value(), "cpp cs upload copy");
    CHECK(cl.buffer_barrier(sbuf, rhift::ResourceState::CopyDst, rhift::ResourceState::UnorderedAccess).has_value(), "cpp cs uav");
    {
        auto cp = cl.begin_compute_pass().value();
        CHECK(cp.set_pipeline(cpipe).has_value(), "cpp set cpipe");
        CHECK(cp.set_bind_group(0u, bg).has_value(), "cpp set cbg");
        std::array<uint8_t, 8> pc{};
        const uint32_t vals[2] = {256u, 7u};
        std::memcpy(pc.data(), vals, 8u);
        CHECK(cp.set_push_constants(0u, pc).has_value(), "cpp set cpc");
        CHECK(cp.dispatch(4u, 1u, 1u).has_value(), "cpp dispatch");
    }
    CHECK(cl.buffer_barrier(sbuf, rhift::ResourceState::UnorderedAccess, rhift::ResourceState::CopySrc).has_value(), "cpp cs copy_src");
    CHECK(cl.copy_buffer(sbuf, 0u, rbuf, 0u, 256u * 4u).has_value(), "cpp cs copy");
    auto sub = dev.submit(std::move(cl)).value();
    CHECK(dev.wait(sub).has_value(), "cpp cs wait");

    if (verify_compute) {
        std::array<uint8_t, 256u * 4u> raw{};
        CHECK(rbuf.read(0u, raw).has_value(), "cpp cs read");
        for (uint32_t i = 0u; i < 256u; ++i) {
            uint32_t got = 0u;
            std::memcpy(&got, raw.data() + i * 4u, 4u);
            CHECK(got == (i * 5u + 1u) * 3u + 7u, "cpp compute exact match");
        }
    }

    if (backend == rhift::Backend::Null) {
        auto sc = dev.create_swapchain({.window_kind = rhift::WindowKind::Headless, .width = 160u, .height = 120u, .waitable = true}).value();
        CHECK(sc.wait_for_frame().has_value(), "cpp null sc wait");
        auto acq = sc.acquire().value();
        CHECK(acq.status == rhift::AcquireStatus::Ready, "cpp null sc acq");
        CHECK(sc.present(acq.image_index).has_value(), "cpp null sc present");
    } else if (backend == rhift::Backend::D3D12) {
        auto sc = dev.create_swapchain({
            .window_kind = rhift::WindowKind::DComp,
            .width = 256u,
            .height = 256u,
            .alpha_mode = rhift::AlphaMode::Premultiplied,
            .waitable = true,
        }).value();
        CHECK(sc.wait_handle().value() != 0u, "cpp dcomp wait_handle");
        CHECK(sc.native_handle().value() != 0u, "cpp dcomp native_handle");
        CHECK(sc.wait_for_frame().has_value(), "cpp dcomp wait_for_frame");
        auto acq = sc.acquire().value();
        CHECK(sc.present(acq.image_index).has_value(), "cpp dcomp present");
        CHECK(dev.wait_idle().has_value(), "cpp dcomp wait_idle");
    }

    CHECK(cpipe.retire(sub).has_value(), "cpp cpipe retire");
    CHECK(bg.retire(sub).has_value(), "cpp bg retire");
    CHECK(bgl.retire(sub).has_value(), "cpp bgl retire");
    CHECK(ubuf.retire(sub).has_value(), "cpp ubuf retire");
    CHECK(pbuf.retire(sub).has_value(), "cpp pbuf retire");
    CHECK(sbuf.retire(sub).has_value(), "cpp sbuf retire");
    CHECK(rbuf.retire(sub).has_value(), "cpp rbuf retire");
    CHECK(dev.collect_retired().value() >= 7u, "cpp cs collect");
    CHECK(dev.debug_message_count().value() == 0u, "cpp cs 0 debug msgs");
}

int main(int argc, char **argv) {
    CHECK(argc >= 2, "usage: test_cpp <repo_root>");
    CHECK(rhift::abi_version() == 1u, "abi_version");
    auto v = rhift::version();
    CHECK(v.has_value() && v.value().abi == 1u, "version");

    // Static assertions proving move-only RAII types cannot be copied.
    static_assert(!std::is_copy_constructible_v<rhift::Instance>);
    static_assert(!std::is_copy_assignable_v<rhift::Instance>);
    static_assert(std::is_move_constructible_v<rhift::Instance>);
    static_assert(!std::is_copy_constructible_v<rhift::Device>);
    static_assert(!std::is_copy_constructible_v<rhift::Buffer>);
    static_assert(!std::is_copy_constructible_v<rhift::Texture>);
    static_assert(!std::is_copy_constructible_v<rhift::CommandList>);
    static_assert(!std::is_copy_constructible_v<rhift::RenderPass>);
    static_assert(!std::is_copy_constructible_v<rhift::ComputePass>);
    static_assert(!std::is_copy_constructible_v<rhift::Swapchain>);
    static_assert(!std::is_copy_constructible_v<rhift::BindGroupLayout>);
    static_assert(!std::is_copy_constructible_v<rhift::BindGroup>);
    static_assert(!std::is_copy_constructible_v<rhift::ComputePipeline>);
    static_assert(!std::is_invocable_v<decltype(&rhift::CommandList::begin_compute_pass), rhift::CommandList &&>);

    const std::string_view root(argv[1]);
    auto join = [root](const char *rel) {
        std::array<char, 512> buf{};
        std::snprintf(buf.data(), buf.size(), "%.*s/%s", static_cast<int>(root.size()), root.data(), rel);
        return read_file(buf.data());
    };
    const auto vs_dxil = join("shaders/out/triangle_vs.dxil");
    const auto ps_dxil = join("shaders/out/triangle_ps.dxil");
    const auto vs_spv = join("shaders/out/triangle_vs.spv");
    const auto ps_spv = join("shaders/out/triangle_ps.spv");
    const auto cs_dxil = join("shaders/out/compute_fill_cs.dxil");
    const auto cs_spv = join("shaders/out/compute_fill_cs.spv");
    const auto pam = join("samples/triangle/golden/triangle.pam");
    const auto golden = pam_pixels(pam);
    CHECK(golden.size() == 64u * 64u * 4u, "valid golden PAM");

    test_cpp_edge_cases(vs_dxil, ps_dxil, vs_spv, ps_spv);
    run_cpp_golden(rhift::Backend::Null, false, false, vs_dxil, ps_dxil, vs_spv, ps_spv, golden);
    run_cpp_compute_and_swapchain(rhift::Backend::Null, false, false, cs_dxil, cs_spv);
#if defined(_WIN32)
    run_cpp_golden(rhift::Backend::D3D12, true, true, vs_dxil, ps_dxil, vs_spv, ps_spv, golden);
    run_cpp_compute_and_swapchain(rhift::Backend::D3D12, true, true, cs_dxil, cs_spv);
#endif
    run_cpp_golden(rhift::Backend::Vulkan, false, true, vs_dxil, ps_dxil, vs_spv, ps_spv, golden);
    run_cpp_compute_and_swapchain(rhift::Backend::Vulkan, false, true, cs_dxil, cs_spv);

    std::printf("G4 C++ RAII host test PASS (C++%ld, golden+compute+swapchain, 0 debug messages)\n", static_cast<long>(__cplusplus));
    return 0;
}
