// Original bounded C3 adaptation of GPUI keymap/context.rs concepts.
// Source identity/behavior attribution: docs/port-map.md. No Rust source copied.
module input::context;
import text::unicode;
excuse { INVALID_CONTEXT, INVALID_PREDICATE, CAPACITY }
const WORD_LIMIT = 64;
const ENTRY_LIMIT = 16;
const SOURCE_LIMIT = 512;
const NODE_LIMIT = 64;
const PATH_LIMIT = 16;
const PARSE_DEPTH = 32;
struct Word { char[WORD_LIMIT] storage; uint length; }
struct Entry { Word key, value; bool has_value; }
struct KeyContext { Entry[ENTRY_LIMIT] storage; uint count; }
struct Value { Word word; bool present; }
enum Operation : uint { IDENTIFIER, EQUAL, NOT_EQUAL, NOT, AND, OR, DESCENDANT }
struct Node { Operation operation; uint left, right, start, length; }
struct Predicate
{
    char[SOURCE_LIMIT] source;
    uint length;
    Node[NODE_LIMIT] nodes;
    uint count, root;
}
struct Depth { uint depth; bool matched; }
struct Parser @private { String source; uint cursor; Predicate* output; }
// Source is strict UTF8 before this decoder runs. Offsets always remain scalar
// boundaries; source/token lengths are bounded before any conversion to uint.
fn uint scalar(String source, uint* cursor) @private
{
    uint first = source[(*cursor)++];
    if (first < 128) return first;
    uint length = first < 0xe0 ? 2 : first < 0xf0 ? 3 : 4;
    uint value = first & (length == 2 ? 31 : length == 3 ? 15 : 7);
    for (uint i = 1; i < length; i++) value = (value << 6) | ((uint)source[(*cursor)++] & 63);
    return value;
}
fn bool identifier(uint cp) @private => unicode::alphanumeric(cp) || cp == '_' || cp == '-';
fn bool vim_operator(uint cp) @private => cp == '>' || cp == '<' || cp == '~' || cp == '"' || cp == '?';
fn void skip_space(Parser* parser) @private
{
    while (parser.cursor < parser.source.len)
    {
        uint next = parser.cursor;
        if (!unicode::whitespace(scalar(parser.source, &next))) return;
        parser.cursor = next;
    }
}
fn uint? word_end(String source, uint start) @private
{
    if (start >= source.len) return INVALID_PREDICATE~;
    uint end = start;
    uint cp = scalar(source, &end);
    if (vim_operator(cp)) return end;
    if (!identifier(cp)) return INVALID_PREDICATE~;
    while (end < source.len)
    {
        uint next = end;
        cp = scalar(source, &next);
        if (!identifier(cp) && !vim_operator(cp)) break;
        end = next;
    }
    if (end - start > WORD_LIMIT) return CAPACITY~;
    return end;
}
fn bool word_valid(String source) @private
{
    if (!source.len || source.len > WORD_LIMIT || !unicode::valid_utf8(source)) return false;
    if (try end = word_end(source, 0)) return end == source.len;
    return false;
}
fn Word? word(String source) @private
{
    if (source.len > WORD_LIMIT) return CAPACITY~;
    if (!word_valid(source)) return INVALID_CONTEXT~;
    Word result = {.length = (uint)source.len};
    foreach (index, byte : source) result.storage[index] = byte;
    return result;
}
fn String? Word.value(&self)
{
    if (!self || !self.length || self.length > WORD_LIMIT || !word_valid((String)self.storage[:self.length])) return INVALID_CONTEXT~;
    return (String)self.storage[:self.length];
}
fn bool equal(String a, String b) @private
{
    if (a.len != b.len) return false;
    for (sz i = 0; i < a.len; i++) { if (a[i] != b[i]) return false; }
    return true;
}
fn bool KeyContext.valid(&self)
{
    if (!self || self.count > ENTRY_LIMIT) return false;
    foreach (index, entry : self.storage[:self.count])
    {
        if (!entry.key.length || entry.key.length > WORD_LIMIT || !word_valid((String)entry.key.storage[:entry.key.length])) return false;
        if (entry.has_value)
        {
            if (!entry.value.length || entry.value.length > WORD_LIMIT || !word_valid((String)entry.value.storage[:entry.value.length])) return false;
        }
        else if (entry.value.length) { return false; }
        for (sz j = 0; j < index; j++)
        {
            if (equal((String)self.storage[j].key.storage[:self.storage[j].key.length], (String)entry.key.storage[:entry.key.length])) return false;
        }
    }
    return true;
}
fn int find(KeyContext* context, String key) @private
{
    foreach (index, entry : context.storage[:context.count])
    {
        if (equal((String)entry.key.storage[:entry.key.length], key)) return (int)index;
    }
    return -1;
}
// First declaration wins, as in the pinned upstream context. Rebuild a value to
// change a flag/value; a copied context never retains caller strings.
fn bool? insert(KeyContext* context, Word key, Word value, bool has_value) @private
{
    if (find(context, (String)key.storage[:key.length]) >= 0) return false;
    if (context.count == ENTRY_LIMIT) return CAPACITY~;
    context.storage[context.count++] = {key, value, has_value}; return true;
}
fn bool? KeyContext.add(&self, String key)
{
    if (!self.valid()) return INVALID_CONTEXT~;
    return insert(self, word(key)!, {}, false);
}
fn bool? KeyContext.set(&self, String key, String value)
{
    if (!self.valid()) return INVALID_CONTEXT~;
    Word name = word(key)!; Word contents = word(value)!;
    return insert(self, name, contents, true);
}
fn bool? KeyContext.contains(&self, String key)
{
    if (!self.valid()) return INVALID_CONTEXT~;
    return find(self, key) >= 0;
}
fn Value? KeyContext.get(&self, String key)
{
    if (!self.valid()) return INVALID_CONTEXT~;
    int index = find(self, key);
    if (index < 0 || !self.storage[index].has_value) return {};
    return {self.storage[index].value, true};
}
fn bool KeyContext.same(&self, KeyContext* other)
{
    if (!other || !self.valid() || !other.valid() || self.count != other.count) return false;
    foreach (entry : self.storage[:self.count])
    {
        int index = find(other, (String)entry.key.storage[:entry.key.length]);
        if (index < 0 || other.storage[index].has_value != entry.has_value) return false;
        if (entry.has_value && !equal((String)entry.value.storage[:entry.value.length],
            (String)other.storage[index].value.storage[:other.storage[index].value.length])) return false;
    }
    return true;
}
fn KeyContext? parse_context(String source)
{
    if (source.len > SOURCE_LIMIT) return CAPACITY~;
    if (!unicode::valid_utf8(source)) return INVALID_CONTEXT~;
    Parser parser = {.source = source}; KeyContext result;
    skip_space(&parser);
    while (parser.cursor < source.len)
    {
        uint start = parser.cursor; parser.cursor = context_end(source, start)!;
        Word key = word(source[start:parser.cursor - start])!;
        skip_space(&parser);
        bool has_value = parser.cursor < source.len && source[parser.cursor] == '=';
        Word value;
        if (has_value)
        {
            parser.cursor++; skip_space(&parser);
            start = parser.cursor; parser.cursor = context_end(source, start)!;
            value = word(source[start:parser.cursor - start])!; skip_space(&parser);
        }
        (void)insert(&result, key, value, has_value)!;
    }
    return result;
}
fn uint? context_end(String source, uint start) @private
{
    uint? end = word_end(source, start);
    if (catch err = end)
    {
        if (err == CAPACITY) return CAPACITY~;
        return INVALID_CONTEXT~;
    }
    return end;
}
fn uint? push(Parser* parser, Node node) @private
{
    if (parser.output.count == NODE_LIMIT) return CAPACITY~;
    uint index = parser.output.count++;
    parser.output.nodes[index] = node; return index;
}
fn uint? primary(Parser* parser, uint depth) @private
{
    if (depth == PARSE_DEPTH) return CAPACITY~;
    if (parser.cursor == parser.source.len) return INVALID_PREDICATE~;
    char next = parser.source[parser.cursor];
    if (next == '(')
    {
        parser.cursor++; skip_space(parser);
        uint root = expression(parser, 0, depth + 1)!;
        if (parser.cursor == parser.source.len || parser.source[parser.cursor] != ')') return INVALID_PREDICATE~;
        parser.cursor++; skip_space(parser); return root;
    }
    if (next == '!')
    {
        parser.cursor++; skip_space(parser);
        uint child = expression(parser, 5, depth + 1)!;
        return push(parser, {.operation = Operation.NOT, .left = child});
    }
    uint start = parser.cursor;
    parser.cursor = word_end(parser.source, start)!;
    uint root = push(parser, {.operation = Operation.IDENTIFIER, .start = start, .length = parser.cursor - start})!;
    skip_space(parser); return root;
}
fn uint? expression(Parser* parser, uint precedence, uint depth) @private
{
    uint left = primary(parser, depth)!;
    while (parser.cursor < parser.source.len)
    {
        char next = parser.source[parser.cursor]; uint rank = 0; uint length = 1; Operation op;
        if (next == '>') { rank = 1; op = Operation.DESCENDANT; }
        else if ((sz)parser.cursor + 1 < parser.source.len)
        {
            char tail = parser.source[parser.cursor + 1]; length = 2;
            if (next == '|' && tail == '|') { rank = 2; op = Operation.OR; }
            if (next == '&' && tail == '&') { rank = 3; op = Operation.AND; }
            if (next == '=' && tail == '=') { rank = 4; op = Operation.EQUAL; }
            if (next == '!' && tail == '=') { rank = 4; op = Operation.NOT_EQUAL; }
        }
        if (!rank || rank < precedence) break;
        parser.cursor += length; skip_space(parser);
        uint right = expression(parser, rank + 1, depth + 1)!;
        if ((op == Operation.EQUAL || op == Operation.NOT_EQUAL) &&
            (parser.output.nodes[left].operation != Operation.IDENTIFIER || parser.output.nodes[right].operation != Operation.IDENTIFIER)) return INVALID_PREDICATE~;
        left = push(parser, {.operation = op, .left = left, .right = right})!;
    }
    return left;
}
fn Predicate? parse_predicate(String source)
{
    if (source.len > SOURCE_LIMIT) return CAPACITY~;
    if (!unicode::valid_utf8(source)) return INVALID_PREDICATE~;
    Predicate result = {.length = (uint)source.len};
    foreach (index, byte : source) result.source[index] = byte;
    Parser parser = {source, 0, &result}; skip_space(&parser);
    result.root = expression(&parser, 0, 0)!;
    if (parser.cursor != source.len) return INVALID_PREDICATE~;
    return result;
}
fn bool Predicate.valid(&self)
{
    if (!self || !self.length || self.length > SOURCE_LIMIT || !self.count || self.count > NODE_LIMIT || self.root != self.count - 1) return false;
    if (!unicode::valid_utf8((String)self.source[:self.length])) return false;
    foreach (index, node : self.nodes[:self.count])
    {
        switch (node.operation)
        {
            case Operation.IDENTIFIER:
                if (!node.length || node.start > self.length || node.length > self.length - node.start ||
                    !word_valid((String)self.source[node.start:node.length])) return false;
            case Operation.NOT:
                if (node.left >= index) return false;
            case Operation.EQUAL: case Operation.NOT_EQUAL:
                if (node.left >= index || node.right >= index || self.nodes[node.left].operation != Operation.IDENTIFIER ||
                    self.nodes[node.right].operation != Operation.IDENTIFIER) return false;
            case Operation.AND: case Operation.OR: case Operation.DESCENDANT:
                if (node.left >= index || node.right >= index) return false;
            default: return false;
        }
    }
    return true;
}
fn bool Predicate.same(&self, Predicate* other)
{
    if (!other || !self.valid() || !other.valid() || self.count != other.count) return false;
    foreach (index, node : self.nodes[:self.count])
    {
        Node right = other.nodes[index];
        if (node.operation != right.operation) return false;
        if (node.operation == Operation.IDENTIFIER)
        {
            if (!equal(token(self, (uint)index), token(other, (uint)index))) return false;
        }
        else if (node.left != right.left || (node.operation != Operation.NOT && node.right != right.right)) { return false; }
    }
    return true;
}
// Memoize by node + contiguous current interval + full scope end. Negation
// checks the whole active scope even when depth search tests a shorter prefix;
// a descendant child starts a fresh scope. Every recursive edge lowers node ID.
const DIM = PATH_LIMIT + 1;
struct Evaluation @private { char[NODE_LIMIT * DIM * DIM * DIM] memo; Predicate* predicate; KeyContext[] contexts; }
fn String token(Predicate* predicate, uint index) @private
{
    Node node = predicate.nodes[index]; return (String)predicate.source[node.start:node.length];
}
fn bool evaluate(Evaluation* evaluation, uint index, uint first, uint end, uint scope_end) @private
{
    if (first == end) return false;
    uint address = ((index * DIM + first) * DIM + end) * DIM + scope_end;
    if (evaluation.memo[address]) return evaluation.memo[address] == 2;
    Predicate* predicate = evaluation.predicate; Node node = predicate.nodes[index];
    KeyContext* current = &evaluation.contexts[end - 1]; bool result;
    switch (node.operation)
    {
        case Operation.IDENTIFIER: result = find(current, token(predicate, index)) >= 0;
        case Operation.EQUAL: case Operation.NOT_EQUAL:
            int entry = find(current, token(predicate, node.left));
            result = entry >= 0 && current.storage[entry].has_value &&
                equal((String)current.storage[entry].value.storage[:current.storage[entry].value.length], token(predicate, node.right));
            if (node.operation == Operation.NOT_EQUAL) result = !result;
        case Operation.NOT:
            result = true;
            for (uint i = first; i < scope_end; i++)
            {
                if (evaluate(evaluation, node.left, first, i + 1, scope_end)) { result = false; break; }
            }
        case Operation.AND: result = evaluate(evaluation, node.left, first, end, scope_end) && evaluate(evaluation, node.right, first, end, scope_end);
        case Operation.OR: result = evaluate(evaluation, node.left, first, end, scope_end) || evaluate(evaluation, node.right, first, end, scope_end);
        case Operation.DESCENDANT:
            for (uint i = first; i + 1 < end; i++)
            {
                if (!evaluate(evaluation, node.left, first, i + 1, scope_end)) continue;
                result = evaluate(evaluation, node.right, i + 1, end, end); break;
            }
        default: unreachable();
    }
    evaluation.memo[address] = result ? 2 : 1; return result;
}
fn Evaluation*? evaluation(Predicate* predicate, KeyContext[] contexts) @private
{
    if (!predicate.valid()) return INVALID_PREDICATE~;
    if (contexts.len > PATH_LIMIT) return CAPACITY~;
    foreach (&context : contexts) { if (!context.valid()) return INVALID_CONTEXT~; }
    Evaluation* result = mem::new(Evaluation);
    result.predicate = predicate; result.contexts = contexts; return result;
}
fn bool? Predicate.eval(&self, KeyContext[] contexts)
{
    Evaluation* state = evaluation(self, contexts)!; defer mem::free(state);
    return evaluate(state, self.root, 0, (uint)contexts.len, (uint)contexts.len);
}
fn Depth? Predicate.depth_of(&self, KeyContext[] contexts)
{
    Evaluation* state = evaluation(self, contexts)!; defer mem::free(state);
    for (uint depth = (uint)contexts.len; depth > 0; depth--)
    {
        if (evaluate(state, self.root, 0, depth, (uint)contexts.len)) return {depth, true};
    }
    return {};
}
