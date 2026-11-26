module ui::animation;
fn void? Timeline.init(&self,Animation[] stages,ulong now_ms,ulong shared_epoch_ms=0)
{
    if (!stages.len || stages.len>STAGE_LIMIT || shared_epoch_ms>now_ms) return INVALID_ANIMATION~;
    Timeline staged={.count=(uint)stages.len,.start_ms=now_ms,.last_ms=now_ms,.epoch_ms=shared_epoch_ms,.initialized=true};
    foreach (i,animation : stages) staged.stages[i]=animation.canonical()!;
    *self=staged;
}
fn void? Timeline.cancel(&self)
{ if (!self.initialized) return TIMELINE_UNINITIALIZED~; self.cancelled=true; self.last.done=true; self.last.needs_frame=false; self.last.wait_ms=0; }
fn Sample? Timeline.sample(&self,ulong now_ms,bool reduce_motion=false,uint fallback_interval_ms=16)
{
    if (!self.initialized || !self.count || self.count>STAGE_LIMIT || self.index>=self.count) return TIMELINE_UNINITIALIZED~;
    if (now_ms<self.last_ms || now_ms<self.start_ms || now_ms<self.epoch_ms) return INVALID_ANIMATION_CLOCK~;
    if (!fallback_interval_ms) return INVALID_ANIMATION~;
    if (self.cancelled) return self.last;
    Timeline staged=*self; staged.last_ms=now_ms;
    uint index=reduce_motion ? staged.count-1 : staged.index;
    Animation current=staged.stages[index].canonical()!;
    float phase; bool done;
    if (reduce_motion || !current.duration_ms)
    {
        phase=current.repeating ? 0 : 1; done=true;
        if (!reduce_motion && !current.duration_ms && !current.repeating && index+1<staged.count)
        { done=false; staged.index++; staged.start_ms=now_ms; }
    }
    else
    {
        ulong elapsed=now_ms-(current.synced ? staged.epoch_ms : staged.start_ms);
        if (current.synced) elapsed%=current.duration_ms;
        phase=(float)((double)elapsed/(double)current.duration_ms);
        if (elapsed>current.duration_ms)
        {
            if (current.repeating) { phase=(float)((double)(elapsed%current.duration_ms)/(double)current.duration_ms); }
            else
            {
                phase=1;
                if (index+1==staged.count) { done=true; }
                else { staged.index++; staged.start_ms=now_ms; }
            }
        }
    }
    Sample result={index,phase,current.easing.apply(phase)!,done,!done,done ? 0 : current.wait_ms(fallback_interval_ms)};
    staged.last=result; *self=staged; return result;
}
