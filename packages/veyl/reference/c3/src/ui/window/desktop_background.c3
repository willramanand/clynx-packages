module gpui::desktop;
import ui::windows @public,platform::windowing;
fn windowing::BackgroundStatus? Host.set_background_appearance(&self,ui::windows::AnyWindowHandle handle,windowing::BackgroundAppearance appearance)
{
    State* state;ui::windows::Record* record=control_target(self,handle,&state)!;
    if((uint)appearance>4)return windowing::INVALID_OPTIONS~;if(!state.services.background_set)return windowing::UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    windowing::BackgroundStatus result=state.services.background_set(state.driver.user,record.desktop.target,appearance)!;
    if(!result.valid()||!result.configured||result.requested!=appearance)return windowing::INVALID_STATE~;
    record.desktop.needs_present=true;return result;
}
fn windowing::BackgroundStatus? Host.background_appearance(&self,ui::windows::AnyWindowHandle handle)
{
    State* state;ui::windows::Record* record=control_target(self,handle,&state)!;
    if(!state.services.background_query)return windowing::UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    windowing::BackgroundStatus result=state.services.background_query(state.driver.user,record.desktop.target)!;
    if(!result.valid())return windowing::INVALID_STATE~;return result;
}
