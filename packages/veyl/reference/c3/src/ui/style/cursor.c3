module ui::style;
import platform::windowing;
fn Refinement Refinement.cursor(self,windowing::CursorStyle style)
{self.values.mouse_cursor={style,true};self.fields|=1UL<<58;return self;}
fn Refinement Refinement.clear_cursor(self)
{self.values.mouse_cursor={};self.fields|=1UL<<58;return self;}
