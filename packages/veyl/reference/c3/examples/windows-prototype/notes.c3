// App-owned bounded editor. GPUI supplies transport, shaping and element phases;
// this workbench owns multiline policy, explicit history and composition state.
module waypoint;
import ui,ui::elements @public,ui::custom,ui::layout,text,text::editing,text::composition,text::unicode;
import ui::input_handler,ui::input_handler::capture,input,platform::clipboard,std::math,std::io;
import ui::accessibility,ui::accessibility::capture,accessibility;
import std::core::mem::allocators;
alias el=module ui::elements;
alias edit=module text::editing;
alias ih=module ui::input_handler;
struct NotesController
{
    edit::History history;text::composition::Session composition;
    text::ParagraphNavigation navigation;text::CaretAffinity affinity;
    char[edit::LIMIT] navigation_text;uint navigation_length,navigation_builds,navigation_hits,navigation_weight;
    float navigation_width,navigation_size,navigation_height,scroll_x;bool navigation_valid;
    ui::Rect area;float scroll,preferred_x;uint anchor;bool drag,preserve_x;
}
struct NotesPaint {Session* session;edit::Buffer displayed;edit::Selection selected;edit::Range marked;ui::Color ink;bool composing;}
struct NotesLayout {uint unused;}
struct NotesPrepaint {text::Run run;bool focused;}
alias NotesCustomLayout=ui::custom::Layout{NotesPaint,NotesLayout,NotesPrepaint};
const float NOTES_SIZE=15;
const float NOTES_HEIGHT=23;
// Native minimum extents are device pixels, so high DPI can make the viewport
// narrower than admission width. Keep a 384px logical wrap column and pan the
// caret horizontally inside that clipped viewport. The column caps at 620px;
// twelve rows bound the paragraph raster. Real monitor transitions remain
// separate qualification.
const float NOTES_WRAP_MIN=384;
// App policy is Segoe UI with an explicit weight, size and line height. Owned
// UTF8 bytes avoid revision collisions between committed and composition text.
// Navigation contains copied logical geometry, independent of atlas epochs.
fn void? NotesController.prepare_navigation(&self,text::Atlas* atlas,String value,float width,float size=NOTES_SIZE,float height=NOTES_HEIGHT,uint weight=400)
{
    if(self.navigation_valid && self.navigation_width==width && self.navigation_size==size && self.navigation_height==height && self.navigation_weight==weight && self.navigation_length==value.len && (String)self.navigation_text[:self.navigation_length]==value)
    {self.navigation_hits++;return;}
    // A later raster/frame failure may leave this geometry unpublished. Exact
    // keys permit safe retry; a failed navigation build never becomes a hit.
    self.navigation_valid=false;
    atlas.paragraph_navigation_into(value,size,width,&self.navigation,text::font("Segoe UI",weight)!,text::line_options(height)!)!;
    foreach(i,byte:value)self.navigation_text[i]=byte;
    self.navigation_length=(uint)value.len;self.navigation_width=width;self.navigation_size=size;self.navigation_height=height;self.navigation_weight=weight;self.navigation_valid=true;self.navigation_builds++;
}
fn bool? notes_admitted(Session* session,String value)
{
    text::ParagraphRun? measured=session.tree.state.scene.atlas.measure_paragraph(value,NOTES_SIZE,NOTES_WRAP_MIN,{},text::line_options(NOTES_HEIGHT)!);
    if(catch error=measured){if(error==text::TEXT_FULL)return false;return error~;}
    return measured.plan.count<=12;
}
fn el::ElementId? Session.notes_element(&self)
{el::Key[5] path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)3,(el::Key)66};return self.tree.find(path[..]);}
fn bool NotesController.cancel_composition(&self)
{bool active=self.composition.active;self.composition.cancel();self.preserve_x=false;return active;}
// Composition ranges retain exact scalar offsets. Presentation projects a
// provisional scalar boundary to the enclosing grapheme's edge; edit motion
// continues to admit only the geometry snapshot's grapheme destinations.
fn uint NotesController.visual_offset(&self,uint offset,bool forward=false)
{
    uint result=forward?self.navigation.length:0;
    foreach(entry:self.navigation.carets[:self.navigation.count])
    {uint candidate=entry.position.offset;if(forward?candidate>=offset&&candidate<result:candidate<=offset&&candidate>result)result=candidate;}
    return result;
}
fn NotesCustomLayout? notes_request(NotesPaint* paint,el::CustomContext context)=>{.intrinsic={160,156}};
fn NotesPrepaint? notes_prepaint(NotesPaint* paint,NotesLayout* layout,el::CustomContext context)
{
    ui::Rect bounds=context.bounds()!;NotesController* notes=paint.session.notes;
    notes.area={bounds.x+12,bounds.y+12,math::min(620.0f,math::max(1.0f,bounds.width-24)),math::max(1.0f,bounds.height-24)};
    String value=paint.displayed.value()!;ui::Scene* scene=context.frame.tree.state.staging;
    float width=math::max(NOTES_WRAP_MIN,notes.area.width);
    notes.prepare_navigation(&scene.atlas,value,width)!;
    text::ParagraphPosition position={notes.visual_offset(paint.selected.caret),notes.affinity};
    text::Caret caret=notes.navigation.caret(position)!;
    if(caret.x<notes.scroll_x)notes.scroll_x=caret.x;
    if(caret.x+1>notes.scroll_x+notes.area.width)notes.scroll_x=caret.x+1-notes.area.width;
    notes.scroll_x=math::max(0.0f,math::min(notes.scroll_x,math::max(0.0f,notes.navigation.plan.width+1-notes.area.width)));
    if(caret.y<notes.scroll)notes.scroll=caret.y;
    if(caret.y+caret.height>notes.scroll+notes.area.height)notes.scroll=caret.y+caret.height-notes.area.height;
    notes.scroll=math::max(0.0f,math::min(notes.scroll,math::max(0.0f,notes.navigation.plan.height-notes.area.height)));
    text::ParagraphRun rendered=scene.atlas.prepare_paragraph(value,NOTES_SIZE,width,{},text::line_options(NOTES_HEIGHT)!)!;
    
    // Focus is candidate state during prepaint; committed focus is otherwise
    // unavailable while this transaction is active.
    bool focused=context.id()!.equals(context.frame.tree.state.focused);
    return {rendered.run,focused};
}
fn void? notes_paint(NotesPaint* paint,NotesLayout* layout,NotesPrepaint* prepared,el::CustomContext context)
{
    NotesController* notes=paint.session.notes;ui::Scene* scene=context.frame.tree.state.staging;
    ui::Rect area=notes.area;float x=area.x-notes.scroll_x;float y=area.y-notes.scroll;
    scene.@clip(area)
    {
        if(prepared.focused && paint.selected.anchor!=paint.selected.caret)
        {
            uint start=math::min(paint.selected.anchor,paint.selected.caret);uint end=math::max(paint.selected.anchor,paint.selected.caret);
            text::Regions regions=notes.navigation.selection_regions(notes.visual_offset(start),notes.visual_offset(end,true))!;
            foreach(region:regions.storage[:regions.count])scene.quad({x+region.x,y+region.y,region.width,region.height},ui::rgb(0x355a88))!;
        }
        scene.shaped_run(prepared.run,x,y,paint.ink)!;
        if(prepared.focused && paint.composing)
        {
            text::Regions regions=notes.navigation.selection_regions(notes.visual_offset(paint.marked.start),notes.visual_offset(paint.marked.end,true))!;
            foreach(region:regions.storage[:regions.count])scene.quad({x+region.x,y+region.y+region.height-1,region.width,1},paint.ink)!;
        }
        if(prepared.focused)
        {text::Caret caret=notes.navigation.caret({notes.visual_offset(paint.selected.caret),notes.affinity})!;scene.quad({x+caret.x,y+caret.y,1,caret.height},paint.ink)!;}
    }!;
}
fn void? notes_field(el::Frame frame,el::Node parent,Model value,Palette palette) @noinline
{
    label(frame,parent,(el::Key)65,"SESSION NOTES / Enter for a new line",12,palette.muted,22)!;
    NotesPaint paint={.session=value.session,.displayed=value.notes,.selected=value.notes.selection()!, .ink=palette.text};
    NotesController* notes=value.session.notes;
    if(notes.composition.active)
    {
        text::composition::Preview preview=notes.composition.preview(&value.notes)!;
        paint.displayed=edit::multiline_buffer(preview.value()!)!;paint.selected=preview.selected;paint.marked=preview.marked;paint.composing=true;
    }
    // Semantic text is committed model state. Composition previews remain in
    // the visual/provider route until committed through the same notes history.
    ui::accessibility::Semantics semantics;semantics.editor_text(value.notes.value()!,value.notes.selection()!)!;
    el::Element field=el::box((el::Key)66,156).bg(palette.panel).border(1,palette.line).rounded(palette.radius/2).focus_ring(palette.accent).on_click(NOTES).clip()
        .semantics(&semantics).role(accessibility::Role.MULTILINE_TEXT_INPUT).aria_label("Session notes").accessibility_id("waypoint-notes");
    field=field.a11y_handlers(value.session.notes_semantic_edits[..])!;
    field=field.handle_input(value.session.notes_input)!;
    (void)ui::custom::add{NotesPaint,NotesLayout,NotesPrepaint}(frame,parent,field,paint,{&notes_request,&notes_prepaint,&notes_paint,null})!;
    label(frame,parent,(el::Key)67,value.session.clipboard_note.len?value.session.clipboard_note:"Session only / 2048 bytes and 12 rows at minimum width / Ctrl+Z to undo",12,palette.muted,22)!;
}
fn void? notes_semantic_edit(ui::accessibility::capture::View{Model,Session*} capture,ModelContext model,ui::accessibility::Control control,ui::accessibility::Event event)
{
    Session* session=capture.read()!;NotesController* notes=session.notes;Model value=model.read()!;
    control.validate_editor(value.notes.value()!)!;
    edit::History* history=mem::new(edit::History);defer mem::free(history);*history=notes.history;
    edit::Change change;
    if(event.request.action==accessibility::Action.SET_TEXT_SELECTION)
    {edit::Selection selection=control.selection(value.notes.value()!)!;change=history.select(&value.notes,selection.anchor,selection.caret)!;}
    else
    {
        String inserted=(String)event.request.data.value[:event.request.data.length];
        if(!unicode::multiline(inserted))return;
        edit::Range range=event.request.action==accessibility::Action.SET_VALUE?(edit::Range){0,value.notes.length}:value.notes.range()!;
        if(inserted.len>(sz)(edit::LIMIT-value.notes.length+range.end-range.start))return;
        change=event.request.action==accessibility::Action.SET_VALUE?history.set_value(&value.notes,inserted)!:history.replace(&value.notes,inserted)!;
        if(!notes_admitted(session,value.notes.value()!)!)return;
    }
    // Rejected values preserve composition, selection and history together.
    // Accepted actions use the keyboard/provider history and next shaped frame.
    notes.history=*history;bool composition=notes.cancel_composition();notes.drag=false;notes.affinity=text::CaretAffinity.UPSTREAM;
    session.clipboard_note="";
    if(change.changed())model.set(value)!;
    if(change.changed()||composition)session.app.invalidate()!;
}
fn ui::Rect? NotesController.caret_bounds(&self,uint offset)
{text::Caret caret=self.navigation.caret({self.visual_offset(offset),self.affinity})!;return ((ui::Rect){self.area.x+caret.x-self.scroll_x,self.area.y+caret.y-self.scroll,1,caret.height}).intersection(self.area);}
fn ui::Rect[]? NotesController.range_rectangles(&self,uint start,uint end,ui::Rect[] output)
{
    if(start==end){output[0]=self.caret_bounds(start)!;return output[:1];}
    text::Regions regions=self.navigation.selection_regions(self.visual_offset(start),self.visual_offset(end,true))!;
    if(regions.count>output.len)return ih::OUTPUT_FULL~;
    uint count;
    foreach(region:regions.storage[:regions.count])
    {ui::Rect clipped=((ui::Rect){self.area.x+region.x-self.scroll_x,self.area.y+region.y-self.scroll,region.width,region.height}).intersection(self.area)!;if(clipped.width&&clipped.height)output[count++]=clipped;}
    return output[:count];
}
fn void? notes_input_request(ui::input_handler::capture::View{Model,Session*} capture,ModelContext model,ih::Control control,ih::Request request)
{
    Session* session=capture.read()!;session.input_requests++;NotesController* notes=session.notes;Model value=model.read()!;
    String displayed=value.notes.value()!;edit::Selection selected=value.notes.selection()!;text::composition::Preview preview;
    if(notes.composition.active){preview=notes.composition.preview(&value.notes)!;displayed=preview.value()!;selected=preview.selected;}
    uint low=math::min(selected.anchor,selected.caret);uint high=math::max(selected.anchor,selected.caret);
    switch(request.kind)
    {
        case ih::Kind.ACCEPTS_INPUT:control.accept(value.screen==Screen.OVERVIEW)!;
        case ih::Kind.SELECTED_RANGE:control.selected({unicode::utf16_offset(displayed,low)!,unicode::utf16_offset(displayed,high)!},selected.anchor>selected.caret)!;
        case ih::Kind.MARKED_RANGE:if(notes.composition.active)control.range({unicode::utf16_offset(displayed,preview.marked.start)!,unicode::utf16_offset(displayed,preview.marked.end)!})!;
        case ih::Kind.TEXT_FOR_RANGE:
            if(!request.range.present)return;
            uint start=unicode::utf8_offset(displayed,request.range.value.start)!;uint end=unicode::utf8_offset(displayed,request.range.value.end)!;
            control.text(displayed[start:end-start],request.range.value)!;
        case ih::Kind.BOUNDS_FOR_RANGE:
            if(!request.range.present)return;
            uint start=unicode::utf8_offset(displayed,request.range.value.start)!;uint end=unicode::utf8_offset(displayed,request.range.value.end)!;
            ui::Rect[64] storage;ui::Rect[] regions=notes.range_rectangles(start,end,storage[..])!;
            if(!regions.len)return;
            ui::Rect bounds=regions[0];foreach(region:regions[1:regions.len-1]){float right=math::max(bounds.x+bounds.width,region.x+region.width);float bottom=math::max(bounds.y+bounds.height,region.y+region.height);bounds.x=math::min(bounds.x,region.x);bounds.y=math::min(bounds.y,region.y);bounds.width=right-bounds.x;bounds.height=bottom-bounds.y;}
            control.bounds(bounds)!;
        case ih::Kind.SELECTION_BOUNDS:ui::Rect[64] storage;control.rectangles(notes.range_rectangles(low,high,storage[..])!)!;
        case ih::Kind.INDEX_FOR_POINT:
            text::ParagraphPosition hit=notes.navigation.hit_text(request.x-notes.area.x+notes.scroll_x,request.y-notes.area.y+notes.scroll)!;control.index(unicode::utf16_offset(displayed,hit.offset)!)!;
        case ih::Kind.BEGIN_COMPOSITION:(void)notes.cancel_composition();notes.drag=false;notes.composition.begin(&value.notes)!;control.accept()!;
        case ih::Kind.UNMARK:(void)notes.cancel_composition();control.accept()!;
        case ih::Kind.REPLACE_TEXT:
        case ih::Kind.REPLACE_AND_MARK:
            if(!unicode::multiline(request.text)){control.accept(false)!;return;}
            if(request.kind==ih::Kind.REPLACE_AND_MARK && !unicode::single_line(request.text)){control.accept(false)!;return;}
            edit::History* history=mem::new(edit::History);defer mem::free(history);*history=notes.history;
            bool selection_changed;
            if(request.range.present)
            {
                if(notes.composition.active)return ih::INVALID_REQUEST~;
                uint start=unicode::utf8_offset(displayed,request.range.value.start)!;uint end=unicode::utf8_offset(displayed,request.range.value.end)!;
                selection_changed=history.select(&value.notes,start,end)!.changed();
            }
            edit::Range insertion=value.notes.range()!;
            if((uint)request.text.len>(uint)edit::LIMIT-(value.notes.length-(insertion.end-insertion.start)))
            {session.clipboard_note="Notes are full. Shorten a line or remove a row.";session.app.invalidate()!;control.accept(false)!;return;}
            if(request.kind==ih::Kind.REPLACE_AND_MARK)
            {
                text::composition::Session updated=notes.composition;if(!updated.active)updated.begin(&value.notes)!;
                uint anchor=request.selection.present?unicode::utf8_offset(request.text,request.selection.value.start)!:(uint)request.text.len;
                uint caret=request.selection.present?unicode::utf8_offset(request.text,request.selection.value.end)!:anchor;
                updated.update(&value.notes,request.text,anchor,caret)!;
                text::composition::Preview candidate=updated.preview(&value.notes)!;
                if(!notes_admitted(session,candidate.value()!)!){session.clipboard_note="Notes are full. Shorten a line or remove a row.";session.app.invalidate()!;control.accept(false)!;return;}
                notes.composition=updated;notes.history=*history;
                if(selection_changed)model.set(value)!;
            }
            else
            {
                text::composition::Session updated=notes.composition;
                edit::Change changed=updated.active?updated.commit(&value.notes,history,request.text)!:history.replace(&value.notes,request.text)!;
                if(!notes_admitted(session,value.notes.value()!)!){session.clipboard_note="Notes are full. Shorten a line or remove a row.";session.app.invalidate()!;control.accept(false)!;return;}
                notes.history=*history;notes.composition=updated;
                if(changed.changed()||selection_changed)model.set(value)!;
            }
            session.clipboard_note="";
            notes.affinity=text::CaretAffinity.UPSTREAM;notes.preserve_x=false;control.accept()!;
    }
}
fn edit::Change? NotesController.pointer(&self,Session* session,input::Event event,edit::Buffer* buffer)
{
    if(!session.tree.focused()!.equals(session.notes_element()!)){self.drag=false;(void)self.cancel_composition();return {};}
    if(event.kind==input::Kind.FOCUS_OUT||event.kind==input::Kind.CANCEL||event.kind==input::Kind.RESIZE){self.drag=false;(void)self.cancel_composition();return {};}
    bool press=event.kind==input::Kind.PRESS && event.primary();
    bool release=event.kind==input::Kind.RELEASE && event.primary();
    if(!press && !((event.kind==input::Kind.MOVE||release)&&self.drag))return {};
    text::ParagraphPosition hit=self.navigation.hit_text(event.x-self.area.x+self.scroll_x,event.y-self.area.y+self.scroll)!;
    uint position=hit.offset;
    if(self.composition.active)
    {
        text::composition::Preview preview=self.composition.preview(buffer)!;edit::Range range=buffer.range()!;
        if(position>preview.marked.start)position=position>=preview.marked.end?range.end+position-preview.marked.end:range.start;
        (void)self.cancel_composition();session.app.invalidate()!;
    }
    position=buffer.snap(position,false)!;
    if(press){self.anchor=(event.modifiers&input::SHIFT)?buffer.selection()!.anchor:position;self.drag=true;}
    if(release)self.drag=false;self.affinity=hit.affinity;self.preserve_x=false;
    return self.history.select(buffer,self.anchor,position);
}
fn edit::DispatchOutcome? NotesController.key_unchecked(&self,Session* session,input::Event event,edit::Buffer* buffer)
{
    if(event.kind!=input::Kind.KEY_DOWN || event.key_text.mode==input::KeyTextMode.PREFER_CHARACTER ||
        (event.key_text.mode==input::KeyTextMode.REPLAY && event.key_text.length))return {};
    if(event.modifiers&(input::ALT|input::SUPER|input::FUNCTION))return {};
    if(self.composition.active)
    {if(event.key==input::Key.ESCAPE || event.key==input::Key.TAB){(void)self.cancel_composition();session.app.invalidate()!;return {.handled=event.key==input::Key.ESCAPE};}return {};}
    self.drag=false;bool extend=(bool)(event.modifiers&input::SHIFT);
    if((event.modifiers&input::CONTROL)&&(event.key==input::Key.C||event.key==input::Key.X||event.key==input::Key.V))
    {
        edit::Change? result=self.history.clipboard(buffer,event.key,session.clipboard_service);
        if(catch error=result)
        {
            if(error==clipboard::UNAVAILABLE||error==clipboard::PLATFORM_FAILED){session.clipboard_note="Clipboard unavailable. Try again.";}
            else if(error==edit::CAPACITY||error==clipboard::CAPACITY){session.clipboard_note="Clipboard text is too long for notes.";}
            else if(error==edit::INVALID_TEXT||error==clipboard::INVALID_TEXT){session.clipboard_note="Clipboard contains unsupported text.";}
            else {return error~;}
            return {.handled=true};
        }
        session.clipboard_note="";self.preserve_x=false;self.affinity=text::CaretAffinity.UPSTREAM;return {result,true};
    }
    edit::Selection selected=buffer.selection()!;
    if(!(event.modifiers&input::CONTROL)&&(event.key==input::Key.UP||event.key==input::Key.DOWN||event.key==input::Key.HOME||event.key==input::Key.END||event.key==input::Key.LEFT||event.key==input::Key.RIGHT))
    {
        text::ParagraphPosition position={selected.caret,self.affinity};
        if(event.key==input::Key.UP||event.key==input::Key.DOWN)
        {text::ParagraphMove moved=self.navigation.vertical(position,event.key==input::Key.DOWN,self.preferred_x,self.preserve_x)!;position=moved.position;self.preferred_x=moved.preferred_x;self.preserve_x=true;}
        else
        {
            self.preserve_x=false;
            if(event.key==input::Key.HOME||event.key==input::Key.END){position=self.navigation.row_edge(position,event.key==input::Key.END)!;}
            else if(!extend&&selected.anchor!=selected.caret)
            {
                text::Caret anchor=self.navigation.caret({selected.anchor,text::CaretAffinity.UPSTREAM})!;text::Caret caret=self.navigation.caret(position)!;
                bool before=anchor.y<caret.y||(anchor.y==caret.y&&anchor.x<caret.x);
                if((event.key==input::Key.RIGHT)==before){position={selected.caret,self.affinity};}else {position={selected.anchor,text::CaretAffinity.UPSTREAM};}
            }
            else {position=self.navigation.horizontal(position,event.key==input::Key.RIGHT)!;}
        }
        self.affinity=position.affinity;return {self.history.select(buffer,extend?selected.anchor:position.offset,position.offset)!,true};
    }
    edit::DispatchOutcome changed=self.history.dispatch_outcome(buffer,event,true)!;
    if(changed.handled){self.preserve_x=false;self.affinity=text::CaretAffinity.UPSTREAM;session.clipboard_note="";}
    return changed;
}
fn edit::DispatchOutcome? NotesController.key(&self,Session* session,input::Event event,edit::Buffer* buffer)
{
    if(event.kind!=input::Kind.KEY_DOWN)return {};
    edit::Buffer before=*buffer;edit::History* prior=mem::new(edit::History);defer mem::free(prior);*prior=self.history;
    edit::DispatchOutcome changed=self.key_unchecked(session,event,buffer)!;
    if(changed.change.text_changed && !notes_admitted(session,buffer.value()!)!)
    {*buffer=before;self.history=*prior;session.clipboard_note="Notes are full. Shorten a line or remove a row.";return {.handled=true};}
    return changed;
}
// Isolate allocator measurements from production rendering/native allocations.
// The old prepaint behavior called the uncached core API on every invocation.
fn void? notes_navigation_check(Session* probe) @noinline
{
    NotesController* notes=probe.notes;text::Atlas* atlas=&probe.tree.state.scene.atlas;
    String sample="a\n\U0001f600b";uint iterations=32;
    allocators::TrackingAllocator before;before.init(mem);defer before.free();
    mem::@scoped(&before)
    {
        for(uint i=0;i<iterations;i++)atlas.paragraph_navigation_into(sample,NOTES_SIZE,620,&notes.navigation,{},text::line_options(NOTES_HEIGHT)!)!;
    };
    notes.navigation_valid=false;uint builds=notes.navigation_builds;uint hits=notes.navigation_hits;
    allocators::TrackingAllocator after;after.init(mem);defer after.free();
    mem::@scoped(&after)
    {
        for(uint i=0;i<iterations;i++)notes.prepare_navigation(atlas,sample,620)!;
    };
    io::printfn("Notes navigation probe: %d identical calls; uncached allocations=%d/%d bytes, cached=%d/%d bytes; successful core publications=%d->1, fixed snapshot bytes/publication=%d (source copy).",iterations,before.total_allocation_count(),before.total_allocated(),after.total_allocation_count(),after.total_allocated(),iterations,text::ParagraphNavigation::size);
    ensure(notes.navigation_builds==builds+1 && notes.navigation_hits==hits+iterations-1 && after.total_allocation_count()>0 && before.total_allocation_count()==iterations*after.total_allocation_count() && before.total_allocated()==iterations*after.total_allocated() && !before.has_leaks() && !after.has_leaks(),"Unchanged notes build once: 31 exact hits remove 31 of 32 navigation constructions and their C3 heap allocations");
    builds=notes.navigation_builds;
    notes.prepare_navigation(atlas,"a\n\U0001f600c",620)!;
    ensure(notes.navigation_builds==builds+1,"Exact displayed UTF8 edit invalidates notes navigation");
    notes.prepare_navigation(atlas,"a\n\U0001f600c",384)!;
    ensure(notes.navigation_builds==builds+2,"Logical wrap width invalidates notes navigation");
    notes.prepare_navigation(atlas,"a\n\U0001f600c",384,16)!;
    notes.prepare_navigation(atlas,"a\n\U0001f600c",384,16,24)!;
    notes.prepare_navigation(atlas,"a\n\U0001f600c",384,16,24,700)!;
    ensure(notes.navigation_builds==builds+5,"Font size, line height and selected face weight each invalidate notes navigation");
    if(catch error=notes.prepare_navigation(atlas,sample,-1)){ensure(error==text::INVALID_TEXT && !notes.navigation_valid,"Failed navigation construction cannot publish an exact cache hit");}else {ensure(false,"Negative navigation width must fail");}
    notes.prepare_navigation(atlas,sample,620)!;
    ensure(notes.navigation_builds==builds+6 && notes.navigation.length==sample.len,"Valid retry rebuilds exact UTF8/affinity geometry after failed navigation");
    // @frame aborts automatically when no commit occurs. Candidate geometry is
    // reusable by its exact key, but cannot match another displayed paragraph.
    probe.tree.@frame({0,0,440,520},el::box((el::Key)1,520).column(0,0);el::Frame frame)
    {
        NotesPaint paint={.session=probe,.displayed=edit::multiline_buffer("candidate")!, .ink=ui::rgb(0xffffff)};
        (void)ui::custom::add{NotesPaint,NotesLayout,NotesPrepaint}(frame,frame.root()!,el::box((el::Key)66,156),paint,{&notes_request,&notes_prepaint,&notes_paint,null})!;
        frame.layout()!;frame.prepaint()!;
    }!;
    builds=notes.navigation_builds;
    ensure((String)notes.navigation_text[:notes.navigation_length]=="candidate","Aborted frame actually constructed candidate paragraph geometry");
    (void)probe.refresh(true)!;
    ensure(notes.navigation_builds==builds+1 && (String)notes.navigation_text[:notes.navigation_length]==probe.model.read(&probe.app)!.notes.value()!,"Retry after aborted frame rebuilds committed text instead of reusing candidate geometry");
    builds=notes.navigation_builds;hits=notes.navigation_hits;
    for(uint i=0;i<4;i++)(void)probe.refresh(true)!;
    ensure(notes.navigation_builds==builds && notes.navigation_hits>=hits+4,"Repeated real production prepaints reuse the same navigation without constructing or copying snapshots");
}
// Use the production tree and physical input route at the native minimum width.
// A tall injected client keeps this check about the editor's horizontal viewport;
// main-pane vertical scrolling is a separate workbench behavior.
fn void? notes_scroll_check(Session* probe) @noinline
{
    Model value=probe.model.read(&probe.app)!;
    value.notes=edit::multiline_buffer("mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm")!;
    probe.notes.history.clear();probe.publish(value)!;bool consumed;
    foreach(float scale:{2.0f,3.0f})
    {
        probe.monitor_scale(scale,{440,(uint)(1000*scale)})!;(void)probe.refresh()!;
        (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.HOME,.modifiers=input::CONTROL},&consumed)!;
        (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.END},&consumed)!;
        NotesController* notes=probe.notes;uint offset=probe.model.read(&probe.app)!.notes.selection()!.caret;
        ensure(notes.area.width<NOTES_WRAP_MIN && notes.navigation_width==NOTES_WRAP_MIN && notes.scroll_x>0,"440-device-pixel clients retain a 384-logical-pixel wrap column and pan to the row-end caret at 2x/3x");
        ui::Rect caret=notes.caret_bounds(offset)!;
        ensure(caret.width==1 && caret.x>=notes.area.x && caret.x+caret.width<=notes.area.x+notes.area.width+0.01f,"Panned notes caret remains inside the narrow editor viewport");
        ih::Reply bounds;(void)probe.tree.input_request({.kind=ih::Kind.BOUNDS_FOR_RANGE,.range={{offset,offset},true}},&bounds)!;
        ih::Reply point;(void)probe.tree.input_request({.kind=ih::Kind.INDEX_FOR_POINT,.x=caret.x,.y=caret.y+caret.height/2},&point)!;
        input::TextInput transport=probe.tree.text_input()!;
        ensure(bounds.present && point.index==offset && math::abs(bounds.bounds.x-caret.x)<0.01f && math::abs(transport.x-caret.x*scale)<0.1f && math::abs(transport.y-caret.y*scale)<0.1f,"Panned range/index queries and physical text-input candidate bounds share the painted caret origin");
        bool painted;
        foreach(quad:probe.tree.quads()!)
            if(math::abs(quad.x-caret.x*scale)<0.1f && math::abs(quad.y-caret.y*scale)<0.1f && math::abs(quad.width-scale)<0.1f && math::abs(quad.height-caret.height*scale)<0.1f)painted=true;
        ensure(painted,"Production notes caret paint agrees with panned provider bounds in physical pixels");
        (void)probe.handle({.kind=input::Kind.PRESS,.button=input::MouseButton.LEFT,.x=caret.x*scale,.y=(caret.y+caret.height/2)*scale},&consumed)!;
        (void)probe.handle({.kind=input::Kind.RELEASE,.button=input::MouseButton.LEFT,.x=caret.x*scale,.y=(caret.y+caret.height/2)*scale},&consumed)!;
        ensure(probe.model.read(&probe.app)!.notes.selection()!.caret==offset,"Physical pointer hit testing includes the same horizontal pan as painted notes at 2x/3x");
        (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.HOME,.modifiers=input::CONTROL},&consumed)!;
        ensure(notes.scroll_x==0,"Returning to the first notes caret clears horizontal pan");
    }
    char[416] wide;foreach(&byte:wide)*byte='m';
    ensure(probe.tree.state.scene.atlas.measure_paragraph((String)wide[..],NOTES_SIZE,620,{},text::line_options(NOTES_HEIGHT)!)!.plan.count<=12 && !notes_admitted(probe,(String)wide[..])!,"Admission checks twelve rows at the 384-logical-pixel minimum even when a 620-pixel column would fit");
    probe.monitor_scale(1,{1160,780})!;(void)probe.refresh()!;
}
fn accessibility::NodeId? notes_semantic_snapshot(Session* probe,accessibility::Snapshot* snapshot)
{
    probe.window.copy_accessibility_snapshot(snapshot)!;
    foreach(node:snapshot.data.nodes[:snapshot.data.count])
        if(snapshot.has_string(node.id,accessibility::StringProperty.AUTHOR_ID)! && snapshot.string(node.id,accessibility::StringProperty.AUTHOR_ID)! == "waypoint-notes")return node.id;
    return accessibility::ROOT;
}
// Injected copied snapshots/actions verify application wiring. No real AT or
// native text-pattern qualification is implied by this production-tree check.
fn void? notes_semantic_workbench_check() @noinline
{
    Session* probe=mem::new(Session);defer mem::free(probe);probe.init(true)!;defer probe.dispose();
    (void)probe.refresh()!;probe.tree.focus(probe.notes_element()!)!;(void)probe.refresh()!;
    probe.window.enable_accessibility("Waypoint notes test")!;(void)probe.window.request_accessibility(true)!;(void)probe.refresh()!;
    accessibility::Snapshot* snapshot=mem::new(accessibility::Snapshot);defer mem::free(snapshot);
    accessibility::NodeId editor=notes_semantic_snapshot(probe,snapshot)!;accessibility::Node node;snapshot.copy_node(editor,&node)!;
    uint actions=(1U<<(uint)accessibility::Action.SET_VALUE)|(1U<<(uint)accessibility::Action.SET_TEXT_SELECTION)|(1U<<(uint)accessibility::Action.REPLACE_SELECTED_TEXT);
    ensure(editor!=accessibility::ROOT && node.role==accessibility::Role.MULTILINE_TEXT_INPUT && node.has_selection && (node.actions&actions)==actions && snapshot.string(editor,accessibility::StringProperty.LABEL)! == "Session notes","Production custom notes exposes an explicit multiline name, text selection and supported app-owned actions");
    accessibility::ActionRequest request={snapshot.stamp(editor)!,accessibility::Action.SET_VALUE,accessibility::value_data("a\n\U0001f600b")!};
    ensure(probe.accessibility_request(probe.window,request)! && probe.model.read(&probe.app)!.notes.value()! == "a\n\U0001f600b","Notes semantic SetValue admits LF and supplementary text through app history");
    uint history_count=probe.notes.history.count;
    ensure(!probe.accessibility_request(probe.window,request)! && probe.notes.history.count==history_count,"Expired semantic notes publication cannot add a duplicate history record");
    editor=notes_semantic_snapshot(probe,snapshot)!;snapshot.copy_node(editor,&node)!;
    ensure(snapshot.string(editor,accessibility::StringProperty.VALUE)! == "a\n\U0001f600b" && node.selection.anchor.character==4 && node.selection.focus.character==4 && snapshot.string(node.selection.focus.node,accessibility::StringProperty.VALUE)! == "a\n\U0001f600b","Committed notes snapshot projects real grapheme text-run positions across LF and a surrogate pair");
    request={snapshot.stamp(editor)!,accessibility::Action.SET_TEXT_SELECTION,{.kind=accessibility::DataKind.TEXT_SELECTION,.selection={{node.selection.anchor.node,4},{node.selection.focus.node,2}}}};
    ensure(probe.accessibility_request(probe.window,request)! && probe.model.read(&probe.app)!.notes.selection()!.anchor==7 && probe.model.read(&probe.app)!.notes.selection()!.caret==2,"Notes semantic reverse selection maps copied grapheme positions to actual UTF8 offsets");
    ih::Reply selected;(void)probe.tree.input_request({.kind=ih::Kind.SELECTED_RANGE},&selected)!;
    ensure(selected.selection.range.start==2 && selected.selection.range.end==5 && selected.selection.reversed,"Semantic selection and generic UTF16 provider share the same reverse notes range");
    ih::Reply bounds,point;(void)probe.tree.input_request({.kind=ih::Kind.BOUNDS_FOR_RANGE,.range={{2,2},true}},&bounds)!;
    (void)probe.tree.input_request({.kind=ih::Kind.INDEX_FOR_POINT,.x=bounds.bounds.x,.y=bounds.bounds.y+bounds.bounds.height/2},&point)!;
    ensure(bounds.present && point.index==2,"Semantic selection rebuilds the same shaped notes geometry used by provider caret queries");
    editor=notes_semantic_snapshot(probe,snapshot)!;
    request={snapshot.stamp(editor)!,accessibility::Action.REPLACE_SELECTED_TEXT,accessibility::value_data("Z\n")!};
    ensure(probe.accessibility_request(probe.window,request)! && probe.model.read(&probe.app)!.notes.value()! == "a\nZ\n","Semantic replacement uses the selected multiline notes range");
    bool consumed;(void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.Z,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.notes.value()! == "a\n\U0001f600b" && probe.model.read(&probe.app)!.notes.selection()!.anchor==7 && probe.model.read(&probe.app)!.notes.selection()!.caret==2,"Keyboard undo restores semantic replacement and its original reverse selection");
    ih::Reply reply;(void)probe.tree.input_request({.kind=ih::Kind.BEGIN_COMPOSITION},&reply)!;
    (void)probe.tree.input_request({.kind=ih::Kind.REPLACE_AND_MARK,.text="\u00e9",.selection={{1,1},true}},&reply)!;(void)probe.refresh()!;
    editor=notes_semantic_snapshot(probe,snapshot)!;snapshot.copy_node(editor,&node)!;
    ensure(probe.notes.composition.active && snapshot.string(editor,accessibility::StringProperty.VALUE)! == "a\n\U0001f600b" && node.selection.anchor.character==4 && node.selection.focus.character==2,"Notes semantic state remains committed while generic preedit is provisional");
    edit::Buffer prior=probe.model.read(&probe.app)!.notes;history_count=probe.notes.history.count;uint cursor=probe.notes.history.cursor;
    request={snapshot.stamp(editor)!,accessibility::Action.SET_VALUE,accessibility::value_data("1\n2\n3\n4\n5\n6\n7\n8\n9\n0\na\nb\nc")!};
    ensure(probe.accessibility_request(probe.window,request)! && probe.notes.composition.active && probe.notes.history.count==history_count && probe.notes.history.cursor==cursor && probe.model.read(&probe.app)!.notes.revision==prior.revision && probe.model.read(&probe.app)!.notes.selection()!.anchor==7,"Semantic notes row-cap rejection preserves active composition, model selection and history");
    editor=notes_semantic_snapshot(probe,snapshot)!;
    request={snapshot.stamp(editor)!,accessibility::Action.SET_VALUE,accessibility::value_data("semantic\nvalue")!};
    ensure(probe.accessibility_request(probe.window,request)! && !probe.notes.composition.active && probe.model.read(&probe.app)!.notes.value()! == "semantic\nvalue","Accepted semantic notes mutation cancels preedit after admission and updates the shared model");
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.Z,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.notes.value()! == "a\n\U0001f600b" && probe.model.read(&probe.app)!.search.value()! == "","Semantic SetValue and keyboard undo retain notes history independently of Library search");
    io::printn("Workbench notes semantics passed: injected multiline role/name/value/selection/actions, shared history/UTF16 geometry, preedit policy and atomic admission; real assistive technology remains unqualified.");
}
fn void? notes_workbench_check()
{
    Session* probe=mem::new(Session);defer mem::free(probe);probe.init(true)!;defer probe.dispose();
    Model value=probe.model.read(&probe.app)!;value.notes=edit::multiline_buffer()!;probe.publish(value)!;(void)probe.refresh()!;
    probe.tree.focus(probe.notes_element()!)!;(void)probe.refresh()!;notes_navigation_check(probe)!;bool consumed;
    (void)probe.handle({.kind=input::Kind.TEXT,.scalar=(input::Scalar)'a'},&consumed)!;
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.ENTER},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.notes.value()! == "a\n","Notes Enter inserts an app-owned line break through the production key route");
    (void)probe.handle({.kind=input::Kind.TEXT,.scalar=(input::Scalar)0x1f600},&consumed)!;
    (void)probe.handle({.kind=input::Kind.TEXT,.scalar=(input::Scalar)'b'},&consumed)!;
    ensure(probe.model.read(&probe.app)!.notes.value()! == "a\n\U0001f600b" && probe.model.read(&probe.app)!.search.value()! == "","Multiline provider edits preserve independent search state");
    ih::Reply selected;ensure(probe.tree.input_request({.kind=ih::Kind.SELECTED_RANGE},&selected)! && selected.selection.range.end==5,"Notes reports UTF16 selection after LF and a surrogate pair");
    char[32] bytes;ih::Reply text_reply={.output=bytes[..]};
    ensure(probe.tree.input_request({.kind=ih::Kind.TEXT_FOR_RANGE,.range={{2,4},true}},&text_reply)! && (String)bytes[:text_reply.written]=="\U0001f600","Notes UTF16 range reads preserve supplementary text");
    ih::Reply caret;ensure(probe.tree.input_request({.kind=ih::Kind.BOUNDS_FOR_RANGE,.range={{5,5},true}},&caret)! && caret.present,"Notes caret query uses the painted paragraph snapshot");
    ih::Reply point;ensure(probe.tree.input_request({.kind=ih::Kind.INDEX_FOR_POINT,.x=caret.bounds.x,.y=caret.bounds.y+caret.bounds.height/2},&point)! && point.index==5,"Notes point/index and painted caret agree");
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.HOME},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.notes.selection()!.caret==2,"Notes Home resolves the displayed paragraph row");
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.UP},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.notes.selection()!.caret==0,"Notes Up moves between shaped physical rows");
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.DOWN,.modifiers=input::SHIFT},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.notes.selection()!.anchor==0 && probe.model.read(&probe.app)!.notes.selection()!.caret==2,"Notes Shift Down extends selection with preferred X");
    ih::Reply regions;ensure(probe.tree.input_request({.kind=ih::Kind.SELECTION_BOUNDS},&regions)! && regions.count>0,"Notes selection query shares painted shaped fragments");
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.END,.modifiers=input::CONTROL},&consumed)!;
    ih::Reply reply;ensure(probe.tree.input_request({.kind=ih::Kind.BEGIN_COMPOSITION},&reply)! && reply.accepted,"Notes generic composition begins on multiline buffer");
    (void)probe.tree.input_request({.kind=ih::Kind.REPLACE_AND_MARK,.text="\u00e9",.selection={{1,1},true}},&reply)!;(void)probe.refresh()!;
    ensure(probe.notes.composition.active && probe.model.read(&probe.app)!.notes.value()! == "a\n\U0001f600b","Notes preedit leaves committed multiline value unchanged");
    ih::Reply marked;(void)probe.tree.input_request({.kind=ih::Kind.MARKED_RANGE},&marked)!;
    ensure(marked.present && marked.range.start==5 && marked.range.end==6,"Notes marked range uses displayed UTF16 offsets");
    (void)probe.tree.input_request({.kind=ih::Kind.REPLACE_TEXT,.text="\u00e9"},&reply)!;(void)probe.refresh()!;
    ensure(!probe.notes.composition.active && probe.model.read(&probe.app)!.notes.value()! == "a\n\U0001f600b\u00e9","Notes generic IME commit shares the app-owned history");
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.Z,.modifiers=input::CONTROL},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.notes.value()! == "a\n\U0001f600b","Notes undo restores a multiline composition transaction");
    foreach(float scale:{1.0f,1.5f,2.0f})
    {
        probe.monitor_scale(scale,{(uint)(1160*scale),(uint)(780*scale)})!;(void)probe.refresh()!;
        ih::Reply bounds;(void)probe.tree.input_request({.kind=ih::Kind.BOUNDS_FOR_RANGE,.range={{5,5},true}},&bounds)!;
        input::TextInput transport=probe.tree.text_input()!;
        ensure(transport.target.slot==probe.notes_element()!.slot && transport.height>0 && math::abs(transport.x-bounds.bounds.x*scale)<0.1f,"Notes candidate geometry and physical transport agree across injected DPI");
    }
    uint history_count=probe.notes.history.count;edit::Buffer prior=probe.model.read(&probe.app)!.notes;
    char[64] breaks;foreach(&byte:breaks)*byte='\n';
    (void)probe.tree.input_request({.kind=ih::Kind.REPLACE_TEXT,.text=(String)breaks[..],.range={{0,5},true}},&reply)!;
    ensure(!reply.accepted && probe.model.read(&probe.app)!.notes.revision==prior.revision && probe.notes.history.count==history_count,"Notes row-cap rejection preserves model and history before paragraph allocation");
    (void)probe.tree.input_request({.kind=ih::Kind.REPLACE_TEXT,.text="1\n2\n3\n4\n5\n6\n7\n8\n9\n0\na\nb",.range={{0,5},true}},&reply)!;(void)probe.refresh()!;
    ensure(reply.accepted && probe.notes.navigation.plan.count==12,"Notes admits twelve bounded rows with caret scrolling");
    prior=probe.model.read(&probe.app)!.notes;history_count=probe.notes.history.count;
    (void)probe.handle({.kind=input::Kind.KEY_DOWN,.key=input::Key.ENTER},&consumed)!;
    ensure(consumed && probe.model.read(&probe.app)!.notes.revision==prior.revision && probe.notes.history.count==history_count,"Notes Enter beyond the row cap is consumed and rolls history back");
    notes_scroll_check(probe)!;
    io::printn("Workbench notes passed: app-owned multiline Enter/history/selection, shaped row navigation, UTF16 provider/preedit and injected DPI geometry; real OS IME remains unqualified.");
}
