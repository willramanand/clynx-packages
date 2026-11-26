// Registered/painted focus, shared with postcommit focus observation.
// commit_focus_scopes may repair public pending focus and invalidate the NEXT
// frame; that must not retroactively rewrite this frame's immutable snapshot.
module ui::elements;
fn ElementId painted_semantic_focus(State* state) @private
{return focus_entry(state.candidate_focus[:state.candidate_focus_count],candidate_focus_target(state)).id;}
