// Original transactional cache journal. Existing lease values are borrowed until
// commit, then explicitly transferred. Assignment does not create a new lease.
module text;
fn bool paragraph_existing_line(LineCacheState* original,TextLine line) @private
{
    foreach (candidate : original.current.lines[:original.current.count]) if (paragraph_same_line_lease(candidate,line)) return true;
    foreach (candidate : original.previous.lines[:original.previous.count]) if (paragraph_same_line_lease(candidate,line)) return true;
    return false;
}
fn bool paragraph_existing_wrap(LineCacheState* original,WrappedLine line) @private
{
    foreach (candidate : original.current.wrapped[:original.current.wrapped_count]) if (paragraph_same_wrap_lease(candidate,line)) return true;
    foreach (candidate : original.previous.wrapped[:original.previous.wrapped_count]) if (paragraph_same_wrap_lease(candidate,line)) return true;
    return false;
}
fn bool paragraph_same_line_lease(TextLine a,TextLine b) @private
    => a.system==b.system && a.token.registry==b.token.registry && a.token.registry_identity==b.token.registry_identity && a.token.lease==b.token.lease && a.token.generation==b.token.generation;
fn bool paragraph_same_wrap_lease(WrappedLine a,WrappedLine b) @private
    => a.system==b.system && a.token.registry==b.token.registry && a.token.registry_identity==b.token.registry_identity && a.token.lease==b.token.lease && a.token.generation==b.token.generation;
fn void paragraph_discard_frame(LineFrame* staged,LineCacheState* original) @private
{
    foreach (&line : staged.wrapped[:staged.wrapped_count])
    { if (line.system && !paragraph_existing_wrap(original,*line)) line.dispose(); }
    foreach (&line : staged.lines[:staged.count])
    { if (line.system && !paragraph_existing_line(original,*line)) line.dispose(); }
}
fn void paragraph_discard_cache(LineCacheState* staged,LineCacheState* original) @private
{
    paragraph_discard_frame(&staged.current,original);
    paragraph_discard_frame(&staged.previous,original);
    mem::free(staged);
}
