module edit_input_checks;
import input, text::editing, std::io, std::math, libc;
alias e = module text::editing;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("EDIT INPUT CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn input::Event character(uint scalar) => {.kind = input::Kind.TEXT, .scalar = (input::Scalar)scalar};
fn input::Event key(input::Key code, input::Modifiers modifiers = (input::Modifiers)0) => {.kind = input::Kind.KEY_DOWN, .key = code, .modifiers = modifiers};
fn void run()
{
    char[4] bytes;
    check(input::encode((input::Scalar)0x1f600, bytes[..])!! == "😀", "Supplementary scalar encodes to UTF8");
    check(input::encode((input::Scalar)0xe9, bytes[..])!! == "é", "BMP scalar encodes to UTF8");
    check(@fault_is(input::encode((input::Scalar)0xd800, bytes[..]), input::INVALID_EVENT), "Surrogate scalar rejects");
    check(@fault_is(input::encode((input::Scalar)0x1f600, bytes[:3]), input::INVALID_EVENT), "Insufficient encoding slice rejects before output");
    e::History* history = mem::new(e::History);
    defer mem::free(history);
    e::Buffer value = e::buffer("A")!!;
    check(!history.dispatch(&value, character(0x1f600), false)!!.changed() && value.value()!! == "A", "Unfocused model cannot admit text");
    (void)history.dispatch(&value, character(0x1f600), true)!!;
    check(value.value()!! == "A😀", "Focused text event enters model through history");
    (void)history.dispatch(&value, key(input::Key.BACKSPACE), true)!!;
    check(value.value()!! == "A", "Mapped backspace deletes whole scalar");
    (void)history.dispatch(&value, key(input::Key.Z, input::CONTROL), true)!!;
    check(value.value()!! == "A😀", "Control Z routes undo");
    (void)history.dispatch(&value, key(input::Key.Z, input::CONTROL | input::SHIFT), true)!!;
    check(value.value()!! == "A", "Control Shift Z routes redo");
    (void)history.dispatch(&value, key(input::Key.A, input::CONTROL), true)!!;
    check(value.range()!!.start == 0 && value.range()!!.end == 1, "Control A selects all");
    (void)history.dispatch(&value, character(0x4e2d), true)!!;
    check(value.value()!! == "中", "Text replaces active selection");
    (void)history.dispatch(&value, key(input::Key.HOME), true)!!;
    (void)history.dispatch(&value, key(input::Key.RIGHT, input::SHIFT), true)!!;
    check(value.selection()!!.anchor == 0 && value.selection()!!.caret == 3, "Mapped shift movement preserves directional anchor");
    ulong revision = value.revision;
    check(!history.dispatch(&value, character(10), true)!!.changed() && value.revision == revision, "Single-line controller ignores line controls");
    check(!history.dispatch(&value, key(input::Key.Z, input::ALT), true)!!.changed(), "Alt shortcut cannot edit text");
    input::Event invalid = character(0x110000);
    check(@fault_is(history.dispatch(&value, invalid, true), input::INVALID_EVENT), "Invalid scalar rejects before model mutation");
    invalid = character(0xdfff);
    check(@fault_is(history.dispatch(&value, invalid, false), input::INVALID_EVENT), "Event validation still runs for inactive dispatch");
    invalid = key(input::Key.LEFT); invalid.scalar = (input::Scalar)65;
    check(!invalid.valid(), "Scalar payload cannot hide in unrelated event kind");
    float infinity = (float)math::FLOAT_MAX; infinity *= 2;
    invalid = character(65); invalid.x = infinity;
    check(!invalid.valid(), "Nonfinite unused packet fields reject consistently");
    history.clear();value=e::buffer()!!;
    input::Key[7] boundaries={input::Key.LEFT,input::Key.RIGHT,input::Key.HOME,input::Key.END,input::Key.BACKSPACE,input::Key.DELETE,input::Key.A};
    foreach(code:boundaries){
        e::DispatchOutcome outcome=history.dispatch_outcome(&value,key(code,code==input::Key.A?input::CONTROL:(input::Modifiers)0),true)!!;
        check(outcome.handled&&!outcome.change.changed(),"Recognized empty-buffer boundary/default is handled without fabricating an edit");
    }
    check(history.dispatch_outcome(&value,key(input::Key.Z,input::CONTROL),true)!!.handled&&!value.length,"Empty undo remains recognized");
    check(!history.dispatch_outcome(&value,key(input::Key.F1),true)!!.handled,"Unknown key is not an editor default");
    check(!history.dispatch_outcome(&value,key(input::Key.LEFT,input::ALT),true)!!.handled,"Excluded modifier combination is unhandled");
    check(!history.dispatch_outcome(&value,key(input::Key.BACKSPACE),false)!!.handled,"Unfocused default is unhandled");
    check(!history.dispatch_outcome(&value,character(10),true)!!.handled,"Rejected line control is not accepted input");
    e::DispatchOutcome inserted=history.dispatch_outcome(&value,character('B'),true)!!;
    check(inserted.handled&&inserted.change.text_changed&&value.value()!!=="B","Accepted text reports both handling and actual mutation");
    e::Buffer preserved=value;uint count=history.count;
    check(@fault_is(history.dispatch_outcome(&value,character(0xdfff),true),input::INVALID_EVENT)&&value.value()!!==preserved.value()!!&&history.count==count,"Invalid event produces a fault, never a handled report or mutation");
    io::printn("Editing input checks passed: scalar encoding, explicit focus gate, mapped selection/delete/undo, malformed packet rejection");
}
