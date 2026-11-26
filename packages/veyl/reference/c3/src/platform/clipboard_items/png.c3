module platform::clipboard::items;
import image;
// Explicit decoded-image conversion. The original encoded-image constructor
// remains lossless and does not silently reinterpret a renderer bitmap owner.
fn Item? png(Registry* registry,image::Owner source)
{
    registry_ok(registry)!;image::Owner pin=source.clone()!;defer pin.release()!!;image::Size size=pin.size()!;
    char[] rgba=mem::new_array(char,(sz)size.width*size.height*4);defer mem::free(rgba);(void)pin.copy_rgba(rgba)!;
    char[] encoded=encode_png_owned(size.width,size.height,rgba)!;defer mem::free(encoded);
    return encoded_image(registry,ImageFormat.PNG,encoded);
}
