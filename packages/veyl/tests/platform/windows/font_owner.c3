// Step 1.5M: DirectWrite in-memory fonts borrow bytes through an IUnknown owner
// instead of copying them. The owner must outlive every DirectWrite user and be
// finally released exactly once, possibly away from the main thread.
module native_font_owner_checks;
import text @public, font_fixture, platform, platform::windows::dwrite @public, platform::windows::dwrite::slots @public, std::thread, std::atomic, std::io, libc;
alias dw=module platform::windows::dwrite;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("NATIVE FONT OWNER CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn bool glyph_present(dw::Object* face,uint scalar)
{
    ushort glyph;
    return ((dw::GlyphIndex)face.table[slots::IDWRITEFONTFACE_GETGLYPHINDICES])(face,&scalar,1,&glyph)>=0 && glyph!=0;
}
// Opens a private collection over `bytes`, then keeps only a DirectWrite face:
// the C3 collection (collection, loader registration, loader, factory) closes.
fn dw::Object* face_after_close(char[] bytes,bool borrow)
{
    dw::FontCollection collection;
    check(collection.open(bytes,borrow),"Owner-backed in-memory collection opens");
    dw::Object* face;
    check(dw::family_face(collection.collection,text::font("GPUI-C3-TestFont")!!,&face),"Face resolves from owner-backed collection");
    collection.close();
    return face;
}
fn void lifetime()
{
    uint created=dw::font_owners_created.load(); uint released=dw::font_owners_released.load(); uint live=dw::live_objects;
    char[] scratch=mem::new_array(char,font_fixture::NARROW.len);
    foreach (i,byte : font_fixture::NARROW) scratch[i]=byte;
    dw::Object* face=face_after_close(scratch,false);
    check(dw::font_owners_created.load()==created+1,"Each in-memory file reference gets exactly one owner");
    check(dw::font_owners_released.load()==released,"Owner stays alive after C3 collection close while DirectWrite face references it");
    foreach (&byte : scratch) *byte=0;
    mem::free(scratch);
    check(glyph_present(face,'A'),"Face stays usable after the C3 side and caller bytes are gone");
    dw::release(&face);
    check(dw::font_owners_released.load()==released+1,"DirectWrite's final face release frees the owner exactly once");
    check(dw::font_owner_release_thread.load()==platform::thread_id(),"Main-thread face release runs owner release on main thread");
    check(dw::live_objects==live,"DirectWrite objects balance");
}
fn void open_close_balance()
{
    uint created=dw::font_owners_created.load(); uint released=dw::font_owners_released.load();
    for (uint i=0;i<8;i++)
    {
        dw::FontCollection collection;
        check(collection.open(font_fixture::WIDE[..]),"Repeated owner-backed open");
        check(dw::font_owners_released.load()==released+i,"Open collection holds its owner");
        collection.close();
        check(dw::font_owners_released.load()==released+i+1,"Collection close drops the last DirectWrite owner reference");
    }
    check(dw::font_owners_created.load()==created+8,"One owner per open");
    char[20] malformed;
    dw::FontCollection bad;
    check(!bad.open(malformed[..]),"Malformed bytes reject");
    bad.close();
    check(dw::font_owners_created.load()==created+9 && dw::font_owners_released.load()==released+9,"Rejected open releases its owner exactly once");
}
Atomic{uint} worker_thread;
fn int release_on_worker(void* data)
{
    dw::Object* face=(dw::Object*)data;
    worker_thread.store(platform::thread_id());
    (void)((dw::Release)face.table[2])(face);
    return 0;
}
fn void worker_release(bool borrow)
{
    uint released=dw::font_owners_released.load(); uint live=dw::live_objects;
    dw::Object* face=face_after_close(font_fixture::NARROW[..],borrow);
    check(dw::font_owners_released.load()==released,"Owner waits for worker-held face");
    thread::Thread worker;
    worker.create(&release_on_worker,face)!!;
    (void)worker.join()!!;
    dw::live_objects--; // the worker released the face counted by family_face
    check(dw::font_owners_released.load()==released+1,"Worker-thread final Release frees the owner exactly once");
    check(dw::font_owner_release_thread.load()==worker_thread.load() && worker_thread.load()!=platform::thread_id(),"Final Release ran on the worker thread");
    check(dw::live_objects==live,"Worker release balances DirectWrite objects");
}
fn void borrowed_static()
{
    uint released=dw::font_owners_released.load();
    dw::FontCollection collection;
    check(collection.open(font_fixture::BOLD[..],true),"Borrowed static bytes open");
    collection.close();
    check(dw::font_owners_released.load()==released+1,"Borrowed owner releases without freeing caller bytes");
    check(font_fixture::BOLD[0]==0 && font_fixture::BOLD[1]==1,"Static bytes stay intact");
}
fn void text_api()
{
    uint created=dw::font_owners_created.load(); uint released=dw::font_owners_released.load(); usz copied=dw::font_owner_copied_bytes.load();
    text::FontRegistry registry; registry.init()!!;
    text::FontFile borrowed=text::font_static_bytes(&registry,font_fixture::WIDE[..])!!;
    check(dw::font_owner_copied_bytes.load()==copied,"font_static_bytes copies nothing");
    text::FontFile copied_file=text::font_bytes(&registry,font_fixture::WIDE[..])!!;
    check(dw::font_owner_copied_bytes.load()==copied+font_fixture::WIDE.len,"font_bytes copies its input exactly once");
    check(dw::font_owners_created.load()==created+2 && dw::font_owners_released.load()==released,"Each loaded file holds one live owner");
    check(borrowed.family_count()!!==1,"Borrowed static font enumerates");
    (void)borrowed.select("GPUI-C3-TestFont")!!;
    char[3] bad={'b','a','d'};
    check(@fault_is(text::font_static_bytes(&registry,bad[..]),text::INVALID_FONT_FILE),"Malformed static bytes reject");
    check(dw::font_owners_created.load()==dw::font_owners_released.load()+2,"Rejected static load releases its owner");
    borrowed.release()!!; copied_file.release()!!; registry.close()!!;
    check(dw::font_owners_created.load()==dw::font_owners_released.load(),"Releasing every FontFile releases every owner");
}
fn void run()
{
    lifetime(); open_close_balance(); worker_release(false); worker_release(true); borrowed_static(); text_api();
    check(dw::font_owners_created.load()==dw::font_owners_released.load(),"Every owner released");
    io::printn("Native font owner checks passed: borrowed DirectWrite bytes, owner outlives C3 close, single final release on main and worker threads");
}
