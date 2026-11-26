module testing;
import gpui,platform,libc;
struct ClockSlot @private {ulong owner,now;}
tlocal ClockSlot[8] clocks @private;
tlocal ulong next_context @private=1;
fn ulong clock_read(uint slot) @private
{
    // App.now validates its owning thread before this no-userdata callback.
    // A closed App cannot read a reused slot through checked App APIs.
    if(!clocks[slot].owner)libc::abort();return clocks[slot].now;
}
fn ulong clock0() @private =>clock_read(0);
fn ulong clock1() @private =>clock_read(1);
fn ulong clock2() @private =>clock_read(2);
fn ulong clock3() @private =>clock_read(3);
fn ulong clock4() @private =>clock_read(4);
fn ulong clock5() @private =>clock_read(5);
fn ulong clock6() @private =>clock_read(6);
fn ulong clock7() @private =>clock_read(7);
gpui::Clock[8] clock_functions @private={&clock0,&clock1,&clock2,&clock3,&clock4,&clock5,&clock6,&clock7};
fn uint? reserve_clock(ulong identity,ulong now) @private
{foreach(i,clock:clocks)if(!clock.owner){clocks[i]={identity,now};return (uint)i;}return CLOCK_CAPACITY~;}
