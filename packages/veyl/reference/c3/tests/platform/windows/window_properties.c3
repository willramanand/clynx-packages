// Pinned GPUI current-mode rates use Duration::from_secs_f64(1.0/hz).
// Golden values below are independently produced by Rust std Duration, including
// binary-reciprocal2GHz and ties-even1024Hz; no window/monitor operation is run.
module native_window_property_checks;
import platform::windows::display_refresh @public,platform::windows::displays @public,platform::displays @public;
import window_property_checks @public,std::io;
alias refresh=module platform::windows::display_refresh;alias checks=module window_property_checks;
uint frequency,calls;bool fail;
fn int mode(ushort* device,uint* output)
{calls++;checks::check(device[0]=='D' && device[1]==0,"Private refresh reader receives copied monitor device name");*output=frequency;return (int)!fail;}
fn void run()
{
    uint[23] hertz={0,1,2,3,59,60,72,120,144,165,240,360,1000,1024,2048,4096,62500000,125000000,250000000,500000000,1000000000,2000000000,uint::max};
    ulong[23] expected={0,0,500000000,333333333,16949153,16666667,13888889,8333333,6944444,6060606,4166667,2777778,1000000,976562,488281,244141,16,8,4,2,1,1,0};
    ushort[2] device={'D',0};
    foreach(i,hz:hertz)
    {
        frequency=hz;refresh::Interval copied=refresh::query(&device[0],&mode);
        checks::check(copied.known==(hz>1) && copied.nanoseconds==expected[i],"Pinned integer mode rates match independent Rust binary Duration rounding/unknowns");
    }
    checks::check(calls==23,"Exactly one readonly mode query per requested source device");
    fail=true;checks::check(!refresh::query(&device[0],&mode).known,"Native mode failure remains optional unknown despite partial output");fail=false;
    uint before=calls;checks::check(!refresh::query(null,&mode).known && !refresh::query(&device[0],null).known && calls==before,"Missing private input/reader does not call a native function");
    platform::displays::Info info=checks::display().info;info.refresh_interval_known=false;
    checks::check(!info.valid(),"Unknown copied refresh interval rejects a noncanonical numeric payload");
    info.refresh_interval_ns=0;checks::check(info.valid(),"Unknown refresh leaves otherwise valid display metadata available");
    info.refresh_interval_known=true;checks::check(info.valid(),"Source Some(Duration::ZERO) remains distinguishable from unknown at extreme valid SDK rates");
    io::printn("Native window property V241 refresh checks passed");
}
