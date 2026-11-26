// Selected add_fonts generation behavior adapts pinned GPUI text_system.rs and
// Windows direct_write.rs, Zed Industries, Apache-2.0. Transactional staging,
// flattened explicit pins and bounded C3 values are original integration policy.
module text;
struct FontBytes { char[] bytes; }
fn void? font_addition_preflight(TextSystem* system,FontRegistry* registry,usz count) @private
{
    text_system_ok(system)!; font_registry_ok(registry)!;
    if (!count) return;
    if (count>FONT_SET_FILE_LIMIT) return INVALID_TEXT~;
    if (system.epoch==ulong::max) return FONT_IDENTITY_EXHAUSTED~;
    if (font_set_owner_present(system.state.provider) && (uint)count>FONT_SET_FILE_LIMIT-font_set_resource(system.state.provider)!.count) return INVALID_TEXT~;
}
fn void? TextSystem.add_font_files(&self,FontRegistry* registry,FontFile[] files)
{
    font_addition_preflight(self,registry,files.len)!;
    if (!files.len) return;
    FontSet staged=extend_font_set(registry,self.state.provider,files)!;
    defer staged.dispose();
    self.set_font_collection(staged)!;
}
fn void? TextSystem.add_fonts(&self,FontRegistry* registry,FontBytes[] inputs)
{
    font_addition_preflight(self,registry,inputs.len)!;
    if (!inputs.len) return;
    FontFile[FONT_SET_FILE_LIMIT] files; uint count;
    defer { for (uint i=count;i>0;i--) files[i-1].dispose(); }
    foreach (input : inputs) { files[count]=font_bytes(registry,input.bytes)!; count++; }
    self.add_font_files(registry,files[:count])!;
}
