module ui::layout::measured <ContextType>;
import ui::layout @public;
alias ly=module ui::layout;
alias MeasureFn = fn ly::Size?(ContextType* context, ly::LayoutId node, ly::Measurement input);
struct Invocation @private { ContextType* context; MeasureFn measure; }
fn ly::Size? invoke(void* context, ly::LayoutId node, ly::Measurement input) @private
{
    Invocation* invocation=context;
    input.node=node.index;
    return invocation.measure(invocation.context,node,input);
}
fn void? compute(ly::Engine engine, ly::LayoutId root, ly::SpaceSize available, ContextType* context, MeasureFn measure, ly::LayoutOptions options=ly::DEFAULT_OPTIONS)
{
    if (!context || !measure) return ly::INVALID_LAYOUT~;
    Invocation invocation={context,measure};
    ly::compute(engine,root,available,&invocation,&invoke,options)!;
}
