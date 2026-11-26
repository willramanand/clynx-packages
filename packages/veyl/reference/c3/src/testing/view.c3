module testing::view <Type>;
import testing @public,ui,ui::view @public,ui::views,ui::windows @public,ui::window @public,ui::elements @public,gpui::entity @public,input,text::unicode,gpui;
alias view=module ui::view;
alias entity=module gpui::entity;
alias el=module ui::elements;
alias Handler=fn void?(entity::Context{Type} model,el::Tree* tree,input::Event event,ui::Action action);
fn testing::Visual? open_clone(testing::Context* context,view::View{Type} source,ui::Rect bounds={0,0,640,480})
{
    testing::State* state=testing::context_state(context)!;
    ui::views::AnyView root=view::erase_clone{Type}(&state.views,source)!;defer root.dispose();
    return context.open(&root,bounds);
}
fn ui::window::WindowHandle{Type}? typed(testing::Visual visual)
{(void)testing::visual_state(visual)!;return ui::window::downcast{Type}(visual.window);}
fn ui::Action? dispatch(testing::Visual visual,input::Event event,Handler handler)
{
    if(!handler)return gpui::INVALID_CALLBACK~;if(!event.valid())return input::INVALID_EVENT~;
    testing::State* state=testing::visual_state(visual)!;
    ui::window::WindowHandle{Type} window=typed(visual)!;
    state.busy=true;defer state.busy=false;
    if(state.events==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    // Generic listeners acquire their own checked target updates. Complete
    // that route before borrowing the root model for the caller's defaults.
    ui::Action action=visual.window.dispatch_event(event)!.action;state.events++;
    window.@update(&state.app;entity::Context{Type} model,ui::windows::Context scope){
        el::Tree* tree=&ui::windows::context_data(scope)!.tree;
        handler(model,tree,event,action)!;scope.refresh()!;
    }!;
    return action;
}
fn ui::Action? simulate(testing::Visual visual,input::Event event,Handler handler)
{ui::Action action=dispatch(visual,event,handler)!;(void)visual.context.run_until_parked()!;return action;}
fn ui::Action? click(testing::Visual visual,float x,float y,Handler handler,input::Modifiers modifiers=(input::Modifiers)0)
{
    (void)simulate(visual,{.kind=input::Kind.PRESS,.x=x,.y=y,.modifiers=modifiers,.button=input::MouseButton.LEFT,.click_count=1},handler)!;
    return simulate(visual,{.kind=input::Kind.RELEASE,.x=x,.y=y,.modifiers=modifiers,.button=input::MouseButton.LEFT,.click_count=1},handler);
}
fn void? type_text(testing::Visual visual,String value,Handler handler)
{
    if(!handler)return gpui::INVALID_CALLBACK~;
    if(value.len>4096 || !unicode::single_line(value))return input::INVALID_EVENT~;
    // Whole UTF8 admission precedes any event. Each accepted scalar then follows
    // the real model/controller route; callback effects are not rolled back.
    usz cursor=0;
    while(cursor<value.len){
        uint first=value[cursor++];uint scalar=first;uint count=0;
        if(first>=0xf0){scalar=first&7;count=3;}
        else if(first>=0xe0){scalar=first&15;count=2;}
        else if(first>=0xc0){scalar=first&31;count=1;}
        for(uint i=0;i<count;i++)scalar=(scalar<<6)|(value[cursor++]&63);
        (void)simulate(visual,{.kind=input::Kind.TEXT,.scalar=(input::Scalar)scalar},handler)!;
    }
}
