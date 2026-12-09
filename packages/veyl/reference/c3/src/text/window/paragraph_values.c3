// LF consumption and soft-wrap clamp semantics: pinned GPUI text_system.rs,
// Zed Industries, Apache-2.0. Explicit bounded C3 ownership is original.
module text;
struct ParagraphLineOptions { LineWrapOptions wrap; bool has_clamp; uint line_clamp; }
fn ParagraphLineOptions? paragraph_lines(LineWrapOptions wrap={},bool has_clamp=false,uint line_clamp=0)
{
    wrap=wrap.canonical()!;
    if (wrap.max_lines || line_clamp>WRAP_ROW_LIMIT || (!has_clamp && line_clamp)) return INVALID_TEXT~;
    return {wrap,has_clamp,line_clamp};
}
fn ParagraphLineOptions? ParagraphLineOptions.canonical(self)
    => paragraph_lines(self.wrap,self.has_clamp,self.line_clamp);
// Each entry owns one independently checked lease. Assignment does not retain.
// Take entries before disposing this result, or explicitly clone an entry.
struct StyledWrappedLines { StyledWrappedLine[WRAP_ROW_LIMIT] lines; uint count; }
fn void StyledWrappedLines.dispose(&self)
{
    for (uint i=self.count;i>0;i--) self.lines[i-1].dispose();
    *self={};
}
fn StyledWrappedLines StyledWrappedLines.take(&self)
{ StyledWrappedLines result=*self; *self={}; return result; }
