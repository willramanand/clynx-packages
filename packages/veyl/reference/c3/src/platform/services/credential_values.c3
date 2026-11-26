// Credential values adapt pinned GPUI platform.rs, Zed Industries, Apache-2.0.
// Bounded copied values and explicit application targets are the C3 adaptation.
module platform::credentials;
import text::unicode;
const TARGET_LIMIT=4096;
const USERNAME_LIMIT=2048;
const PASSWORD_LIMIT=2560;
excuse { INVALID_VALUE, CAPACITY, NATIVE_FAILED, UNAVAILABLE }
struct Target { char[TARGET_LIMIT] bytes; uint length; }
struct Username { char[USERNAME_LIMIT] bytes; uint length; }
struct Password { char[PASSWORD_LIMIT] bytes; uint length; }
struct Completion { bool completed; }
struct ReadResult { bool found; Username username; Password password; }
fn bool valid_text(String value) @private
{ if(!unicode::valid_utf8(value))return false; foreach(byte:value)if(!byte)return false; return true; }
fn Target? target(String value)
{
    if(value.len>TARGET_LIMIT)return CAPACITY~;
    if(!value.len || !valid_text(value))return INVALID_VALUE~;
    Target result={.length=(uint)value.len}; foreach(i,byte:value)result.bytes[i]=byte; return result;
}
fn Username? username(String value)
{
    if(value.len>USERNAME_LIMIT)return CAPACITY~;
    if(!valid_text(value))return INVALID_VALUE~;
    Username result={.length=(uint)value.len}; foreach(i,byte:value)result.bytes[i]=byte; return result;
}
fn Password? password(char[] value)
{
    if(value.len>PASSWORD_LIMIT)return CAPACITY~;
    Password result={.length=(uint)value.len}; foreach(i,byte:value)result.bytes[i]=byte; return result;
}
fn String? Target.value(&self)
{ if(self.length>TARGET_LIMIT)return CAPACITY~; String value=(String)self.bytes[:self.length]; if(!value.len || !valid_text(value))return INVALID_VALUE~; return value; }
fn String? Username.value(&self)
{ if(self.length>USERNAME_LIMIT)return CAPACITY~; String value=(String)self.bytes[:self.length]; if(!valid_text(value))return INVALID_VALUE~; return value; }
fn char[]? Password.value(&self)
{ if(self.length>PASSWORD_LIMIT)return CAPACITY~; return self.bytes[:self.length]; }
