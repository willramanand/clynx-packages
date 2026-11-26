module key_context_checks;
import input::context, text::unicode, std::io, libc;
alias kc = module input::context;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("KEY CONTEXT CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn bool eval(String source, kc::KeyContext[] contexts)
{
    kc::Predicate predicate = kc::parse_predicate(source)!!;
    return predicate.eval(contexts)!!;
}
fn void values()
{
    kc::KeyContext context = kc::parse_context("Editor mode = insert enabled mode=ignored Editor")!!;
    check(context.valid() && context.count == 3 && context.contains("Editor")!! && context.get("mode")!!.word.value()!! == "insert" &&
        !context.get("Editor")!!.present && !context.get("missing")!!.present, "Copied flags/values retain first declarations and distinguish absent values");
    check(!context.set("mode", "normal")!! && !context.add("mode")!! && context.get("mode")!!.word.value()!! == "insert", "Duplicate declarations do not replace existing values");
    char[4] source = {'T', 'e', 's', 't'}; (void)context.add((String)source[..])!!;
    source[0] = 'B';
    check(context.contains("Test")!! && !context.contains("Best")!!, "Context does not borrow mutable source bytes");
    kc::KeyContext copy = context; (void)copy.add("new")!!;
    check(!context.contains("new")!!, "Copied context values are independent");
    context = kc::parse_context("\u2003编辑器\u00a0模式=插入\nαβγ flag-1 _x")!!;
    check(context.count == 5 && context.contains("编辑器")!! && context.get("模式")!!.word.value()!! == "插入", "Unicode identifiers/whitespace parse independently of OS locale");
    check(eval("编辑器 && 模式 == 插入", (&context)[:1]), "Unicode values participate in predicates");
    check(unicode::alphanumeric(0x00b2) && unicode::alphanumeric(0x2160) && unicode::alphanumeric(0x4e16) &&
        unicode::alphanumeric(0x1c89) && !unicode::alphanumeric(0x1f600) && !unicode::alphanumeric(0x0301) &&
        unicode::whitespace(0x2003) && !unicode::whitespace(0x200b), "Pinned Alphabetic/Number and whitespace classifications include non-ASCII numeric and newer letters");
    (void)context.set("operator", ">")!!;
    check(eval("operator == >", (&context)[:1]), "Vim operator values are distinct from infix descendants");
    check(@fault_is(kc::parse_context("A ="), kc::INVALID_CONTEXT) && @fault_is(kc::parse_context("A / B"), kc::INVALID_CONTEXT), "Malformed contexts terminate with a typed fault");
    char[1] invalid = {0xff};
    check(@fault_is(kc::parse_context((String)invalid[..]), kc::INVALID_CONTEXT), "Invalid UTF8 context rejects before scanning");
    context = {};
    for (uint i = 0; i < kc::ENTRY_LIMIT; i++)
    {
        char[1] name = {(char)('a' + i)}; (void)context.add((String)name[..])!!;
    }
    check(@fault_is(context.add("overflow"), kc::CAPACITY) && context.count == kc::ENTRY_LIMIT && !context.add("a")!!, "Full context rejects atomically but permits duplicate no-op");
    context.storage[0].key.length = kc::WORD_LIMIT + 1;
    check(@fault_is(context.contains("a"), kc::INVALID_CONTEXT), "Forged word bounds reject before slicing");
}
fn void operators()
{
    for (uint bits = 0; bits < 8; bits++)
    {
        kc::KeyContext context;
        bool a = (bool)(bits & 1); bool b = (bool)(bits & 2); bool c = (bool)(bits & 4);
        if (a) (void)context.add("A")!!;
        if (b) (void)context.add("B")!!;
        if (c) (void)context.add("C")!!;
        check(eval("A || B && C", (&context)[:1]) == (a || b && c) &&
            eval("(A || B) && C", (&context)[:1]) == ((a || b) && c) &&
            eval("!A && B || C", (&context)[:1]) == (!a && b || c) &&
            eval("!!A", (&context)[:1]) == a, "Boolean precedence, parentheses and repeated negation satisfy complete truth tables");
    }
    kc::KeyContext context = kc::parse_context("Editor mode=insert")!!;
    check(eval("Editor && mode == insert", (&context)[:1]) && !eval("mode == normal", (&context)[:1]) &&
        eval("mode != normal && missing != value", (&context)[:1]) && !eval("missing == value", (&context)[:1]), "Equality and inequality distinguish missing keys");
    check(!eval("!Editor", {}) && !eval("missing != value", {}), "Empty context stack matches no predicate, including negation");
    char[6] original = {'E','d','i','t','o','r'};
    kc::Predicate predicate = kc::parse_predicate((String)original[..])!!; original[0] = 'x';
    check(predicate.eval((&context)[:1])!!, "Predicate stores source bytes independent of caller mutation");
    kc::Predicate copy = predicate; copy.source[0] = 'x';
    check(!copy.eval((&context)[:1])!! && predicate.eval((&context)[:1])!!, "Copied AST offsets refer to each value's own text storage");
}
fn void ancestry()
{
    kc::KeyContext[4] path = {kc::parse_context("Workspace")!!, kc::parse_context("Pane")!!,
        kc::parse_context("Middle")!!, kc::parse_context("Editor mode=insert")!!};
    check(eval("Workspace > Pane > Editor", path[..]) && eval("Pane > Editor && mode == insert", path[..]) &&
        !eval("Editor > Editor", path[..]) && !eval("Pane > (Pane > Editor)", path[..]) &&
        !eval("(Pane > Pane) > Editor", path[..]), "Descendants allow intervening contexts, require distinct ancestors and honor grouping");
    check(eval("Pane > !Workspace", path[..]) && !eval("!Workspace", path[..]) && !eval("!Editor && Workspace", path[..]),
        "Descendant child negation resets scope while ordinary negation spans all active contexts");
    kc::Predicate predicate = kc::parse_predicate("Pane || Workspace")!!;
    kc::Depth depth = predicate.depth_of(path[..])!!;
    check(depth.matched && depth.depth == 2, "Depth search selects the deepest matching ancestor");
    predicate = kc::parse_predicate("!Editor && Workspace")!!;
    check(!predicate.depth_of(path[..])!!.matched, "Depth search preserves complete scope for negation instead of hiding deeper contexts");
    predicate = kc::parse_predicate("Workspace > Pane > Editor")!!;
    check(predicate.depth_of(path[..])!!.depth == 4, "Descendant predicate reports its deepest matching endpoint");
    path[3] = kc::parse_context("Pane")!!;
    check(eval("Pane > Pane", path[..]) && !eval("Pane > Pane", path[1:1]), "Repeated context names still require distinct tree nodes");
}
fn void limits()
{
    String[15] invalid = {"", "()", "A &&", "A | B", "A & B", "A = B", "A == !B", "!A == B", "A == B == C", "(A", "A)", "A B", "😀", "A >", "A > > B"};
    foreach (source : invalid) check(@fault_is(kc::parse_predicate(source), kc::INVALID_PREDICATE), "Malformed expression rejects without partial AST publication");
    char[kc::SOURCE_LIMIT + 1] large;
    check(@fault_is(kc::parse_predicate((String)large[..]), kc::CAPACITY), "Source byte limit precedes decoding");
    char[kc::WORD_LIMIT + 1] long_word; foreach (&byte : long_word) *byte = 'a';
    check(@fault_is(kc::parse_predicate((String)long_word[..]), kc::CAPACITY), "Word byte limit rejects before copy");
    char[80] nested; foreach (&byte : nested[:40]) *byte = '!'; nested[40] = 'A';
    check(@fault_is(kc::parse_predicate((String)nested[:41]), kc::CAPACITY), "Parser nesting is bounded independently of input length");
    char[300] chain; uint length = 0;
    for (uint i = 0; i < 40; i++)
    {
        if (i) { chain[length++] = ' '; chain[length++] = '&'; chain[length++] = '&'; chain[length++] = ' '; }
        chain[length++] = 'A';
    }
    kc::Predicate maximum = kc::parse_predicate((String)chain[:156])!!;
    kc::KeyContext all = kc::parse_context("A")!!;
    check(maximum.count == 63 && maximum.valid() && maximum.eval((&all)[:1])!!,
        "Maximum flat positive expression evaluates through checked backward AST edges");
    check(@fault_is(kc::parse_predicate((String)chain[:length]), kc::CAPACITY), "AST node capacity rejects long flat expressions");
    kc::KeyContext[kc::PATH_LIMIT + 1] path;
    kc::Predicate predicate = kc::parse_predicate("A")!!;
    check(@fault_is(predicate.eval(path[..]), kc::CAPACITY), "Path length checked before memo indexing");
    predicate.nodes[0].length = uint::max;
    check(@fault_is(predicate.eval(path[:1]), kc::INVALID_PREDICATE), "Forged token overflow rejects before byte access");
    predicate = kc::parse_predicate("!A")!!; predicate.nodes[predicate.root].left = predicate.root;
    check(@fault_is(predicate.eval(path[:1]), kc::INVALID_PREDICATE), "Cyclic or future AST references reject before recursive evaluation");
    predicate = kc::parse_predicate("A && B")!!;
    // Deliberately corrupt representation without the compiler's checked enum
    // conversion: exercise the ordinary runtime validator in both safety modes.
    *((uint*)&predicate.nodes[predicate.root].operation) = 999;
    check(@fault_is(predicate.depth_of(path[:1]), kc::INVALID_PREDICATE), "Unknown AST operation rejects in unchecked builds too");
    predicate = kc::parse_predicate("!!!!!!!!!!!!!!!!!!!!!!!!A")!!;
    for (uint i = 0; i < kc::PATH_LIMIT; i++) path[i] = kc::parse_context("A")!!;
    check(predicate.eval(path[:kc::PATH_LIMIT])!! && predicate.depth_of(path[:kc::PATH_LIMIT])!!.depth == kc::PATH_LIMIT,
        "Memoized nested full-scope negation completes at maximum path length");
}
fn void run()
{
    values(); operators(); ancestry(); limits();
    io::printn("Key context checks passed: copied flags/values, Unicode17 lexer, complete Boolean truth tables, equality, descendant/full-scope negation and depth, malformed/forged/capacity rejection and bounded memoized evaluation");
}
