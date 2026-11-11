module assets;
struct Item { String path; char[] data; }
const MEMORY_TOTAL_BYTES=67108864;
struct MemoryEntry @private { Name name; char[] data; }
struct MemoryData @private { MemoryEntry[] entries; uint count; }
fn void memory_drop(void* data) @private
{
    MemoryData* memory=data;
    foreach (entry : memory.entries[:memory.count]) mem::free(entry.data);
    mem::free(memory.entries); mem::free(memory);
}
fn bool? memory_load(void* data,Name path,LoadContext context) @private
{
    MemoryData* memory=data;
    foreach (entry : memory.entries[:memory.count])
    {
        if (!entry.name.equals(path)) continue;
        context.write(entry.data)!; return true;
    }
    return false;
}
fn void? memory_list(void* data,Name prefix,ListContext context) @private
{
    MemoryData* memory=data;
    foreach (entry : memory.entries[:memory.count])
    {
        if (starts_with(entry.name,prefix)) context.add((String)entry.name.bytes[:entry.name.length])!;
    }
}
fn Source? memory(SourceRegistry* registry,Item[] items)
{
    source_registry_ok(registry)!;
    if (registry.call) return BUSY~;
    if (items.len>LIST_CAPACITY) return CAPACITY~;
    MemoryData* data=mem::new(MemoryData); data.entries=mem::new_array(MemoryEntry,items.len);
    defer catch memory_drop(data);
    usz total=0;
    foreach (item : items)
    {
        Name name=assets::name(item.path)!;
        foreach (prior : data.entries[:data.count]) if (prior.name.equals(name)) return INVALID_NAME~;
        if (item.data.len>MAX_BYTES || (usz)item.data.len>MEMORY_TOTAL_BYTES-total) return CAPACITY~;
        char[] copy=mem::new_array(char,item.data.len);
        foreach (i,byte : item.data) copy[i]=byte;
        data.entries[data.count++]={name,copy}; total+=(usz)item.data.len;
    }
    return register_source(registry,data,{&memory_load,&memory_list,&memory_drop})!;
}
fn bool? empty_load(void* data,Name path,LoadContext context) @private => false;
fn void? empty_list(void* data,Name path,ListContext context) @private {}
fn Source? empty(SourceRegistry* registry) => register_source(registry,null,{&empty_load,&empty_list,null});
