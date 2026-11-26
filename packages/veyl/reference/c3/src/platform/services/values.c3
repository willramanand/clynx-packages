// Copied desktop service values adapt pinned GPUI platform.rs/dialog.rs/window.rs,
// Zed Industries, Apache-2.0. Bounded synchronous checked C3 calls are original.
module platform::services;
import text::unicode;
const PATH_LIMIT=4096;
const LABEL_LIMIT=256;
const MESSAGE_LIMIT=2048;
const PATH_COUNT_LIMIT=32;
const BUTTON_LIMIT=8;
excuse { CLOSED, MOVED, INITIALIZED, WRONG_THREAD, BUSY, INVALID_OPTIONS, CAPACITY, NATIVE_FAILED, APARTMENT_MISMATCH }
struct Path { char[PATH_LIMIT] bytes; uint length; }
struct Label { char[LABEL_LIMIT] bytes; uint length; }
struct Message { char[MESSAGE_LIMIT] bytes; uint length; }
enum OpenKind : uint { FILES, FOLDERS }
struct OpenOptions { OpenKind kind; bool multiple; Label prompt; }
struct SaveOptions { Path directory; Label suggested_name; }
enum PromptLevel : uint { INFO, WARNING, CRITICAL }
enum ButtonKind : uint { OK, CANCEL, OTHER }
struct PromptButton { ButtonKind kind; Label label; }
struct PromptOptions { PromptLevel level; Message message,detail; }
enum DialogState : uint { CANCELLED, ACCEPTED }
struct PathSelection { DialogState state; uint count; }
// Copied single-item result used by the explicit asynchronous Host path API.
struct SinglePathSelection { DialogState state; Path path; }
struct PromptSelection { DialogState state; uint index; }
fn bool valid_text(String value) @private
{ if (!unicode::valid_utf8(value)) return false; foreach (byte : value) if (!byte) return false; return true; }
fn Path? path(String value)
{ if (value.len>PATH_LIMIT) return CAPACITY~; if (!valid_text(value)) return INVALID_OPTIONS~; Path result={.length=(uint)value.len}; foreach (i,byte : value) result.bytes[i]=byte; return result; }
fn Label? label(String value)
{ if (value.len>LABEL_LIMIT) return CAPACITY~; if (!valid_text(value)) return INVALID_OPTIONS~; Label result={.length=(uint)value.len}; foreach (i,byte : value) result.bytes[i]=byte; return result; }
fn Message? message(String value)
{ if (value.len>MESSAGE_LIMIT) return CAPACITY~; if (!valid_text(value)) return INVALID_OPTIONS~; Message result={.length=(uint)value.len}; foreach (i,byte : value) result.bytes[i]=byte; return result; }
fn String? Path.value(&self)
{ if (self.length>PATH_LIMIT || !valid_text((String)self.bytes[:self.length])) return INVALID_OPTIONS~; return (String)self.bytes[:self.length]; }
fn String? Label.value(&self)
{ if (self.length>LABEL_LIMIT || !valid_text((String)self.bytes[:self.length])) return INVALID_OPTIONS~; return (String)self.bytes[:self.length]; }
fn String? Message.value(&self)
{ if (self.length>MESSAGE_LIMIT || !valid_text((String)self.bytes[:self.length])) return INVALID_OPTIONS~; return (String)self.bytes[:self.length]; }
fn PromptButton? button(String text,ButtonKind kind=ButtonKind.OTHER)
{ if ((uint)kind>2 || !text.len) return INVALID_OPTIONS~; return {kind,label(text)!}; }
