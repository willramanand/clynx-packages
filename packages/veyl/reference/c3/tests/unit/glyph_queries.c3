module glyph_query_checks;
import text @public, fractional_text_checks, ownership, std::io;
alias checks=module fractional_text_checks;
fn void run()
{
    text::LineIndexResult index; text::LineFontResult font;
    checks::check(!index.found && !index.index && !font.found && !font.font.line.system,"Stored-query absence is a zeroed value distinct from a fault");
    text::TextLine stale;
    checks::check(checks::@fault_is(stale.index_for_x(0),ownership::STALE_HANDLE) &&
        checks::@fault_is(stale.closest_index_for_x(0),ownership::STALE_HANDLE) &&
        checks::@fault_is(stale.x_for_index(uint::max),ownership::STALE_HANDLE) &&
        checks::@fault_is(stale.font_id_for_index(uint::max),ownership::STALE_HANDLE),"All stored-glyph queries validate checked line ownership");
    io::printn("Stored glyph V194 value checks passed: explicit absence and checked query ownership");
}
