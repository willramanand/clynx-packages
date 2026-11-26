// Pinned GPUI PathPromptOptions / Vec<PathBuf> selection semantics, Zed
// Industries, Apache-2.0. Explicit main-thread C3 result ownership is original.
module platform::services;
import ownership,ownership::lease @public,platform;
struct PathsResource @private {Path[] values;}
fn void PathsResource.dispose(&self){mem::free(self.values);*self={};}
alias PathsLeases @private=lease::Registry{PathsResource};
alias PathsOwner @private=lease::Owner{PathsResource};
struct PathResults {PathResults* anchor;PathsLeases leases;uint thread,pending;bool closed;}
struct Paths {PathResults* registry;PathsOwner token;}
struct PathsSelection {DialogState state;Paths paths;}
fn void? path_results_ok(PathResults* registry) @private
{
    if(!registry || !registry.anchor || registry.closed)return CLOSED~;
    if(registry.anchor!=registry)return MOVED~;
    if(registry.thread!=platform::thread_id())return WRONG_THREAD~;
}
fn PathsResource*? paths_resource(Paths value) @private
{
    if(!value.registry)return ownership::STALE_HANDLE~;path_results_ok(value.registry)!;
    if(value.token.registry!=&value.registry.leases)return ownership::STALE_HANDLE~;
    return lease::access{PathsResource}(value.token);
}
fn void? PathResults.init(&self)
{if(self.anchor)return INITIALIZED~;self.anchor=self;self.thread=platform::thread_id();}
fn void? PathResults.close(&self)
{path_results_ok(self)!;if(self.pending)return ownership::OWNERS_REMAIN~;self.leases.close()!;self.closed=true;}
fn void PathResults.dispose(&self){if(self.anchor&&!self.closed)self.close()!!;}
fn void? reserve_path_results(PathResults* registry) @private
{path_results_ok(registry)!;if(registry.pending==uint::max)return CAPACITY~;registry.pending++;}
fn void unreserve_path_results(PathResults* registry) @private
{path_results_ok(registry)!!;assert(registry.pending);registry.pending--;}
// Internal adoption transfers a fully validated, allocated C3 array. Failure
// leaves the source owned by the caller; success clears the source explicitly.
fn Paths? adopt_paths(PathResults* registry,Path[]* source) @private
{
    path_results_ok(registry)!;if(!source || !(*source).len)return INVALID_OPTIONS~;
    foreach(value:*source){if(!value.value()!.len)return INVALID_OPTIONS~;}
    PathsOwner owner=registry.leases.new({*source})!;*source={};return{registry,owner};
}
fn Paths? Paths.clone(self){(void)paths_resource(self)!;return{self.registry,self.token.clone()!};}
fn Paths Paths.take(&self){Paths value=*self;*self={};return value;}
fn void? Paths.release(&self){(void)paths_resource(*self)!;self.token.release()!;*self={};}
fn void Paths.dispose(&self){if(self.registry)self.release()!!;}
fn usz? Paths.count(self)=>paths_resource(self)!.values.len;
fn Path? Paths.path_at(self,usz index)
{PathsResource* value=paths_resource(self)!;if(index>=value.values.len)return INVALID_OPTIONS~;return value.values[index];}
fn usz? Paths.copy_paths(self,Path[] output)
{PathsResource* value=paths_resource(self)!;if(output.len<value.values.len)return CAPACITY~;foreach(i,path:value.values)output[i]=path;return value.values.len;}
fn PathsSelection? PathsSelection.clone(self)
{return{self.state,self.paths.registry?self.paths.clone()!:(Paths){}};}
fn PathsSelection PathsSelection.take(&self){PathsSelection value=*self;*self={};return value;}
fn void? PathsSelection.release(&self){if(self.paths.registry)self.paths.release()!;*self={};}
fn void PathsSelection.dispose(&self){self.release()!!;}

