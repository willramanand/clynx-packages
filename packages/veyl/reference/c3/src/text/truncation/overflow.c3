// Original copied descriptor over GPUI's selected TextOverflow directions/affix.
module text;
import text::unicode;
const TRUNCATION_AFFIX_LIMIT=128;
struct TextOverflow { char[TRUNCATION_AFFIX_LIMIT] bytes; uint length; TruncateFrom from; bool enabled; }
fn bool TextOverflow.valid(self)
    => !self.enabled || (self.length<=TRUNCATION_AFFIX_LIMIT && valid_truncate_from(self.from) && unicode::single_line((String)self.bytes[:self.length]));
fn TextOverflow? TextOverflow.canonical(self)
{
    if (!self.valid()) return INVALID_TEXT~;
    if (!self.enabled) return {};
    TextOverflow result={.length=self.length,.from=self.from,.enabled=true};
    foreach (i,byte : self.bytes[:self.length]) result.bytes[i]=byte;
    return result;
}
fn TextOverflow? text_overflow(TruncateFrom from=TruncateFrom.END,String affix="\u2026")
{
    if (affix.len>TRUNCATION_AFFIX_LIMIT || !unicode::single_line(affix) || !valid_truncate_from(from)) return INVALID_TEXT~;
    TextOverflow result={.length=(uint)affix.len,.from=from,.enabled=true};
    foreach (i,byte : affix) result.bytes[i]=byte;
    return result;
}
