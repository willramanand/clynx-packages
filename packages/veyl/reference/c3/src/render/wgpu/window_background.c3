module gpu;
import platform::window @public,platform::windowing,render::color;
alias BackgroundSet @private=fn windowing::BackgroundStatus?(platform::window::Window window,windowing::BackgroundAppearance appearance);
alias BackgroundQuery @private=fn windowing::BackgroundStatus?(platform::window::Window window);
struct BackgroundApi @private {BackgroundSet set;BackgroundQuery query;}
BackgroundApi background_api @private={&platform::window::set_background_appearance,&platform::window::background_appearance};
fn render::color::Linear? background_clear(State* state) @private
{return state.background.requested.clear_color();}
fn windowing::BackgroundStatus? set_background_appearance(RendererOwner owner,windowing::BackgroundAppearance appearance)
{
    RendererOwner pin=owner.clone()!;defer pin.release()!!;State* state=state_for(pin)!;
    if((uint)appearance>4)return windowing::INVALID_OPTIONS~;
    windowing::BackgroundStatus value=background_api.set(state.window,appearance)!;
    if(!value.valid()||!value.configured||value.requested!=appearance)return windowing::INVALID_STATE~;
    value.surface=state.background.surface;state.background=value;return value;
}
fn windowing::BackgroundStatus? background_appearance(RendererOwner owner)
{
    State* state=state_for(owner)!;windowing::BackgroundStatus value=background_api.query(state.window)!;
    if(!value.valid())return windowing::INVALID_STATE~;value.surface=state.background.surface;return value;
}
