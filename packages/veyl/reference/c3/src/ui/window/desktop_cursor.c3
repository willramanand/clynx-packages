module gpui::desktop;
import ui::windows @public,ui::elements,platform::cursor @public,platform::windowing;
// Draw-boundary publication preserves delivered input results. A failed native
// setter retries Host.draw under its existing dirty-on-fault guard, not input.
fn void? apply_tree_cursor(State* state,ui::windows::Record* record) @private
{
    if(!state.services.cursor)return;
    platform::cursor::Selection desired=record.tree.current_cursor()!;if(!desired.hovered)return;
    if(state.services.cursor_query){
        platform::windowing::CursorStyle current=state.services.cursor_query(state.driver.user,record.desktop.target)!;
        if((uint)current>20)return platform::windowing::INVALID_STATE~;if(current==desired.style)return;
    }
    state.services.cursor(state.driver.user,record.desktop.target,desired.style)!;
}
