module ui::path;
import render::path::raw @public;
alias raw=module render::path::raw;
fn void? status(uint code) @private
{
    switch (code)
    {
        case 0: return;
        case 1: return INVALID_PATH~;
        case 2: return CAPACITY~;
        default: return TESSELLATION_FAILED~;
    }
}
fn Path? Builder.build(&self,Registry* registry)
{
    registry_ok(registry)!;
    if (!valid_options(self.options) || self.count > COMMAND_LIMIT) return INVALID_PATH~;
    raw::Command[COMMAND_LIMIT] commands;
    foreach (i,c : self.commands[:self.count]) commands[i]={(uint)c.verb,{c.a.x,c.a.y},{c.b.x,c.b.y},{c.c.x,c.c.y}};
    Options o=self.options; Transform t=o.transform;
    raw::Options options={2,(uint)o.style,(uint)o.fill_rule,(uint)o.start_cap,(uint)o.end_cap,(uint)o.join,o.width,o.tolerance,o.miter_limit,{t.m11,t.m12,t.m21,t.m22,t.dx,t.dy},o.dashes.count,o.dashes.values};
    void* mesh;
    status(raw::build(&commands[0],self.count,&options,&mesh))!;
    defer raw::free(mesh);
    raw::Info info; status(raw::info(mesh,&info))!;
    if (info.abi != 2 || info.triangles > TRIANGLE_LIMIT) return ABI_MISMATCH~;
    raw::Triangle[] copy=mem::new_array(raw::Triangle,info.triangles); defer mem::free(copy);
    status(raw::copy(mesh,copy.ptr,info.triangles))!;
    Resource candidate={.triangles=mem::new_array(Triangle,info.triangles),.bounds={info.x,info.y,info.width,info.height}};
    defer catch candidate.dispose();
    foreach (i,p : copy) candidate.triangles[i]={{p.a.x,p.a.y},{p.b.x,p.b.y},{p.c.x,p.c.y}};
    return {registry,registry.leases.new(candidate)!};
}
