// Original copied C3 names for selected GPUI AssetSource load/list semantics.
module assets;
import text::unicode;
excuse { INVALID_NAME, INVALID_BLOB, MISSING, CAPACITY, INVALID_PROVIDER, BUSY, STALE_SCOPE, WRONG_THREAD, REGISTRY_CLOSED, REGISTRY_MOVED, ALREADY_INITIALIZED, SERIAL_EXHAUSTED }
const NAME_BYTES=256;
const LIST_CAPACITY=64;
const MAX_BYTES=33554432;
struct Name { char[NAME_BYTES] bytes; uint length; }
fn Name? make_name(String text,bool prefix) @private
{
    if (text.len>NAME_BYTES || (!prefix && !text.len) || !unicode::valid_utf8(text)) return INVALID_NAME~;
    sz segment=0;
    foreach (i,byte : text)
    {
        if (byte<32 || byte == 127 || byte == '\\' || byte == ':') return INVALID_NAME~;
        if (byte != '/') continue;
        if (i == segment || (String)text[segment:i-segment] == "." || (String)text[segment:i-segment] == "..") return INVALID_NAME~;
        segment=i+1;
    }
    String tail=text[segment:text.len-segment];
    if ((!prefix && !tail.len) || tail == "." || tail == "..") return INVALID_NAME~;
    Name result={.length=(uint)text.len};
    foreach (i,byte : text) result.bytes[i]=byte;
    return result;
}
fn Name? name(String text) => make_name(text,false);
fn bool Name.equals(self,Name other)
{
    if (self.length>NAME_BYTES || other.length>NAME_BYTES || self.length != other.length) return false;
    for (uint i=0;i<self.length;i++) if (self.bytes[i] != other.bytes[i]) return false;
    return true;
}
fn uint? Name.copy_text(self,char[] output)
{
    if (self.length>NAME_BYTES) return INVALID_NAME~;
    if (output.len<self.length) return CAPACITY~;
    for (uint i=0;i<self.length;i++) output[i]=self.bytes[i];
    return self.length;
}
fn bool starts_with(Name value,Name prefix) @private
{
    if (value.length<prefix.length) return false;
    for (uint i=0;i<prefix.length;i++) if (value.bytes[i] != prefix.bytes[i]) return false;
    return true;
}
fn bool before(Name a,Name b) @private
{
    uint length=a.length<b.length ? a.length : b.length;
    for (uint i=0;i<length;i++) if (a.bytes[i] != b.bytes[i]) return a.bytes[i]<b.bytes[i];
    return a.length<b.length;
}
