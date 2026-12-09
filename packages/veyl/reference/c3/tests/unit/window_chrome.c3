module window_chrome_checks;
import platform::windowing,std::io,std::math,libc;
alias ch=module platform::windowing;
fn void check(bool yes,String message){if(!yes){io::eprintfn("WINDOW CHROME CHECK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch err=#expression)return err==expected;return false;}
fn ch::State metrics(uint width=640,uint height=480,uint dpi=96)=>{.bounds={0,0,width,height},.dpi=dpi,.scale=(float)dpi/96};
fn ch::ChromeLayout layout()
{ch::ChromeRegion[2] regions={{{0,0,640,40},ch::ChromeHit.DRAG},{{50,0,100,40},ch::ChromeHit.CLIENT}};return ch::chrome_layout(metrics(),regions[..])!!;}
fn void run()
{
    ch::Options options=ch::options()!!;check(options.chrome==ch::ChromeMode.SYSTEM&&options.titlebar,"default window chrome policy unchanged");
    options=options.with_chrome(ch::ChromeMode.CLIENT)!!;check(!options.titlebar,"checked client mode removes native caption explicitly");
    options.titlebar=true;check(@fault_is(options.canonical(),ch::INVALID_OPTIONS),"conflicting client/native titlebars reject");options.titlebar=false;
    options.kind=ch::Kind.POPUP;check(@fault_is(options.canonical(),ch::INVALID_OPTIONS),"popup has no custom client-frame policy");
    ch::ChromeRegion[1] source={{{0,0,100,40},ch::ChromeHit.DRAG}};ch::ChromeLayout copied=ch::chrome_layout(metrics(),source[..])!!;source[0].bounds.x=999;
    check(copied.regions[0].bounds.x==0&&copied.width==640&&copied.dpi==96,"regions and frame metrics copied independently");
    float[3] scales={1,1.5f,2};foreach(scale:scales){ch::ChromeBounds bounds=ch::chrome_bounds(10,20,30,40,scale)!!;check(bounds.x==10*scale&&bounds.width==30*scale,"logical helper converts once with supplied fractional density");}
    check(@fault_is(ch::chrome_bounds(0,0,10,10,0),ch::INVALID_OPTIONS)&&@fault_is(ch::chrome_bounds(0,0,16384,1,2),ch::INVALID_OPTIONS),"invalid scale/scaled bounds reject");
    ch::ChromeLayout invalid=layout();invalid.count=33;check(@fault_is(invalid.canonical(),ch::INVALID_OPTIONS),"fixed region capacity checked before indexing");
    invalid=layout();invalid.regions[0].bounds.width=-1;check(@fault_is(invalid.canonical(),ch::INVALID_OPTIONS),"negative region extent rejects");
    invalid=layout();invalid.regions[0].bounds.x=bitcast(0x7fc00000U,float);check(@fault_is(invalid.canonical(),ch::INVALID_OPTIONS),"nonfinite region rejects");
    invalid=layout();invalid.regions[0].hit=bitcast(99U,ch::ChromeHit);check(@fault_is(invalid.canonical(),ch::INVALID_OPTIONS),"forged hit kind rejects");
    ch::ChromeStatus status={.mode=ch::ChromeMode.CLIENT,.regions_ready=true,.width=640,.height=480,.dpi=96,.regions=2};check(status.valid(),"copied chrome status admits current region packet");status.mode=ch::ChromeMode.SYSTEM;check(!status.valid(),"system chrome cannot claim client region authority");
    ch::FrameAppearance appearance={.dark=true,.corners=ch::CornerStyle.ROUND,.border=ch::frame_rgb(0),.caption=ch::frame_rgb(0xabcdef),.text=ch::frame_rgb(0xffffff)};appearance.canonical()!!;
    appearance.border=ch::frame_color_none();appearance.canonical()!!;appearance.caption=ch::frame_color_none();check(@fault_is(appearance.canonical(),ch::INVALID_OPTIONS),"NONE only applies to DWM border");
    appearance={.text=ch::frame_rgb(0x1000000)};check(@fault_is(appearance.canonical(),ch::INVALID_OPTIONS),"frame colors are explicit24bit sRGB");
    appearance={.corners=bitcast(99U,ch::CornerStyle)};check(@fault_is(appearance.canonical(),ch::INVALID_OPTIONS),"forged corner style rejects");
    ch::FrameAppearanceStatus frame={.configured=true,.requested={.dark=true},.accepted={.dark=true}};check(frame.valid(),"partial acceptance remains explicit without implying atomicOSupdate");frame.configured=false;check(!frame.valid(),"unconfigured snapshot cannot claim accepted attribute");
    ch::BackgroundAppearance[5] modes={ch::BackgroundAppearance.OPAQUE,ch::BackgroundAppearance.TRANSPARENT,ch::BackgroundAppearance.BLURRED,ch::BackgroundAppearance.MICA,ch::BackgroundAppearance.MICA_ALT};
    foreach(mode:modes){ch::BackgroundStatus value={.requested=mode,.configured=true,.available=true,.accepted=true,.surface=ch::SurfaceTransparency.UNSUPPORTED};check(value.valid(),"V259 OS acceptance and unavailable surface transparency are independent");check(mode.clear_color()!!.a==(mode==ch::BackgroundAppearance.OPAQUE?1.0f:0.0f),"V259 source opaque/transparent clear policy");}
    ch::BackgroundStatus background={.configured=true,.accepted=true};check(!background.valid(),"V259 accepted backdrop requires an available native API");
    background={.requested=ch::BackgroundAppearance.MICA};check(!background.valid(),"V259 unconfigured background has default opaque request only");
    options=ch::options()!!;options.background=bitcast(99U,ch::BackgroundAppearance);check(@fault_is(options.canonical(),ch::INVALID_OPTIONS),"V259 invalid background rejects before native creation");
    io::printn("Window chrome copied-value checks passed: explicit client mode, bounded copied caller-pixel regions/fractional conversion, canonical appearance and malformed/status admission");
}
