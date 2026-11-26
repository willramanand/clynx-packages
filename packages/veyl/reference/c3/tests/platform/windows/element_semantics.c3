// Real retained projection -> existing C3 encoder and actual Rust ABI facts.
// No Adapter/HWND creation, live UIA client, desktop input or AT qualification.
module native_element_semantics_checks;
import element_semantics_checks @public,accessibility @public,platform::a11y_native @public,std::io;
alias checks=module element_semantics_checks;alias a11y=module accessibility;alias native=module platform::a11y_native;
fn void run()
{
    checks::check(native::verify_abi(),"Actual Rust/C3 private ABI remains compatible without provider creation");
    a11y::Snapshot* source=mem::new(a11y::Snapshot);defer mem::free(source);checks::copy_fixture_snapshot(source);
    checks::check(source.valid()!!,"Copied retained snapshot remains valid after all source UI/Store/App owners close");
    native::Snapshot* packet=mem::new(native::Snapshot);defer mem::free(packet);native::encode(source,packet)!!;
    a11y::NodeId editor=checks::named(source,"editor");a11y::NodeId button=checks::named(source,"button");
    native::Node* field;native::Node* click;native::Node* text;
    foreach(&node:packet.nodes[:packet.node_count]){if(node.id==(ulong)editor)field=node;if(node.id==(ulong)button)click=node;}
    checks::check(packet.abi==2 && packet.tree==source.tree && packet.revision==source.revision && packet.node_count==4 && field && click,"Real generated window/button/editor/synthetic run pass complete identity through private packet");
    // Independent pinned AccessKit0.24.1 role/action identities: TextInput17,
    // Button18, TextRun1; SetValue20, SetTextSelection18, ReplaceSelectedText10.
    checks::check(field.role==17 && click.role==18 && field.actions&(1U<<20) && field.actions&(1U<<18) && field.actions&(1U<<10) && click.actions&1U,"Projected actual controls encode pinned role/action identities");
    foreach(&node:packet.nodes[:packet.node_count])if(node.id==field.anchor)text=node;
    checks::check(field.geometry==1 && field.bounds[0]==0 && field.bounds[1]==25 && field.bounds[2]==150 && field.bounds[3]==30 && field.selection==1 && field.anchor==field.focus && field.anchor_character==1 && field.focus_character==1,"Device client bounds and actual editor selection survive encoding exactly once");
    checks::check(text && text.role==1 && text.parent==field.id && text.characters==1 && text.character_count==1 && packet.characters[text.character_offset]==1,"Synthetic TextRun identity/parent and grapheme byte length survive copied lifetime");
    native::Range value=text.strings[2]; // StringProperty.VALUE pinned index2.
    checks::check(value.present==1 && value.length==1 && packet.text[value.offset]=='A',"Actual committed editor value reaches native bytes without retained model pointers");
    io::printn("Retained semantics native packet/real Rust ABI checks passed; no native window or AT client");
}
