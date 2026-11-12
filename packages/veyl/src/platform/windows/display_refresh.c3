// Pinned gpui_windows/display.rs165-185, ea95303bb29685e08d633efcba2650ca9c98835c,
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0. Native ABI private.
module platform::windows::display_refresh @private;
alias ReadMode=fn int(ushort* device,uint* hertz);
extern fn int read_mode(ushort* device,uint* hertz) @cname("gpui_display_refresh_hz");
struct Interval {bool known;ulong nanoseconds;}
// Duration::from_secs_f64(1.0/hz) rounds the actual binary reciprocal to nearest
// nanoseconds, ties to even. Integer two-limb multiplication preserves the
// fractional bits instead of a second floating-point rounding at 1e9*x.
fn Interval from_hertz(uint hertz)
{
    if(hertz<=1)return {};
    ulong bits=bitcast(1.0/(double)hertz,ulong);
    ulong significand=(bits&0x000fffffffffffffUL)|0x0010000000000000UL;
    uint shift=1075-(uint)((bits>>52)&2047);
    ulong low_product=(significand&0xffffffffUL)*1000000000UL;
    ulong high_product=(significand>>32)*1000000000UL;
    ulong low_high=high_product<<32;ulong low,carry;
    if(ulong::max-low_product<low_high){low=low_high-(ulong::max-low_product)-1;carry=1;}
    else {low=low_product+low_high;}
    ulong high=(high_product>>32)+carry;ulong result;bool above,tie;
    if(shift<64)
    {
        result=(high<<(64-shift))|(low>>shift);
        ulong remainder=low&((1UL<<shift)-1);ulong half=1UL<<(shift-1);
        above=remainder>half;tie=remainder==half;
    }
    else if(shift==64)
    {result=high;above=low>(1UL<<63);tie=low==(1UL<<63);}
    else
    {
        uint upper_shift=shift-64;
        result=high>>upper_shift;
        ulong remainder=high&((1UL<<upper_shift)-1);ulong half=1UL<<(upper_shift-1);
        above=remainder>half || (remainder==half && low!=0);tie=remainder==half && !low;
    }
    if(above || (tie && (result&1)))result++;
    return {true,result};
}
fn Interval query(ushort* device,ReadMode reader=&read_mode)
{
    if(!device || !reader)return {};
    uint hertz;
    if(!reader(device,&hertz))return {};
    return from_hertz(hertz);
}
