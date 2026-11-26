// Real custom leaf -> retained copied projection -> existing native encoder.
// No provider/HWND, OS input, or accessibility client qualification.
module native_custom_editor_checks;
import custom_editor_semantics_checks @public,accessibility @public,platform::a11y_native @public,platform,std::io;
alias checks=module custom_editor_semantics_checks;alias a11y=module accessibility;alias native=module platform::a11y_native;
fn int no_wake(usz target,ulong generation,ulong identity,uint message)=>1;
fn void run()
{
    checks::check(native::verify_abi(),"Private native ABI still matches actual Rust bridge");
    a11y::Snapshot* source=mem::new(a11y::Snapshot);defer mem::free(source);checks::copy_fixture_snapshot(source);
    checks::check(source.valid()!!,"Copied custom editor snapshot survives source tree/app retirement");
    native::Snapshot* packet=mem::new(native::Snapshot);defer mem::free(packet);native::encode(source,packet)!!;
    native::Node* field;native::Node* text;
    foreach(&node:packet.nodes[:packet.node_count])if(node.role==31)field=node;
    checks::check(packet.abi==2 && packet.node_count==3 && field && field.selection==1 && field.anchor==field.focus && field.anchor_character==4 && field.focus_character==1,"Multiline role and reverse custom selection encode pinned AccessKit identities");
    foreach(&node:packet.nodes[:packet.node_count])if(node.id==field.anchor)text=node;
    checks::check(text && text.role==1 && text.parent==field.id && text.characters==1 && text.character_count==4,"Custom synthetic TextRun encodes with actual parent and four logical characters");
    checks::check(packet.characters[text.character_offset]==3 && packet.characters[text.character_offset+1]==4 && packet.characters[text.character_offset+2]==1 && packet.characters[text.character_offset+3]==1,"Combining cluster, supplementary scalar and LF preserve exact UTF8 grapheme lengths through native packet");
    native::Range value=text.strings[2];
    checks::check(value.present==1 && (String)packet.text[value.offset:value.length]==checks::VALUE,"Committed custom editor VALUE reaches independently owned native bytes");
    // Real bridge create projects the packet (model.rs validate incl. rule B)
    // before an inactive adapter; a fake HWND is never messaged.
    foreach(checks::EditorShape shape:{checks::EditorShape.SIBLINGS,checks::EditorShape.NESTED,checks::EditorShape.TRAILING})
    {
        checks::copy_editor_shape(shape,source);native::encode(source,packet)!!;
        native::Target target={.hwnd=1,.identity=1,.generation=1,.demand=1,.thread=platform::thread_id(),.wake=&no_wake};void* provider;
        int status=native::create(&target,packet,&provider);
        checks::check(status==0 && provider,"Empty editor run shapes from C3 projection pass the native bridge");
        (void)native::release(provider);
    }
    io::printn("Custom editor native packet/real Rust ABI checks passed; no OS accessibility client");
}
