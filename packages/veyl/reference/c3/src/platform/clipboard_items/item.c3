module platform::clipboard::items;
import text::unicode,image,input,assets @public;
fn uint? description_size(EntryDescription value) @private
{
    switch(value.kind){
        case EntryKind.TEXT:
            if(value.text.len<0||value.metadata.value.len<0)return INVALID_ITEM~;
            if(value.text.len>TEXT_LIMIT||value.metadata.value.len>TEXT_LIMIT)return CAPACITY~;
            if(!unicode::valid_utf8(value.text)||!unicode::valid_utf8(value.metadata.value)||(!value.metadata.present&&value.metadata.value.len))return INVALID_TEXT~;
            return(uint)(value.text.len+value.metadata.value.len);
        case EntryKind.IMAGE:
            if((uint)value.image.format>8||value.image.bytes.len<=0)return INVALID_ITEM~;
            if(value.image.bytes.len>IMAGE_LIMIT)return CAPACITY~;return(uint)value.image.bytes.len;
        case EntryKind.FILES:
            if(!value.files||!value.files.valid())return INVALID_ITEM~;return value.files.used;
        default:return INVALID_ITEM~;
    }
}
fn Item? item(Registry* registry,EntryDescription[] entries)
{
    registry_ok(registry)!;if(entries.len<0)return INVALID_ITEM~;if(entries.len>ENTRY_LIMIT)return CAPACITY~;
    uint total=0;foreach(entry:entries){uint length=description_size(entry)!;if(length>ITEM_LIMIT-total)return CAPACITY~;total+=length;}
    char[] copied=mem::new_array(char,total);defer mem::free(copied);
    Resource candidate={.count=(uint)entries.len};defer catch candidate.dispose();uint offset=0;
    foreach(index,entry:entries){
        StoredEntry* stored=&candidate.entries[index];stored.kind=entry.kind;stored.offset=offset;
        switch(entry.kind){
            case EntryKind.TEXT:
                stored.length=(uint)entry.text.len;stored.has_metadata=entry.metadata.present;stored.metadata_offset=offset+stored.length;stored.metadata_length=(uint)entry.metadata.value.len;
                foreach(i,byte:entry.text)copied[offset+i]=byte;offset+=stored.length;
                foreach(i,byte:entry.metadata.value)copied[offset+i]=byte;offset+=stored.metadata_length;
            case EntryKind.IMAGE:
                stored.format=entry.image.format;stored.length=(uint)entry.image.bytes.len;
                foreach(i,byte:entry.image.bytes)copied[offset+i]=byte;offset+=stored.length;
            case EntryKind.FILES:
                stored.path_count=entry.files.count;stored.length=entry.files.used;
                foreach(i,path:entry.files.spans[:entry.files.count])stored.path_lengths[i]=path.length;
                foreach(i,byte:entry.files.bytes[:entry.files.used])copied[offset+i]=byte;offset+=stored.length;
        }
    }
    candidate.payload=assets::bytes(registry.blobs,copied)!;RawOwner token=registry.leases.new(candidate)!;return{registry,token};
}
fn Item? text(Registry* registry,String value,Metadata metadata={})
{EntryDescription[1] entries={{.kind=EntryKind.TEXT,.text=value,.metadata=metadata}};return item(registry,entries[..]);}
fn Item? encoded_image(Registry* registry,ImageFormat format,char[] bytes)
{EntryDescription[1] entries={{.kind=EntryKind.IMAGE,.image={format,bytes}}};return item(registry,entries[..]);}
fn Item? files(Registry* registry,input::FilePaths* paths)
{EntryDescription[1] entries={{.kind=EntryKind.FILES,.files=paths}};return item(registry,entries[..]);}
fn uint? Item.count(self)=>resource(self)!.count;
fn StoredEntry*? stored_entry(Item value,uint index) @private
{Resource* source=resource(value)!;if(index>=source.count)return INVALID_ITEM~;return &source.entries[index];}
fn EntryInfo? Item.entry(self,uint index)
{
    StoredEntry* entry=stored_entry(self,index)!;EntryInfo result={.kind=entry.kind};
    switch(entry.kind){case EntryKind.TEXT:result.text_bytes=entry.length;result.metadata_bytes=entry.metadata_length;result.has_metadata=entry.has_metadata;case EntryKind.IMAGE:result.image_format=entry.format;result.image_bytes=entry.length;case EntryKind.FILES:result.path_count=entry.path_count;}
    return result;
}
// Private immutable Blob access stays inside this module; no borrowed item
// bytes escape. Public copies preflight the complete required destination.
fn char[]? payload(Item value) @private=>assets::blob_resource(resource(value)!.payload)!.bytes;
fn uint? copy_range(Item value,uint offset,uint length,char[] output) @private
{char[] bytes=payload(value)!;if(offset>bytes.len||length>bytes.len-offset)return INVALID_ITEM~;if(output.len<length)return CAPACITY~;foreach(i,byte:bytes[offset:length])output[i]=byte;return length;}
fn uint? Item.copy_text(self,uint index,char[] output)
{StoredEntry* entry=stored_entry(self,index)!;if(entry.kind!=EntryKind.TEXT)return INVALID_ITEM~;return copy_range(self,entry.offset,entry.length,output);}
fn CopyResult? Item.copy_metadata(self,uint index,char[] output)
{StoredEntry* entry=stored_entry(self,index)!;if(entry.kind!=EntryKind.TEXT)return INVALID_ITEM~;if(!entry.has_metadata)return{};return{copy_range(self,entry.metadata_offset,entry.metadata_length,output)!,true};}
fn uint? Item.copy_image_bytes(self,uint index,char[] output)
{StoredEntry* entry=stored_entry(self,index)!;if(entry.kind!=EntryKind.IMAGE)return INVALID_ITEM~;return copy_range(self,entry.offset,entry.length,output);}
fn void? Item.copy_files(self,uint index,input::FilePaths* output)
{
    StoredEntry* entry=stored_entry(self,index)!;if(entry.kind!=EntryKind.FILES||!output)return INVALID_ITEM~;char[] bytes=payload(self)!;
    output.count=entry.path_count;output.used=entry.length;uint offset=0;
    for(uint i=0;i<entry.path_count;i++){output.spans[i]={offset,entry.path_lengths[i]};offset+=entry.path_lengths[i];}
    foreach(i,byte:bytes[entry.offset:entry.length])output.bytes[i]=byte;
}
fn CopyResult? Item.text(self,char[] output)
{
    Resource* source=resource(self)!;uint length=0;foreach(entry:source.entries[:source.count])if(entry.kind==EntryKind.TEXT)length+=entry.length;
    bool paths=!length;if(paths)foreach(entry:source.entries[:source.count])if(entry.kind==EntryKind.FILES)length+=entry.length;
    if(output.len<length)return CAPACITY~;uint written=0;char[] bytes=payload(self)!;
    foreach(entry:source.entries[:source.count])if(entry.kind==(paths?EntryKind.FILES:EntryKind.TEXT)){foreach(i,byte:bytes[entry.offset:entry.length])output[written+i]=byte;written+=entry.length;}
    return{length,length!=0};
}
fn CopyResult? Item.metadata(self,char[] output)
{Resource* source=resource(self)!;if(source.count!=1||source.entries[0].kind!=EntryKind.TEXT)return{};return self.copy_metadata(0,output);}
fn image::Owner? Item.decode_image(self,uint index,image::Registry* registry)
{StoredEntry* entry=stored_entry(self,index)!;if(entry.kind!=EntryKind.IMAGE||(entry.format!=ImageFormat.PNG&&entry.format!=ImageFormat.JPEG))return UNSUPPORTED_FORMAT~;
 char[] bytes=payload(self)![entry.offset:entry.length];
 // Declared type must match magic: decode() also accepts QOI/GIF/WebP/SVG, so a mistagged entry would otherwise reach another parser.
 if(image::magic(bytes)!=(entry.format==ImageFormat.PNG?image::Magic.PNG:image::Magic.JPEG))return UNSUPPORTED_FORMAT~;return image::decode(registry,bytes);}
