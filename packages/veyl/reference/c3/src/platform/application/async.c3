// ApplicationHandle::to_async adapted from pinned GPUI app.rs,
// f0d896f2c18a543335eb155f729d36b624695591. Zed Industries, Apache-2.0.
module platform::application;
import gpui @public;

// Upgrade-checked AsyncApp for the Runtime's App. Allowed while callbacks run;
// a closed, moved or re-targeted Runtime yields an error.
fn gpui::AsyncApp? Runtime.to_async(&self)
{
    if (!self.anchor || self.closed || !self.state) return CLOSED~;
    if (self.anchor != self) return MOVED~;
    gpui::validate_app(self.app)!;
    if (self.app_identity != self.app.identity) return gpui::WRONG_APP~;
    return self.app.to_async();
}
