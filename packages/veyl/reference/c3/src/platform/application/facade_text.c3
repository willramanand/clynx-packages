// Restart argument quoting adapts pinned GPUI Windows platform.rs
// encode_restart_arguments (f0d896f2c18a543335eb155f729d36b624695591),
// Zed Industries, Apache-2.0. Bounded validation, strict UTF-16 decoding,
// FNV tag hashing and XML escaping are original.
module platform::application;
import text::unicode;
fn bool same_text(String a,String b) @private
{
    if (a.len!=b.len) return false;
    foreach (i,c : a) if (c!=b[i]) return false;
    return true;
}
fn bool has_nul(String value) @private
{
    foreach (c : value) if (!c) return true;
    return false;
}
// Scalar text for OS strings: strict UTF-8, no NUL, bounded bytes.
fn void? admit_text(String value,usz limit) @private
{
    if (value.len>limit) return LIMIT_EXCEEDED~;
    if (!unicode::valid_utf8(value) || has_nul(value)) return INVALID_ARGUMENT~;
}
fn void? admit_line(String value,usz limit) @private
{
    admit_text(value,limit)!;
    if (!unicode::single_line(value)) return INVALID_ARGUMENT~;
}
struct TextWriter @private { char[] output; usz length; }
fn void? TextWriter.put(&self,char c)
{
    if (self.length>=self.output.len) return LIMIT_EXCEEDED~;
    self.output[self.length++]=c;
}
fn void? TextWriter.text(&self,String value)
{
    if (value.len>self.output.len-self.length) return LIMIT_EXCEEDED~;
    foreach (c : value) self.output[self.length++]=c;
}
fn void? TextWriter.repeat(&self,char c,usz count) { for (usz i=0;i<count;i++) self.put(c)!; }
fn void? TextWriter.number(&self,uint value)
{
    char[10] digits; usz count;
    do { digits[count++]=(char)('0'+value%10); value/=10; } while (value);
    while (count) self.put(digits[--count])!;
}
fn String TextWriter.view(&self) => (String)self.output[:self.length];
// Windows argv quoting: every argument quoted, backslashes doubled before a
// quote or the closing quote (pinned vectors W:1986-2000).
fn usz? encode_restart_arguments(String[] arguments,char[] output) @private
{
    if (arguments.len>RESTART_ARGUMENT_LIMIT) return LIMIT_EXCEEDED~;
    foreach (argument : arguments) admit_text(argument,RESTART_ARGUMENT_BYTES)!;
    TextWriter writer={output,0};
    foreach (index,argument : arguments)
    {
        if (index) writer.put(' ')!;
        writer.put('"')!;
        usz backslashes;
        foreach (c : argument)
        {
            if (c=='\\') { backslashes++; continue; }
            writer.repeat('\\',c=='"'?backslashes*2+1:backslashes)!;
            backslashes=0; writer.put(c)!;
        }
        writer.repeat('\\',backslashes*2)!;
        writer.put('"')!;
    }
    return writer.length;
}
// Strict UTF-16 -> UTF-8: unpaired surrogates and NUL rejected, output bounded.
fn usz? utf16_to_utf8(ushort[] units,char[] output) @private
{
    TextWriter writer={output,0};
    for (usz i=0;i<units.len;i++)
    {
        uint scalar=units[i];
        if (!scalar) return INVALID_ARGUMENT~;
        if (scalar>=0xdc00 && scalar<=0xdfff) return INVALID_ARGUMENT~;
        if (scalar>=0xd800 && scalar<=0xdbff)
        {
            if (i+1>=units.len) return INVALID_ARGUMENT~;
            uint low=units[++i];
            if (low<0xdc00 || low>0xdfff) return INVALID_ARGUMENT~;
            scalar=0x10000+((scalar-0xd800)<<10)+(low-0xdc00);
        }
        if (scalar<0x80) { writer.put((char)scalar)!; }
        else if (scalar<0x800) { writer.put((char)(0xc0|scalar>>6))!; writer.put((char)(0x80|(scalar&63)))!; }
        else if (scalar<0x10000)
        { writer.put((char)(0xe0|scalar>>12))!; writer.put((char)(0x80|(scalar>>6&63)))!; writer.put((char)(0x80|(scalar&63)))!; }
        else
        {
            writer.put((char)(0xf0|scalar>>18))!; writer.put((char)(0x80|(scalar>>12&63)))!;
            writer.put((char)(0x80|(scalar>>6&63)))!; writer.put((char)(0x80|(scalar&63)))!;
        }
    }
    return writer.length;
}
fn uint utf16_units(String value) @private
{
    uint units;
    foreach (c : value) { if ((c&0xc0)!=0x80) units+=c>=0xf0?2:1; }
    return units;
}
// Pinned hashes the tag (SipHash) to 16 hex digits; only width/stability matter.
fn char[16] hash_tag(String tag) @private
{
    ulong hash=0xcbf29ce484222325;
    foreach (c : tag) { hash^=c; hash*=0x100000001b3; }
    char[16] output; String digits="0123456789abcdef";
    for (int i=15;i>=0;i--) { output[i]=digits[(usz)(hash&15)]; hash>>=4; }
    return output;
}
// XML 1.0 text/attribute escaping. Callers admit text first (no NUL, valid UTF-8).
fn void? TextWriter.xml(&self,String value)
{
    foreach (c : value)
    {
        switch (c)
        {
            case '&': self.text("&amp;")!;
            case '<': self.text("&lt;")!;
            case '>': self.text("&gt;")!;
            case '"': self.text("&quot;")!;
            case '\'': self.text("&apos;")!;
            default:
                if (c<32 && c!='\t' && c!='\n' && c!='\r') return INVALID_ARGUMENT~;
                self.put(c)!;
        }
    }
}
