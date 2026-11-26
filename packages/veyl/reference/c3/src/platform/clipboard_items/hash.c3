// SeaHash4.1.0 streaming rounds: ticki/seahash, MIT. Exact pinned GPUI
// ClipboardString::text_hash uses Rust str Hash framing (UTF8 then0xff).
// Sequential8-byte rounds equal the source's four-lane optimization; no native
// endian/alignment read, pointer reinterpretation or new runtime dependency.
module platform::clipboard::items;
fn ulong diffuse(ulong value) @private
{value*=0x6eed0e9da4d94a4fUL;value^=(value>>32)>>(value>>60);return value*0x6eed0e9da4d94a4fUL;}
fn ulong text_hash(String text) @private
{
    ulong[4] states={0x16f11fe89b0d677cUL,0xb480a793d8e6c86cUL,0x6fe2e5aaf078ebc9UL,0x14f994a4c5259381UL};
    ulong tail=0;uint tail_bytes=0;ulong length=(ulong)text.len+1;
    for(ulong i=0;i<length;i++){
        ulong byte=i==(ulong)text.len?255:(ulong)text[(sz)i];tail|=byte<<(tail_bytes*8);tail_bytes++;
        if(tail_bytes==8){ulong next=diffuse(states[0]^tail);states[0]=states[1];states[1]=states[2];states[2]=states[3];states[3]=next;tail=0;tail_bytes=0;}
    }
    ulong first=tail_bytes?diffuse(states[0]^tail):states[0];return diffuse(first^states[1]^states[2]^states[3]^length);
}
