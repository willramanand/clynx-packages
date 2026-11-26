// Copied external file data. Native COM pointers and buffers never escape.
module input;
import text::unicode,platform::services;
const FILE_PATH_LIMIT=4096;
const FILE_PATH_COUNT=32;
const FILE_BYTES=65536;
struct FilePathSpan {uint offset,length;}
struct FilePaths {uint count,used;FilePathSpan[FILE_PATH_COUNT] spans;char[FILE_BYTES] bytes;}
fn bool FilePaths.valid(&self)
{
    if(self.count>FILE_PATH_COUNT||self.used>FILE_BYTES)return false;
    uint end=0;
    foreach(span:self.spans[:self.count]){
        if(span.offset!=end||!span.length||span.length>FILE_PATH_LIMIT||span.length>self.used-end)return false;
        String value=(String)self.bytes[span.offset:span.length];
        if(!unicode::valid_utf8(value))return false;foreach(byte:value)if(!byte)return false;end+=span.length;
    }
    return end==self.used;
}
fn void? FilePaths.append(&self,String path)
{
    if(!self.valid()||!path.len||path.len>FILE_PATH_LIMIT||!unicode::valid_utf8(path))return INVALID_EVENT~;
    foreach(byte:path)if(!byte)return INVALID_EVENT~;
    if(self.count==FILE_PATH_COUNT||path.len>(sz)(FILE_BYTES-self.used))return OVERFLOW~;
    self.spans[self.count++]={self.used,(uint)path.len};
    foreach(i,byte:path)self.bytes[self.used+i]=byte;self.used+=(uint)path.len;
}
fn uint? FilePaths.copy(&self,uint first,uint count,services::Path[] output)
{
    if(!self.valid()||first>self.count||count>self.count-first)return INVALID_EVENT~;
    if(output.len<count)return OVERFLOW~;
    // Admission validates the complete packet before caller output changes.
    for(uint i=0;i<count;i++){
        FilePathSpan span=self.spans[first+i];
        services::Path* path=&output[i];path.length=span.length;
        foreach(n,byte:self.bytes[span.offset:span.length])path.bytes[n]=byte;
    }
    return count;
}
fn bool file_kind(Kind kind)=>kind==Kind.FILE_ENTER||kind==Kind.FILE_PENDING||kind==Kind.FILE_SUBMIT||kind==Kind.FILE_EXIT;
fn void? Batch.validate_file_paths(&self)
{
    if(self.count>CAPACITY||!self.files.valid())return INVALID_EVENT~;
    foreach(event:self.storage[:self.count]){
        if(event.kind==Kind.FILE_ENTER&&(event.file_first>self.files.count||event.file_count>self.files.count-event.file_first))return INVALID_EVENT~;
    }
}
fn uint? Batch.copy_file_paths(&self,uint event_index,services::Path[] output)
{
    if(self.count>CAPACITY||event_index>=self.count)return INVALID_EVENT~;
    Event* event=&self.storage[event_index];if(event.kind!=Kind.FILE_ENTER||!event.valid())return INVALID_EVENT~;
    return self.files.copy(event.file_first,event.file_count,output);
}
