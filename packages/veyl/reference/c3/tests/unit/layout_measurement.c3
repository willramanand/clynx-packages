module layout_measurement_checks;
import ui::layout, std::io, libc;
alias ly=module ui::layout;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("LAYOUT MEASUREMENT CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void run()
{
    ly::AvailableSpace zero=ly::definite(0); zero.validate()!!;
    ly::AvailableSpace minimum=ly::min_content(); minimum.validate()!!;
    ly::AvailableSpace maximum=ly::max_content(); maximum.validate()!!;
    check(minimum.kind != maximum.kind && minimum.kind != zero.kind,"three distinct constraints");
    ly::Measurement request={.node=7,.known={ly::known(0),{}},.available={minimum,maximum}};
    request.validate()!!;
    check(request.known.width.known && !request.known.height.known,"known zero differs from unknown");
    request.available.width=ly::definite(-1);
    request.validate()!!;
    check(request.available.width.pixels == -1,"finite negative definite space is preserved for oversized box constraints");
    request.known.width=ly::known(-1);
    check(@fault_is(request.validate(),ly::INVALID_CONSTRAINT),"negative known size rejected independently of available space");
    request.known.width=ly::known(0);
    request.available.width=minimum; request.available.width.pixels=1;
    check(@fault_is(request.validate(),ly::INVALID_CONSTRAINT),"indefinite payload must be canonical");
    request.available.width=minimum; request.known.height.pixels=1;
    check(@fault_is(request.validate(),ly::INVALID_CONSTRAINT),"unknown payload must be canonical");
    request.known.height={};
    uint* kind_bits=(uint*)&request.available.width.kind; *kind_bits=99;
    check(@fault_is(request.validate(),ly::INVALID_CONSTRAINT),"forged enum rejected");
    request.available.width=ly::definite(bitcast(0x7f800000U,float));
    check(@fault_is(request.validate(),ly::INVALID_CONSTRAINT),"nonfinite available space rejected");
    ly::Size result={1,bitcast(0x7fc00000U,float)};
    check(@fault_is(result.validate(),ly::INVALID_MEASUREMENT),"nonfinite measured result rejected");
    result={-1,0};
    check(@fault_is(result.validate(),ly::INVALID_MEASUREMENT),"negative measured result rejected");
    result={0,0}; result.validate()!!;
    io::printn("Layout measurement V117 checks passed: definite/min/max-content, known zero, canonical payloads and numeric/enum guards");
}
