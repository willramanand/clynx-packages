// Feasibility probe (a): a C3 library exports a C symbol returning a function-pointer table.
// Built as static-lib and dynamic-lib; abi_link_test.c (C11, cl) links + calls it. Throwaway-grade evidence.
module rhift_probe::export_lib;

alias AddFn = fn int(int a, int b);
alias ProbeFn = fn uint(uint value);

// Mirrors ProbeApi in abi_link_test.c: uint32 version, uint32 size, two fn pointers.
struct ProbeApi
{
    uint version;
    uint size;
    AddFn add;
    ProbeFn checksum;
}

$assert ProbeApi::size == 24;
$assert $reflect(ProbeApi.add).offset == 8;
$assert $reflect(ProbeApi.checksum).offset == 16;

fn int add(int a, int b) => a + b;

// Exercises a loop + mutable state so the call is not a trivial constant.
fn uint checksum(uint value)
{
    uint h = 2166136261;
    for (uint i = 0; i < 4; i++)
    {
        h ^= (value >> (i * 8)) & 0xFF;
        h *= 16777619;
    }
    return h;
}

ProbeApi api = { 1, ProbeApi::size, &add, &checksum };

fn ProbeApi* rhift_get_api() @export("rhift_get_api") => &api;
