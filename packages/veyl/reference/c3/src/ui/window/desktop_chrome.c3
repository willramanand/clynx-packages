module gpui::desktop;
import ui::windows @public,platform::windowing,platform::preferences @public;
alias ch=module platform::windowing;
fn void? Host.set_window_chrome(&self,ui::windows::AnyWindowHandle handle,ch::ChromeLayout layout)
{
    State* state;ui::windows::Record* record=control_target(self,handle,&state)!;layout=layout.canonical()!;
    if(!state.services.chrome_set)return ch::UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    // Region metadata does not alter GPU content. The adapter wakes input only
    // when authority changes; identical publication must not schedule idle paint.
    state.services.chrome_set(state.driver.user,record.desktop.target,layout)!;
}
fn ch::ChromeStatus? Host.window_chrome(&self,ui::windows::AnyWindowHandle handle)
{
    State* state;ui::windows::Record* record=control_target(self,handle,&state)!;
    if(!state.services.chrome_query)return ch::UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    ch::ChromeStatus result=state.services.chrome_query(state.driver.user,record.desktop.target)!;
    if(!result.valid())return ch::INVALID_STATE~;return result;
}
fn ch::FrameAccepted? Host.set_frame_appearance(&self,ui::windows::AnyWindowHandle handle,ch::FrameAppearance appearance)
{
    State* state;ui::windows::Record* record=control_target(self,handle,&state)!;appearance=appearance.canonical()!;
    if(!state.services.frame_set)return ch::UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    ch::FrameAccepted result=state.services.frame_set(state.driver.user,record.desktop.target,appearance)!;record.frame_preferences.policy=preferences::FollowPolicy.MANUAL;record.frame_preferences.manual=appearance;record.frame_preferences.dirty=false;record.desktop.needs_present=true;return result;
}
fn ch::FrameAppearanceStatus? Host.frame_appearance(&self,ui::windows::AnyWindowHandle handle)
{
    State* state;ui::windows::Record* record=control_target(self,handle,&state)!;
    if(!state.services.frame_query)return ch::UNAVAILABLE~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    ch::FrameAppearanceStatus result=state.services.frame_query(state.driver.user,record.desktop.target)!;
    if(!result.valid())return ch::INVALID_STATE~;return result;
}
