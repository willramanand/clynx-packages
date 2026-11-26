module svg_checks;
import svg @public, render::svg::raw @public, image, ownership, std::io, libc;
alias raw=module render::svg::raw;
const String SHAPE="<svg xmlns='http://www.w3.org/2000/svg' width='20' height='10'><rect x='2' y='2' width='16' height='6' fill='#804020' opacity='.5'/></svg>";
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("SVG V136 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void colors(svg::Registry* vectors,image::Registry* images)
{
    char[] input=mem::new_array(char,SHAPE.len); defer mem::free(input);
    foreach (i,c : SHAPE) input[i]=c;
    svg::Document document=svg::parse(vectors,(String)input)!!;
    defer document.release()!!;
    foreach (&byte : input) *byte='X';
    check(document.size()!!.width == 20 && document.size()!!.height == 10,"Parsed geometry owns its source independently of caller mutation");
    foreach (svg::Mode mode : {svg::Mode.COLOR,svg::Mode.ALPHA})
    {
        image::Owner raster=document.rasterize(images,{40,10},mode)!!;
        char[1600] pixels;
        check(raster.copy_rgba(pixels[..])!! == 1600,"Exact output dimensions rasterize with independent X/Y scale");
        raster.release()!!;
        for (uint y=0;y<10;y++)
        {
            for (uint x=0;x<40;x++)
            {
                uint at=(y*40+x)*4; bool filled=x>=4 && x<36 && y>=2 && y<8;
                check(pixels[at+3] == (filled ? 128 : 0),"Pinned resvg rectangle alpha and transparent exterior");
                if (mode == svg::Mode.ALPHA) { check(pixels[at] == 255 && pixels[at+1] == 255 && pixels[at+2] == 255,"Alpha icons retain white RGB for tinting even outside mask"); }
                else if (filled) { check(pixels[at] == 128 && pixels[at+1] == 64 && pixels[at+2] == 32,"Native premultiplied sRGB converted to existing straight RGBA image contract"); }
                else { check(!pixels[at] && !pixels[at+1] && !pixels[at+2],"Transparent colored output is canonical zero RGB"); }
            }
        }
    }
    svg::Document units=svg::parse(vectors,"<svg xmlns='http://www.w3.org/2000/svg' width='24pt' height='12pt'/>")!!;
    check(units.size()!!.width == 32 && units.size()!!.height == 16,"Intrinsic SVG units use 96 DPI"); units.release()!!;
    svg::Document curved=svg::parse(vectors,"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 40 40'><defs><clipPath id='c'><rect width='20' height='40'/></clipPath><linearGradient id='g'><stop stop-color='red'/><stop offset='1' stop-color='blue'/></linearGradient></defs><g clip-path='url(#c)'><circle cx='20' cy='20' r='18' fill='url(#g)'/></g></svg>")!!;
    image::Owner curve=curved.rasterize(images,{40,40})!!; curved.release()!!;
    char[6400] pixels; (void)curve.copy_rgba(pixels[..])!!; curve.release()!!;
    uint left=(20*40+10)*4; uint right=(20*40+30)*4;
    check(pixels[left] > pixels[left+2] && pixels[left+3] == 255 && !pixels[right+3],"Gradient, circle and local clip-path render through actual native kernel");
    bool fraction=false;
    for (uint at=3;at<pixels.len;at+=4) if (pixels[at]>0 && pixels[at]<255) fraction=true;
    check(fraction,"Vector edges retain antialias coverage");
    svg::Document hole=svg::parse(vectors,"<svg xmlns='http://www.w3.org/2000/svg' width='20' height='20'><path fill-rule='evenodd' d='M0 0H20V20H0Z M5 5H15V15H5Z'/></svg>")!!;
    image::Owner ring=hole.rasterize(images,{20,20},svg::Mode.ALPHA)!!; hole.release()!!;
    char[1600] ring_pixels; (void)ring.copy_rgba(ring_pixels[..])!!; ring.release()!!;
    check(ring_pixels[(2*20+2)*4+3] == 255 && !ring_pixels[(10*20+10)*4+3],"Even-odd SVG hole survives alpha-icon conversion");
    svg::Document reuse=svg::parse(vectors,"<svg xmlns='http://www.w3.org/2000/svg' width='20' height='20'><defs><rect id='r' width='4' height='4'/></defs><use href='#r' transform='translate(6 3)' fill='red'/></svg>")!!;
    image::Owner reused=reuse.rasterize(images,{20,20})!!; reuse.release()!!;
    (void)reused.copy_rgba(ring_pixels[..])!!; reused.release()!!;
    check(ring_pixels[(4*20+7)*4] == 255 && ring_pixels[(4*20+7)*4+3] == 255 && !ring_pixels[3],"Local use references and transforms render without external resolver");
}
fn void lifetime(svg::Registry* registry,image::Registry* images)
{
    usz before=raw::live();
    svg::Document owner=svg::parse(registry,SHAPE)!!;
    svg::Document alias_copy=owner;
    svg::Document clone=owner.clone()!!;
    svg::WeakDocument weak=owner.downgrade()!!;
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Live parsed owners prevent registry closure");
    owner.release()!!;
    check(@fault_is(alias_copy.size(),ownership::STALE_HANDLE),"Assignment aliases a lease and does not retain");
    svg::Document upgraded=weak.upgrade()!!;
    clone.release()!!;
    image::Owner raster=upgraded.rasterize(images,{20,10})!!;
    svg::Document taken=upgraded.take(); check(!upgraded.registry,"Explicit take clears source"); taken.release()!!;
    check(raw::live() == before && @fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final native retirement and checked weak failure");
    check(raster.size()!!.width == 20,"Immutable raster image survives parsed source retirement"); raster.release()!!;
    svg::Document replacement=svg::parse(registry,SHAPE)!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Reused object slot cannot revive weak source");
    uint thread=registry.thread; registry.thread=0;
    check(@fault_is(replacement.size(),svg::WRONG_THREAD),"Runtime thread guard before native access"); registry.thread=thread;
    svg::Registry* moved=mem::new(svg::Registry); defer mem::free(moved); *moved=*registry;
    svg::Document foreign=replacement; foreign.registry=moved;
    check(@fault_is(foreign.size(),svg::REGISTRY_MOVED),"Address-stable registry provenance checked");
    svg::Mode bad; *((uint*)&bad)=2;
    check(@fault_is(replacement.rasterize(images,{20,10},bad),svg::INVALID_SVG) && @fault_is(replacement.rasterize(images,{image::MAX_DIMENSION+1,10}),svg::INVALID_SVG),"Invalid modes/dimensions reject before output admission");
    replacement.release()!!;
    check(raw::live() == before,"Ownership paths balance actual native allocations");
}
fn void large_rasters(svg::Registry* registry,image::Registry* images)
{
    usz before=raw::live();
    svg::Document document=svg::parse(registry,SHAPE)!!;
    char[] pixels=mem::new_array(char,1024*768*4); defer mem::free(pixels);
    foreach (svg::Mode mode : {svg::Mode.COLOR,svg::Mode.ALPHA})
    {
        image::Owner raster=document.rasterize(images,{1024,768},mode)!!;
        check(raster.size()!!.width == 1024 && raster.size()!!.height == 768 && raster.copy_rgba(pixels)!! == pixels.len,"Large raster keeps exact independent target dimensions beyond the shared atlas");
        uint center=(384*1024+512)*4;
        check(pixels[center+3] == 128 && !pixels[3],"Large raster preserves semitransparent fill and transparent exterior");
        check(pixels[center] == (mode == svg::Mode.COLOR ? 128 : 255) && pixels[center+1] == (mode == svg::Mode.COLOR ? 64 : 255) && pixels[center+2] == (mode == svg::Mode.COLOR ? 32 : 255),"Large color and alpha modes keep the straight RGBA contract");
        raster.release()!!;
    }
    check(@fault_is(document.rasterize(images,{1,image::MAX_DIMENSION+1}),svg::INVALID_SVG),"Over-limit height rejects before native output allocation");
    document.release()!!;
    document=svg::parse(registry,"<svg xmlns='http://www.w3.org/2000/svg' width='1' height='1'><rect width='1' height='1' fill='blue'/></svg>")!!;
    foreach (image::Size size : {{image::MAX_DIMENSION,1},{1,image::MAX_DIMENSION}})
    {
        image::Owner raster=document.rasterize(images,size)!!;
        check(raster.copy_rgba(pixels)!! == image::MAX_DIMENSION*4 && pixels[2] == 255 && pixels[3] == 255 && pixels[image::MAX_DIMENSION*4-2] == 255,"Both exact dimension limits rasterize through the native backend");
        raster.release()!!;
    }
    document.release()!!;
    void* native;
    check(raw::parse(SHAPE.ptr,(usz)SHAPE.len,&native) == 0,"Private ABI boundary fixture parses");
    defer raw::free(native);
    char[] rejected=mem::new_array(char,(image::MAX_DIMENSION+1)*4); defer mem::free(rejected);
    foreach (&value : rejected) *value=77;
    check(raw::raster(native,image::MAX_DIMENSION+1,1,0,rejected.ptr,(usz)rejected.len) == 2 && raw::raster(native,1,image::MAX_DIMENSION+1,1,rejected.ptr,(usz)rejected.len) == 2,"Private ABI independently enforces both raster dimension bounds");
    check(raw::raster(native,20,10,0,rejected.ptr,4) == 2,"Private ABI rejects incorrect output lengths");
    foreach (value : rejected) check(value == 77,"Rejected native raster leaves caller storage untouched");
    check(raw::live() == before+1,"Large raster owners do not retain parsed source trees");
}
fn void failures(svg::Registry* registry)
{
    usz before=raw::live();
    check(@fault_is(svg::parse(registry,""),svg::INVALID_SVG) && @fault_is(svg::parse(registry,"<svg>"),svg::INVALID_SVG),"Empty/malformed XML rejects");
    char[2] invalid={0xc0,0x80}; check(@fault_is(svg::parse(registry,(String)invalid[..]),svg::INVALID_SVG),"Malformed UTF8 rejects");
    String[6] unsupported={"<svg xmlns='http://www.w3.org/2000/svg'><text>x</text></svg>","<svg xmlns='http://www.w3.org/2000/svg'><image href='https://example.invalid/a.png'/></svg>","<svg xmlns='http://www.w3.org/2000/svg'><use href='file.svg#x'/></svg>","<svg xmlns='http://www.w3.org/2000/svg'><filter id='x'/></svg>","<svg xmlns='http://www.w3.org/2000/svg'><animate attributeName='x'/></svg>","<svg xmlns='http://www.w3.org/2000/svg'><foreignObject/></svg>"};
    foreach (source : unsupported) check(@fault_is(svg::parse(registry,source),svg::UNSUPPORTED_SVG),"Unsupported content fails explicitly");
    char[] large=mem::new_array(char,svg::MAX_BYTES+1); defer mem::free(large);
    check(@fault_is(svg::parse(registry,(String)large),svg::INVALID_SVG),"Input capacity checked before parse");
    svg::Document[64] owners;
    foreach (&owner : owners) *owner=svg::parse(registry,SHAPE)!!;
    check(raw::live() == before+64 && @fault_is(svg::parse(registry,SHAPE),ownership::CAPACITY),"Full registry rejects after scoped parsed-document cleanup");
    check(raw::live() == before+64,"Failed registry admission releases temporary native document");
    foreach (&owner : owners) owner.release()!!;
    check(raw::live() == before,"All actual native documents retire");
}
fn void append(char[] target,sz* offset,String part)
{ foreach (byte : part) { target[*offset]=byte; *offset=*offset+1; } }
fn void limits(svg::Registry* registry,image::Registry* images)
{
    usz before=raw::live();
    char[] xml=mem::new_array(char,100000); defer mem::free(xml);
    sz length=0; append(xml,&length,"<svg xmlns='http://www.w3.org/2000/svg'>");
    for (uint i=0;i<130;i++) append(xml,&length,"<g>");
    for (uint i=0;i<130;i++) append(xml,&length,"</g>");
    append(xml,&length,"</svg>");
    check(@fault_is(svg::parse(registry,(String)xml[:length]),svg::CAPACITY),"Excessive nesting rejects before native SVG normalization");
    length=0; append(xml,&length,"<svg xmlns='http://www.w3.org/2000/svg'>");
    for (uint i=0;i<16400;i++) append(xml,&length,"<g/>");
    append(xml,&length,"</svg>");
    check(@fault_is(svg::parse(registry,(String)xml[:length]),svg::INVALID_SVG),"XML parser node budget rejects bounded input with too many nodes");
    svg::Document document=svg::parse(registry,SHAPE)!!;
    svg::Document[] clones=mem::new_array(svg::Document,255); defer mem::free(clones);
    foreach (&clone : clones) *clone=document.clone()!!;
    check(@fault_is(document.clone(),ownership::CAPACITY) && document.size()!!.width == 20,"Lease exhaustion preserves parsed owner");
    foreach (&clone : clones) clone.release()!!;
    image::Owner[] owners=mem::new_array(image::Owner,64); defer mem::free(owners);
    char[4] white={255,255,255,255};
    foreach (&owner : owners) *owner=image::rgba(images,1,1,white[..])!!;
    check(@fault_is(document.rasterize(images,{20,10}),ownership::CAPACITY) && document.size()!!.width == 20,"Full target registry rejects without consuming parsed source");
    foreach (&owner : owners) owner.release()!!;
    image::Owner retry=document.rasterize(images,{20,10})!!; retry.release()!!;
    document.release()!!;
    svg::Document tiny=svg::parse(registry,"<svg xmlns='http://www.w3.org/2000/svg' width='1e-38' height='1e-38'/>")!!;
    check(@fault_is(tiny.rasterize(images,{20,10}),svg::CAPACITY),"Nonrepresentable target/source scale rejects before native render"); tiny.release()!!;
    check(raw::live() == before,"Node/depth/lease/image-capacity failures balance native source lifetime and remain retryable");
}
fn void run()
{
    svg::Registry* vectors=mem::new(svg::Registry); defer mem::free(vectors); vectors.init()!!;
    image::Registry* images=mem::new(image::Registry); defer mem::free(images); images.init()!!;
    usz before=raw::live(); colors(vectors,images); lifetime(vectors,images); large_rasters(vectors,images); failures(vectors); limits(vectors,images);
    images.close()!!; vectors.close()!!;
    check(@fault_is(svg::parse(vectors,SHAPE),svg::REGISTRY_CLOSED) && raw::live() == before,"Closed registry rejects while storage remains alive");
    io::printn("SVG V136 checks passed: actual pinned resvg vectors/gradients/clips/holes, straight RGBA and alpha icons, parsed lifetimes, native cleanup and admission/runtime guards");
}
