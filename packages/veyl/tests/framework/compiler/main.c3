// Ptah framework test entry (framework layer only; no engine module). Usage: framework-checks <repo-root> [--update]
module fw::tests;
import std::io;
import fw::tests::parse;
import fw::tests::types;

fn int main(String[] args)
{
    String root = args.len > 1 ? args[1] : ".";
    bool update = args.len > 2 && args[2] == "--update";
    uint failures = parse::run(root, update);
    failures += types::run(root, update);
    if (failures)
    {
        io::printfn("framework compiler checks: %d failure(s)", failures);
        return 1;
    }
    io::printn("framework compiler checks passed");
    return 0;
}
