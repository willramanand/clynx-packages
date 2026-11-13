// Actual same-Frame preview quads/text Atlas through offscreen GPU, no window.
module gpu;
import internal_drag_checks @public,ui::drag @public,platform::clipboard::items @public,std::io,std::io::file;
alias checks=module internal_drag_checks;alias png=module platform::clipboard::items;
fn void pixel(char[] pixels,uint width,uint x,uint y,uint r,uint g,uint b,uint a){sz i=((sz)y*width+x)*4;checks::check(pixels[i]==r&&pixels[i+1]==g&&pixels[i+2]==b&&pixels[i+3]==a,"Authored terminal preview colors/clip match exact GPU pixels");}
fn int main(){
 checks::Fixture* f=mem::new(checks::Fixture);defer mem::free(f);checks::setup(f);f.preview_size={80,40};f.text_size=16;checks::frame(f)!!;checks::start_drag(f);
 float[4] densities={1,1.5,2,1};String[4] names={"96","144","192","return96"};char[] first;defer mem::free(first);
 for(uint pass=0;pass<4;pass++){
  float density=densities[pass];f.tree.set_scale(density)!!;checks::frame(f)!!;uint width=(uint)(100*density);uint height=(uint)(80*density);
  Offscreen device;device.open(width,height)!!;defer device.close()!!;char[] pixels=mem::new_array(char,(sz)width*height*4);defer mem::free(pixels);
  device.capture(f.tree.quads()!!,pixels,f.tree.text_pixels()!!,f.tree.image_pixels()!!,{0,0,0,0},f.tree.image_pages()!!)!!;
  pixel(pixels,width,(uint)(1*density),(uint)(1*density),255,0,0,255);pixel(pixels,width,(uint)(3*density),(uint)(3*density),255,255,0,255);pixel(pixels,width,(uint)(30*density),(uint)(20*density),255,0,0,255);
  uint bright=0;for(uint y=0;y<(uint)(25*density);y++)for(uint x=(uint)(10*density);x<(uint)(30*density);x++){sz i=((sz)y*width+x)*4;if(pixels[i]>200&&pixels[i+1]>200&&pixels[i+2]>200)bright++;}
  checks::check(bright>0,"Actual density-specific text glyph mask is visible through GPU preview texture upload");
  if(!pass){first=mem::new_array(char,pixels.len);foreach(i,value:pixels)first[i]=value;}if(pass==3){checks::check(first.len==pixels.len,"Return96 extent matches");foreach(i,value:pixels)checks::check(first[i]==value,"Return96 reproduces every fresh preview GPU channel exactly");}
  char[512] name;String output=(String)io::bprintf(&name,".local/t213-draft/gpu/drag-%s.png",names[pass])!!;char[] encoded=png::encode_png_owned(width,height,pixels)!!;defer mem::free(encoded);file::save(output,encoded)!!;
  io::printfn("Internal drag GPU: scale%f, %dx%d, visiblewhiteglyph%d, terminal color samples exact, %s, no window",density,width,height,bright,output);
 }
 (void)f.tree.dispatch_event(checks::move(99,79))!!;f.tree.set_scale(1.5)!!;checks::frame(f)!!;Offscreen edge;edge.open(150,120)!!;defer edge.close()!!;char[] pixels=mem::new_array(char,150*120*4);defer mem::free(pixels);
 edge.capture(f.tree.quads()!!,pixels,f.tree.text_pixels()!!,f.tree.image_pixels()!!,{0,0,0,0},f.tree.image_pages()!!)!!;pixel(pixels,150,141,118,0,0,0,0);pixel(pixels,150,145,118,255,0,0,255);
 char[] encoded=png::encode_png_owned(150,120,pixels)!!;defer mem::free(encoded);file::save(".local/t213-draft/gpu/drag-edge144.png",encoded)!!;
 checks::cleanup(f);io::printn("Internal drag offscreen GPU preview PASS: terminal layer/owned View/text/native density/viewport clip/return96; no native windows or user input");return 0;
}
