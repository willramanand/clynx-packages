// Selected native codec backend. No platform ABI crosses this private seam.
module image::backend @private;
enum Format { PNG, JPEG }
struct Decoded { uint width, height; char[] pixels; }
fn void Decoded.close(&self) { if (self.pixels.len) mem::free(self.pixels); *self = {}; }
// decode(char[] bytes, Format format) is supplied by the selected backend.
