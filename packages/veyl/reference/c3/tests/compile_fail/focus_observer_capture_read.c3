// T196/V229: its shared checked capture view must not implicitly copy owners.
module focus_observer_capture_read;
import gpui::focus_observation;
struct Model {uint id;}
struct Resource {uint id;}
fn void Resource.dispose(&self){*self={};}
fn void reject_copy(focus_observation::CaptureView{Model,Resource} capture)
{Resource copied=capture.read()!!;}
