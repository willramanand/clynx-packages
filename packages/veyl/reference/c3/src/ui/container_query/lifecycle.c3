// Explicit capture ownership for the source ContainerQuery callback contract.
module ui::container_query <Type>;
import ui::elements @public,ui::layout;
alias el=module ui::elements;
alias RenderFn=fn void?(Type* value,el::ContainerQueryContext context);
struct Box @private { Type value;RenderFn render; }
fn void drop(void* payload) @private
{
    Box* box=payload;
    $if $defined(Type.dispose):box.value.dispose();$endif
    mem::free(box);
}
fn void? request(void* payload,el::CustomContext context,ui::layout::Size* intrinsic) @private {*intrinsic={};}
fn void? phase(void* payload,el::CustomContext context) @private {}
fn void? render(void* payload,el::CustomContext context) @private
{Box* box=payload;box.render(&box.value,{context})!;}
fn bool valid(el::Element description,RenderFn callback) @private =>
    callback && description.is_container && !description.text.len && !description.has_image && !description.shaped && !description.editable && !description.has_tracker;
fn el::Node? adopt(el::Frame frame,el::Node parent,el::Element description,Type* source,RenderFn callback)
{
    el::refuse_in_tooltip(el::require_phase(frame,el::Phase.BUILD)!)!;
    if(!source || !valid(description,callback))return el::CUSTOM_INVALID~;
    Box* box=mem::new(Box);defer catch mem::free(box);
    *box={*source,callback};
    el::Node node=frame.add(parent,description)!;
    el::validate_frame(frame)!!.nodes[node.index].custom={.payload=box,.request=&request,
        .post_layout=&render,.prepaint=&phase,.paint=&phase,.drop=&drop};
    *source={};return node;
}
macro el::Node? add(el::Frame frame,el::Node parent,el::Element description,Type value,RenderFn callback)
{
    $assert !$defined(Type.dispose):"Disposable container query capture requires explicit adopt";
    return adopt(frame,parent,description,&value,callback);
}
