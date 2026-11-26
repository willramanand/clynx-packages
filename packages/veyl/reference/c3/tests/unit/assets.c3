module asset_checks;
import assets @public, assets::provider, ownership, std::io, libc;
alias provider=module assets::provider;
excuse { PROVIDER_FAILED }
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("ASSET V137 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn uint objects(assets::Registry* registry)
{ uint count=0; foreach (slot : registry.leases.slots) if (slot.alive) count++; return count; }
fn bool named(assets::Name value,String text) => value.equals(assets::name(text)!!);
fn void blobs(assets::Registry* registry)
{
    char[4] input={0,255,128,17}; assets::Blob blob=assets::bytes(registry,input[..])!!;
    input[1]=0; assets::Blob alias_copy=blob; assets::Blob clone=blob.clone()!!;
    assets::WeakBlob weak=blob.downgrade()!!;
    char[4] output;
    check(blob.copy_bytes(output[..])!! == 4 && output[1] == 255 && output[2] == 128,"Binary blobs copy input exactly, independent of UTF8");
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Live blob leases prevent registry close");
    blob.release()!!; check(@fault_is(alias_copy.size(),ownership::STALE_HANDLE),"Assignment does not retain a blob lease");
    assets::Blob upgraded=weak.upgrade()!!; clone.release()!!;
    assets::Blob taken=upgraded.take(); check(!upgraded.registry && taken.size()!! == 4,"Explicit blob take");
    taken.release()!!; check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Retired weak blob cannot upgrade");
    assets::Blob empty=assets::bytes(registry,{})!!; check(empty.size()!! == 0,"Found-empty is a real owned blob"); empty.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Slot reuse cannot revive blob");
    assets::Name key=assets::name("icons/play.svg")!!; char[256] name;
    check(key.copy_text(name[..])!! == 14 && (String)name[:14] == "icons/play.svg","Copied names return caller-owned text");
    String[8] invalid={"","/root","a//b","a/../b","a/./b","file:a","a\\b","a/"};
    foreach (path : invalid) check(@fault_is(assets::name(path),assets::INVALID_NAME),"Noncanonical names reject");
    char[2] bad={0xc0,0x80}; check(@fault_is(assets::name((String)bad[..]),assets::INVALID_NAME),"Name UTF8 is strict");
}
fn void embedded(assets::SourceRegistry* sources,assets::Registry* registry)
{
    char[3] input={1,0,255}; char[12] path={'i','c','o','n','s','/','z','.','s','v','g',0};
    assets::Item[3] entries={{(String)path[:11],input[..]},{"icons/a.svg",{}},{"fonts/a.bin",input[..]}};
    assets::Source source=assets::memory(sources,entries[..])!!;
    input[0]=9; path[0]='X'; entries[0].path="mutated";
    assets::Blob first=source.load(registry,"icons/z.svg")!!; char[3] output;
    (void)first.copy_bytes(output[..])!!; check(output[0] == 1 && output[2] == 255,"Embedded source copies both names and bytes"); first.release()!!;
    assets::Blob zero=source.load(registry,"icons/a.svg")!!; check(zero.size()!! == 0,"Embedded empty differs from missing"); zero.release()!!;
    check(@fault_is(source.load(registry,"icons/missing.svg"),assets::MISSING),"Missing is explicit");
    assets::Name[4] names;
    check(source.list("icons/",names[..])!! == 2 && named(names[0],"icons/a.svg") && named(names[1],"icons/z.svg"),"Embedded prefix listing is sorted by canonical UTF8 bytes");
    check(source.list("",names[..])!! == 3 && named(names[0],"fonts/a.bin"),"Empty prefix lists all assets");
    names[0]=assets::name("sentinel")!!;
    check(@fault_is(source.list("",names[:1]),assets::CAPACITY) && named(names[0],"sentinel"),"List output capacity leaves caller bytes untouched");
    assets::Source alias_copy=source; assets::Source clone=source.clone()!!; assets::WeakSource weak=source.downgrade()!!;
    source.release()!!; check(@fault_is(alias_copy.list("",names[..]),ownership::STALE_HANDLE),"Source assignment aliases a lease");
    assets::Source upgraded=weak.upgrade()!!; clone.release()!!;
    assets::Source taken=upgraded.take(); taken.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Copied snapshot retires on final explicit owner");
    assets::Source none=assets::empty(sources)!!;
    check(@fault_is(none.load(registry,"anything"),assets::MISSING) && none.list("",names[..])!! == 0,"Explicit empty source matches default GPUI behavior"); none.release()!!;
    assets::Item[2] duplicate={{"same",{}},{"same",{}}};
    check(@fault_is(assets::memory(sources,duplicate[..]),assets::INVALID_NAME),"Duplicate embedded names reject transactionally");
}
struct Trace
{
    uint calls,drops,mode,list_mode;
    bool disposal_expired;
    assets::LoadContext saved,foreign;
    assets::ListContext saved_list;
    assets::Source* owner;
    assets::Source* nested;
    Trace* child;
    assets::SourceRegistry* sources;
    assets::Registry* blobs;
}
struct Model { Trace* trace; assets::Blob owned; }
struct Plain { char byte; }
fn bool? plain_load(Plain* value,assets::Name path,assets::LoadContext context)
{ char[1] bytes={value.byte}; context.write(bytes[..])!; return true; }
fn void? plain_list(Plain* value,assets::Name path,assets::ListContext context) {}
fn void Model.dispose(&self)
{
    if (self.owned.registry) self.owned.release()!!;
    self.trace.drops++;
    self.trace.disposal_expired=@fault_is(self.trace.saved.write({}),assets::STALE_SCOPE);
}
fn bool? load(Model* value,assets::Name path,assets::LoadContext context)
{
    Trace* trace=value.trace; trace.calls++;
    if (trace.saved.registry) check(@fault_is(trace.saved.write({}),assets::STALE_SCOPE),"Prior call scope cannot revive");
    trace.saved=context;
    if (trace.foreign.registry)
    {
        assets::LoadContext forged=trace.foreign; forged.registry=context.registry; forged.serial=context.serial;
        check(@fault_is(forged.write({}),assets::STALE_SCOPE),"Another active registry identity cannot be substituted into context");
    }
    char[3] data={17,0,231};
    switch (trace.mode)
    {
        case 1: return false;
        case 2: context.write({})!; return true;
        case 3: context.write(data[..])!; return PROVIDER_FAILED~;
        case 4: context.write(data[..])!; return false;
        case 5: return true;
        case 6:
            context.write(data[..])!;
            check(@fault_is(context.write(data[..]),assets::INVALID_PROVIDER),"Duplicate sink writes reject"); return true;
        case 7:
            assets::ListContext wrong={context.registry,context.registry_identity,context.serial};
            check(@fault_is(wrong.add("x"),assets::STALE_SCOPE),"Wrong callback kind rejects before sink access");
        case 8:
            assets::Name[1] names;
            check(@fault_is(trace.owner.load(trace.blobs,"probe"),assets::BUSY) && @fault_is(trace.owner.list("",names[..]),assets::BUSY),"Source callbacks cannot recursively load/list in same registry");
            check(@fault_is(trace.sources.close(),assets::BUSY) && @fault_is(assets::empty(trace.sources),assets::BUSY),"Provider lifecycle mutation rejects during callback");
        case 9:
            trace.owner.release()!!; check(!trace.drops,"Temporary source pin outlives external owner retirement");
        case 10:
            trace.child.foreign=context;
            assets::Blob nested=trace.nested.load(trace.blobs,"probe")!; nested.release()!;
        case 11: context.clone_blob(value.owned)!; return true;
        case 12:
            uint thread=trace.sources.thread; trace.sources.thread=0;
            check(@fault_is(context.write({}),assets::WRONG_THREAD),"Current callback validates main thread before sink access"); trace.sources.thread=thread;
        default: break;
    }
    context.write(data[..])!; return true;
}
fn void? list(Model* value,assets::Name prefix,assets::ListContext context)
{
    Trace* trace=value.trace; trace.saved_list=context;
    switch (trace.list_mode)
    {
        case 1: context.add("a")!; context.add("a")!; return;
        case 2: check(@fault_is(context.add("../bad"),assets::INVALID_NAME),"Bad list names reject"); return;
        case 3:
            for (uint i=0;i<65;i++)
            {
                char[4] path={'k',(char)('0'+i/10),(char)('0'+i%10),'x'}; context.add((String)path[..])!;
            }
            return;
        case 4: context.add("partial")!; return PROVIDER_FAILED~;
        default: break;
    }
    context.add("z")!; context.add("a")!;
}
fn assets::Source create(assets::SourceRegistry* registry,Trace* trace,assets::Blob owned={})
{
    Model model={trace,owned};
    assets::Source source=provider::adopt{Model}(registry,&model,{&load,&list})!!;
    check(!model.trace,"Successful typed adoption clears caller value"); return source;
}
fn void callbacks(assets::SourceRegistry* sources,assets::Registry* registry)
{
    Trace trace={.sources=sources,.blobs=registry}; assets::Source source=create(sources,&trace); trace.owner=&source;
    for (uint mode=0;mode<9;mode++)
    {
        trace.mode=mode;
        switch (mode)
        {
            case 1: check(@fault_is(source.load(registry,"x"),assets::MISSING),"Provider missing result");
            case 3: check(@fault_is(source.load(registry,"x"),PROVIDER_FAILED),"Provider faults preserve original error");
            case 4: case 5: case 6: check(@fault_is(source.load(registry,"x"),assets::INVALID_PROVIDER),"Missing/written agreement and caught faults guard publication");
            default:
                assets::Blob result=source.load(registry,"x")!!;
                check(result.size()!! == (usz)(mode == 2 ? 0 : 3),"Valid provider result"); result.release()!!;
        }
        check(objects(registry) == 0,"Every failed load retires staged blob");
        check(@fault_is(trace.saved.write({}),assets::STALE_SCOPE),"Saved load scope expires on success and failure");
    }
    assets::Name[64] names;
    check(source.list("",names[..])!! == 2 && named(names[0],"a") && named(names[1],"z"),"Custom list stages and sorts copied names");
    check(@fault_is(trace.saved_list.add("expired"),assets::STALE_SCOPE),"Saved list scope expires");
    for (uint mode=1;mode<5;mode++)
    {
        trace.list_mode=mode; names[0]=assets::name("sentinel")!!;
        fault wanted=mode == 3 ? assets::CAPACITY : mode == 4 ? PROVIDER_FAILED : assets::INVALID_PROVIDER;
        check(@fault_is(source.list("",names[..]),wanted) && named(names[0],"sentinel"),"Bad/duplicate/overflow/fault list never publishes partial caller output");
    }
    trace.list_mode=0;
    trace.mode=12; assets::Blob checked_thread=source.load(registry,"x")!!; checked_thread.release()!!;
    ulong serial=sources.serial; sources.serial=ulong::max;
    check(@fault_is(source.load(registry,"x"),assets::SERIAL_EXHAUSTED),"Scope serial cannot wrap"); sources.serial=serial;
    trace.mode=9; assets::Blob last=source.load(registry,"x")!!;
    check(trace.drops == 1 && trace.disposal_expired && !source.registry,"External retirement pins payload until callback and scope cleanup finish"); last.release()!!;
    Trace reused={.sources=sources,.blobs=registry}; source=create(sources,&reused); reused.owner=&source;
    check(@fault_is(trace.saved.write({}),assets::STALE_SCOPE),"Object reuse cannot revive old context"); source.release()!!;
}
fn void cross_registry(assets::SourceRegistry* sources,assets::Registry* registry)
{
    assets::SourceRegistry* other=mem::new(assets::SourceRegistry); defer mem::free(other); other.init()!!;
    Trace child={.sources=other,.blobs=registry}; assets::Source nested=create(other,&child); child.owner=&nested;
    Trace outer={.sources=sources,.blobs=registry,.mode=10,.nested=&nested,.child=&child};
    assets::Source parent=create(sources,&outer); outer.owner=&parent;
    assets::Blob result=parent.load(registry,"x")!!; result.release()!!;
    parent.release()!!; nested.release()!!; other.close()!!;
}
fn void reuse_blob(assets::SourceRegistry* sources,assets::Registry* registry)
{
    char[1] data={71}; assets::Blob original=assets::bytes(registry,data[..])!!;
    ulong identity=original.identity()!!;
    Trace trace={.sources=sources,.blobs=registry,.mode=11}; assets::Source source=create(sources,&trace,original.clone()!!); trace.owner=&source;
    assets::Blob output=source.load(registry,"blob")!!;
    check(output.identity()!! == identity,"Provider explicitly clones an existing target-registry blob");
    source.release()!!; original.release()!!; check(output.size()!! == 1,"Result owns an independent lease after model disposal"); output.release()!!;
}
fn void admission(assets::SourceRegistry* sources,assets::Registry* registry)
{
    assets::Source plain=provider::create{Plain}(sources,{47},{&plain_load,&plain_list})!!;
    assets::Blob plain_result=plain.load(registry,"plain")!!; char[1] actual; (void)plain_result.copy_bytes(actual[..])!!;
    check(actual[0] == 47,"Plain typed provider creation executes generated adapter"); plain_result.release()!!; plain.release()!!;
    Trace trace={.sources=sources,.blobs=registry}; assets::Source source=create(sources,&trace); trace.owner=&source;
    uint thread=sources.thread; sources.thread=0;
    check(@fault_is(source.load(registry,"x"),assets::WRONG_THREAD),"Source thread checked before callback"); sources.thread=thread;
    assets::SourceRegistry* moved=mem::new(assets::SourceRegistry); defer mem::free(moved); *moved=*sources;
    assets::Source forged=source; forged.registry=moved;
    check(@fault_is(forged.list("",{}),assets::REGISTRY_MOVED),"Moved source registry rejects before payload");
    assets::Source[] clones=mem::new_array(assets::Source,255); defer mem::free(clones);
    foreach (&clone : clones) *clone=source.clone()!!;
    check(@fault_is(source.load(registry,"x"),ownership::CAPACITY) && trace.calls == 0,"Callback pin admission failure never invokes provider");
    foreach (&clone : clones) clone.release()!!;
    source.release()!!;
    assets::Source[] full=mem::new_array(assets::Source,64); defer mem::free(full);
    foreach (&entry : full) *entry=assets::empty(sources)!!;
    char[1] byte={91}; Model model={&trace,assets::bytes(registry,byte[..])!!}; uint drops=trace.drops;
    check(@fault_is(provider::adopt{Model}(sources,&model,{&load,&list}),ownership::CAPACITY) && model.trace == &trace && model.owned.size()!! == 1 && trace.drops == drops,"Failed adoption preserves owned caller model");
    assets::Item[1] item={{"x",byte[..]}};
    check(@fault_is(assets::memory(sources,item[..]),ownership::CAPACITY),"Failed embedded source admission is transactional");
    model.dispose();
    foreach (&entry : full) entry.release()!!;
    assets::Source retry=assets::memory(sources,item[..])!!; assets::Blob result=retry.load(registry,"x")!!; result.release()!!; retry.release()!!;
    assets::Registry* foreign=mem::new(assets::Registry); defer mem::free(foreign); foreign.init()!!;
    assets::Blob value=assets::bytes(foreign,byte[..])!!;
    Trace other={.sources=sources,.blobs=registry,.mode=11}; source=create(sources,&other,value.take()); other.owner=&source;
    check(@fault_is(source.load(registry,"x"),assets::INVALID_PROVIDER) && objects(registry) == 0,"Foreign output registry rejects without transferring provider-owned blob");
    check(@fault_is(foreign.close(),ownership::OWNERS_REMAIN),"Invalid clone keeps provider source owned"); source.release()!!; foreign.close()!!;
    assets::Blob blob=assets::bytes(registry,byte[..])!!;
    assets::Registry* copied=mem::new(assets::Registry); defer mem::free(copied); *copied=*registry;
    assets::Blob moved_blob=blob; moved_blob.registry=copied;
    check(@fault_is(moved_blob.size(),assets::REGISTRY_MOVED),"Moved blob registry rejects");
    thread=registry.thread; registry.thread=0;
    check(@fault_is(blob.size(),assets::WRONG_THREAD),"Blob thread guard stays explicit"); registry.thread=thread;
    blob.release()!!;
}
fn void run()
{
    assets::Registry* registry=mem::new(assets::Registry); defer mem::free(registry); registry.init()!!;
    assets::SourceRegistry* sources=mem::new(assets::SourceRegistry); defer mem::free(sources); sources.init()!!;
    blobs(registry); embedded(sources,registry); callbacks(sources,registry); cross_registry(sources,registry); reuse_blob(sources,registry); admission(sources,registry);
    sources.close()!!; registry.close()!!;
    check(@fault_is(assets::empty(sources),assets::REGISTRY_CLOSED),"Closed source storage remains a checked tombstone");
    io::printn("Asset V137 checks passed: copied named binary/empty sources, typed adopted providers, scoped load/list rollback, owner pins, expiry/reentry/provenance and explicit blob/source lifetimes");
}
