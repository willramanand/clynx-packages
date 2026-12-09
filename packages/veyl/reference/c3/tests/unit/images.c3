module image_checks;
import image, ownership, platform, ui, ui::elements, gpu, gpui, std::math, std::io, libc;
alias el = module ui::elements;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("IMAGE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void resources()
{
    image::Registry registry; registry.init()!!;
    char[8] pixels = {255, 0, 0, 255, 0, 255, 0, 128};
    image::Owner source = image::rgba(&registry, 2, 1, pixels[..])!!;
    image::Owner alias_copy = source;
    image::Owner clone = source.clone()!!;
    image::Weak weak = source.downgrade()!!;
    pixels[0] = 0;
    char[8] read;
    check(source.copy_rgba(read[..])!! == 8 && read[0] == 255 && read[7] == 128 && source.size()!!.width == 2,
        "Admission owns an exact RGBA copy, including straight alpha, independently of caller bytes");
    char[1] small = {77};
    check(@fault_is(source.copy_rgba(small[..]), image::CAPACITY) && small[0] == 77, "Short read buffer rejects without partial publication");
    check(@fault_is(registry.close(), ownership::OWNERS_REMAIN), "Registry cannot close while owners remain");
    uint thread = registry.thread;
    registry.thread++;
    check(@fault_is(source.size(), image::WRONG_THREAD) && @fault_is(source.clone(), image::WRONG_THREAD) &&
        @fault_is(source.release(), image::WRONG_THREAD) && @fault_is(weak.upgrade(), image::WRONG_THREAD),
        "Every payload/retain/release/weak path checks thread before lease state changes");
    registry.thread = thread;
    source.release()!!;
    check(@fault_is(alias_copy.size(), ownership::STALE_HANDLE), "Assignment aliases the retired lease without retaining");
    check(clone.size()!!.width == 2, "Explicit clone owns an independent lease");
    image::Owner upgraded = weak.upgrade()!!;
    image::Owner taken = upgraded.take();
    check(@fault_is(upgraded.size(), ownership::STALE_HANDLE) && taken.size()!!.height == 1, "Take clears source and preserves the explicit lease");
    clone.release()!!; taken.release()!!;
    check(@fault_is(weak.upgrade(), ownership::STALE_HANDLE), "Final release retires image weak authority");
    image::Owner reused = image::rgba(&registry, 2, 1, pixels[..])!!;
    check(@fault_is(weak.upgrade(), ownership::STALE_HANDLE), "Reused resource slot cannot revive a prior weak image");
    image::Registry moved = registry;
    check(@fault_is(moved.close(), image::REGISTRY_MOVED), "Copied registry cannot acquire registry authority");
    image::Registry other; other.init()!!;
    image::Owner foreign = reused; foreign.registry = &other;
    check(@fault_is(foreign.size(), ownership::STALE_HANDLE), "Foreign wrapper/token pairing rejects before payload access");
    check(@fault_is(image::rgba(&registry, 0, 1, pixels[..]), image::INVALID_IMAGE) &&
        @fault_is(image::rgba(&registry, 2, 2, pixels[..]), image::INVALID_IMAGE) &&
        @fault_is(image::rgba(&registry, 0xffffffff, 1, pixels[..]), image::INVALID_IMAGE), "Invalid sizes/byte lengths reject before allocation");
    reused.release()!!;
    image::Owner[64] owners;
    foreach (&owner : owners) *owner = image::rgba(&registry, 2, 1, pixels[..])!!;
    check(@fault_is(image::rgba(&registry, 2, 1, pixels[..]), ownership::CAPACITY),
        "Full resource registry rejects additional image admission while retaining current owners");
    foreach (&owner : owners) owner.release()!!;
    other.close()!!; registry.close()!!;
    check(@fault_is(weak.upgrade(), image::REGISTRY_CLOSED), "Closed registry rejects weak upgrades while its storage remains alive");
}
fn void atlases()
{
    image::Registry registry; registry.init()!!;
    image::Atlas* atlas = mem::new(image::Atlas);
    image::Atlas* copied = mem::new(image::Atlas);
    defer { atlas.close()!!; mem::free(copied); mem::free(atlas); }
    atlas.reset()!!;
    char[8] pixels = {255, 0, 0, 255, 0, 255, 0, 128};
    image::Owner source = image::rgba(&registry, 2, 1, pixels[..])!!;
    image::Run run = atlas.prepare(source)!!;
    image::Owner clone = source.clone()!!;
    check(atlas.prepare(clone)!!.x == run.x && atlas.count == 1, "Different owner leases deduplicate by immutable image identity");
    source.release()!!; clone.release()!!;
    atlas.validate(run)!!;
    check(atlas.data()!![0] == 255 && atlas.data()!![7] == 128, "Frame owns pixel copies after all original image leases release");
    *copied = *atlas;
    check(@fault_is(copied.validate(run), image::ATLAS_MOVED), "Copied atlas cannot use an address-stable run identity");
    image::Run forged = run; forged.width++;
    check(@fault_is(atlas.validate(forged), image::STALE_RUN), "Forged region geometry rejects");
    atlas.reset()!!;
    check(@fault_is(atlas.validate(run), image::STALE_RUN), "Reset expires runs even when packing coordinates are reused");
    for (uint i = 0; i < 64; i++)
    {
        image::Owner item = image::rgba(&registry, 2, 1, pixels[..])!!;
        (void)atlas.prepare(item)!!;
        item.release()!!;
    }
    image::Owner extra = image::rgba(&registry, 2, 1, pixels[..])!!;
    check(@fault_is(atlas.prepare(extra), image::CAPACITY) && atlas.count == 64 && atlas.data()!![0] == 255,
        "Cache exhaustion leaves all admitted frame regions intact");
    extra.release()!!;
    atlas.reset()!!;
    char[] full = mem::new_array(char, image::WIDTH * image::HEIGHT * image::CHANNELS);
    defer mem::free(full);
    full[0] = 91;
    image::Owner large = image::rgba(&registry, image::WIDTH, image::HEIGHT, full)!!;
    image::Run complete = atlas.prepare(large)!!;
    large.release()!!;
    extra = image::rgba(&registry, 2, 1, pixels[..])!!;
    image::Run overflow=atlas.prepare(extra)!!;
    check(overflow.page==1 && atlas.count==2 && atlas.data()!![0]==91 && atlas.pages()!![0].pixels[0]==255,
        "Shelf exhaustion allocates one lazy page and preserves shared pixels");
    atlas.validate(complete)!!;
    uint thread = atlas.thread;
    atlas.thread++;
    check(@fault_is(atlas.validate(complete), image::WRONG_THREAD) && @fault_is(atlas.prepare(extra), image::WRONG_THREAD) &&
        @fault_is(atlas.data(), image::WRONG_THREAD), "Atlas access checks owner thread");
    atlas.thread = thread;
    extra.release()!!;
    registry.close()!!;
}
fn bool near(float a, float b) => math::abs(a - b) < 0.002f;
fn void scenes_and_elements()
{
    image::Registry registry; registry.init()!!;
    char[8] pixels = {255, 0, 0, 255, 0, 255, 0, 128};
    image::Owner source = image::rgba(&registry, 2, 1, pixels[..])!!;
    ui::Scene* scene = mem::new(ui::Scene);
    defer mem::free(scene);
    scene.images.reset()!!;
    scene.@clip({25, 10, 50, 30}) { scene.sprite(source, {0, 0, 100, 50})!!; }!!;
    gpu::Quad q = scene.paint()[0];
    check(q.image_mode == 1 && q.x == 25 && q.y == 10 && q.width == 50 && q.height == 30 &&
        near(q.u, 0.5f) && near(q.v, 0.2f) && near(q.uw, 1) && near(q.vh, 0.6f), "Clipping remaps UVs against the original scaled image");
    gpu::validate_scene(scene.paint(), {}, scene.images.data()!!)!!;
    check(@fault_is(gpu::validate_scene(scene.paint()), gpu::INVALID_SCENE), "Image quads require admitted color pixel bytes");
    gpu::Quad[1] forged = {q};
    forged[0].image_mode = 2;
    check(@fault_is(gpu::validate_scene(forged[..], {}, scene.images.data()!!), gpu::INVALID_SCENE), "Unknown texture mode rejects before GPU use");
    forged[0] = q; forged[0].u = image::WIDTH;
    check(@fault_is(gpu::validate_scene(forged[..], {}, scene.images.data()!!), gpu::INVALID_SCENE), "Image UV uses color-atlas bounds");
    scene.reset();
    scene.sprite(source, {0, 0, 1.0e-38f, 1.0e-38f})!!;
    gpu::validate_scene(scene.paint(), {}, scene.images.data()!!)!!;
    check(scene.paint()[0].uw == 2 && scene.paint()[0].vh == 1, "Tiny finite geometry retains finite bounded UVs without float ratio overflow");
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 40).picture(source).on_click((ui::Action)1))!!;
        source.release()!!;
        f.finish()!!;
    }!!;
    q = tree.quads()!![0];
    check(q.x == 10 && q.y == 0 && q.width == 80 && q.height == 40 && tree.image_pixels()!![0] == 255,
        "Contain centers with preserved aspect; frame admission owns pixels before source release");
    check(tree.hit(1, 1)!!.action == (ui::Action)1, "Image rendering preserves rectangular element hit policy");
    gpu::validate_scene(tree.quads()!!, tree.text_pixels()!!, tree.image_pixels()!!)!!;
    el::Key[2] path = {(el::Key)1, (el::Key)2};
    el::ElementId id = tree.find(path[..])!!;
    source = image::rgba(&registry, 2, 1, pixels[..])!!;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 100).picture(source, el::ImageFit.COVER))!!;
        f.layout()!!; f.prepaint()!!; f.paint()!!;
    }!!;
    check(tree.find(path[..])!!.equals(id) && tree.quads()!![0].width == 80 && tree.image_pixels()!![0] == 255,
        "Uncommitted image frame preserves prior image pixels/geometry/identity");
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 100).picture(source, el::ImageFit.COVER))!!;
        f.finish()!!;
    }!!;
    q = tree.quads()!![0];
    check(q.x == 0 && q.width == 100 && q.height == 100 && q.u == 0.5f && q.uw == 1 && q.vh == 1,
        "Cover crops the centered source region to the content box");
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).picture(source, el::ImageFit.STRETCH))!!;
        f.finish()!!;
    }!!;
    q = tree.quads()!![0];
    check(q.width == 100 && q.height == 1 && q.uw == 2 && q.vh == 1, "Intrinsic image dimensions participate in content sizing; stretch uses full source");
    image::Owner stale = source;
    source.release()!!;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        check(@fault_is(f.add(f.root()!!, el::box((el::Key)2, 100).picture(stale)), ownership::STALE_HANDLE),
            "Stale source rejects at frame admission before node insertion");
    }!!;
    check(tree.quads()!![0].height == 1, "Failed image admission preserves committed picture");
    tree.close()!!; app.close()!!; registry.close()!!;
}
fn void run()
{
    resources(); atlases(); scenes_and_elements();
    io::printn("Image checks passed: copied RGBA/checked leases, frame copies/dedup/expiry/capacity, clipped finite UVs, contain/cover/stretch/intrinsic sizing and rollback");
}
