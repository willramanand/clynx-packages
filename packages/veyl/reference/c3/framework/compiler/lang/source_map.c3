// Ptah framework compiler: byte offset -> line:column map for one source file (FW-C1).
// Columns are 1-based UTF-8 byte columns; LSP UTF-16 conversion belongs to the LSP layer.
module fw::compiler::lang;
import std::collections::list;

struct LineCol
{
    uint line;
    uint col;
}

// Owns its list; release with free().
struct SourceMap
{
    List{uint} line_starts;
    uint length;
}

fn void SourceMap.init(&self, Allocator allocator, String source)
{
    self.line_starts.init(allocator);
    self.line_starts.push(0);
    self.length = (uint)source.len;
    foreach (i, c : source) if (c == '\n') self.line_starts.push((uint)i + 1);
}

fn void SourceMap.free(&self)
{
    self.line_starts.free();
}

<* Offsets past the end clamp to the end. *>
fn LineCol SourceMap.line_col(&self, uint offset)
{
    if (offset > self.length) offset = self.length;
    sz lo = 0;
    sz hi = self.line_starts.len();
    // Largest index with line_starts[index] <= offset; index 0 always qualifies.
    while (hi - lo > 1)
    {
        sz mid = lo + (hi - lo) / 2;
        if (self.line_starts[mid] <= offset)
        {
            lo = mid;
        }
        else
        {
            hi = mid;
        }
    }
    return { .line = (uint)lo + 1, .col = offset - self.line_starts[lo] + 1 };
}
