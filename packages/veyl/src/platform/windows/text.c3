module text::backend;
import platform::windows::dwrite @public;
alias dw = module platform::windows::dwrite;
fn void Layout.close(&self)
{
    if (!self.state) return;
    dw::Layout* state = self.state;
    state.close(); mem::free(state); self.state = null;
}
fn bool Layout.open(&self, String value, uint size)
{
    if (self.state || value.len > 2048 || !value.len) return false;
    ushort[2048] wide;
    int length = dw::to_utf16(65001, 8, value.ptr, (int)value.len, &wide[0], 2048);
    if (!length) return false;
    dw::Layout* state = mem::new(dw::Layout);
    self.state = state;
    if (!state.open(wide[:length], size)) { self.close(); return false; }
    self.metrics = {state.metrics.trailing_width, state.metrics.height};
    self.overhang = {state.overhang.left, state.overhang.top, state.overhang.right, state.overhang.bottom};
    return true;
}
fn bool Layout.raster(&self, char[] bitmap, uint width, uint height, float x, float y)
{
    dw::Layout* state = self.state;
    return state && state.raster(bitmap, width, height, x, y);
}
