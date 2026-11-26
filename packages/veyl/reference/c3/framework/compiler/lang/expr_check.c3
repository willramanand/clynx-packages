// Ptah framework compiler: declaration + expression + handler checker, code units and static cost (FW-C2).
// Spec: docs/architecture/framework-language.md §Expression language, §Clarifications (cost rule, H1-H9, C1-C11);
// choices and caps: docs/architecture/framework-compiler.md §Implementation notes — FW-C2.
// Runs only when the parse had no fatal diagnostic (Diags.has_fatal): every walk below then works on an AST whose
// expression height <= 64, template depth <= 64 and handler nesting <= 4 (FW-C1 caps); recursion is also bounded
// by MAX_AST_DEPTH defensively. Checks one file plus an injected Env (H5).
module fw::compiler::lang;
import std::collections::list;
import std::collections::map;
import std::core::dstring;
import fw::bundle::vocab;

// Bundle caps checked per file (framework-bundle.md caps table) -> UI2601.
const uint MAX_RECORDS = 4096;
const uint MAX_FIELDS = 256;
const uint MAX_SLOTS = 16384;
const uint MAX_EVENTS = 1024;
const uint MAX_EVENT_ARGS = 16;
const uint MAX_CONTENT_SLOTS = 64;
// Per code unit (cost rule) -> UI2501. @foreach nesting (C9) -> UI3103.
const uint MAX_CODE_INSTRS = 4096;
const uint MAX_CODE_STACK = 64;
const uint MAX_FOREACH_DEPTH = 8;

const Ty NO_HINT = { .kind = NONE };    // as a hint: no type context

struct RowVar
{
    String name;
    uint node;
    Ty ty;
}

struct Checker
{
    Ast* ast;
    Diags* diags;
    Env* env;
    Checked* out;
    Folder folder;
    HashMap{String, uint} slot_map;
    List{RowVar} rows;
    bool in_handler;
    String tag;
    String event;
    uint foreach_depth;
    bool foreach_reported;
    sz unit_errors;
    uint cur_unit;
}

struct Cost
{
    uint instrs;
    uint stack;
}

<* Checks `ast` (parsed from its source) into `out`; diagnostics go to `diags`. `env` may be null. Skips the whole
   check (out.ran = false) when the parse reported a fatal diagnostic. *>
fn void check(Ast* ast, Env* env, Diags* diags, Checked* out)
{
    out.ran = false;
    if (diags.has_fatal() || !ast.nodes.len()) return;
    out.ran = true;
    Checker c = { .ast = ast, .diags = diags, .env = env, .out = out };
    c.folder.init(mem);
    c.slot_map.init(mem);
    c.rows.init(mem);
    defer
    {
        c.folder.free();
        c.slot_map.free();
        c.rows.free();
    }
    out.info.reserve(ast.nodes.len());
    for (sz i = 0; i < ast.nodes.len(); i++) out.info.push({});
    c.declare();
    if (c.stop()) return;
    c.decl_units();
    if (c.stop()) return;
    c.content(0, 0);
}

// ---------------------------------------------------------------------------------------------------------------
// Helpers

fn bool Checker.stop(&self) @inline => self.diags.capped;
fn Node* Checker.node(&self, uint n) @inline => self.ast.at(n);
fn NodeInfo* Checker.info(&self, uint n) @inline => self.out.info.get_ref(n);

fn Ty Checker.set(&self, uint n, Ty t)
{
    self.out.info.get_ref(n).ty = t;
    return t;
}

fn void Checker.flag(&self, uint n, ushort f) => self.out.info.get_ref(n).flags |= f;

fn void Checker.sym(&self, uint n, SymKind kind, uint index)
{
    NodeInfo* i = self.out.info.get_ref(n);
    i.sym = kind;
    i.index = index;
}

fn void Checker.err(&self, DiagCode code, uint n, String note = "")
{
    Node* x = self.node(n);
    self.diags.add(code, x.start, x.end, note);
}

<* A recursion guard fired. Unreachable from source (UI1904 caps expression height at 64 and is fatal), but a hand-built
   or future AST must not pass with a partial walk: report it so the unit is poisoned (fail closed). *>
fn void Checker.too_deep(&self, uint n, String where) => self.err(EXPR_TOO_DEEP, n, where);

fn void Checker.err_at(&self, DiagCode code, uint start, uint end, String note = "")
{
    self.diags.add(code, start, end, note);
}

fn void Checker.err_owned(&self, DiagCode code, uint start, uint end, NoteBuf* nb)
{
    self.diags.add_owned(code, ERROR, start, end, nb.str());
}

fn void Checker.related(&self, uint start, uint end)
{
    if (!self.diags.items.len() || self.diags.capped) return;
    Diag* d = self.diags.items.get_ref(self.diags.items.len() - 1);
    d.has_related = true;
    d.related_start = start;
    d.related_end = end;
}

fn void Checker.ty_note(&self, NoteBuf* nb, Ty t) => self.out.types.render(t, nb);

<* `expected W, found H` (H4). *>
fn void Checker.mismatch(&self, DiagCode code, uint n, Ty want, Ty have, String tail = "")
{
    NoteBuf nb;
    nb.append("expected ");
    self.ty_note(&nb, want);
    nb.append(", found ");
    self.ty_note(&nb, have);
    nb.append(tail);
    Node* x = self.node(n);
    self.err_owned(code, x.start, x.end, &nb);
}

<* `<what> needs <kinds>, found <T>`. *>
fn void Checker.needs(&self, uint n, String what, String kinds, Ty have)
{
    NoteBuf nb;
    nb.append(what);
    nb.append(" needs ");
    nb.append(kinds);
    nb.append(", found ");
    self.ty_note(&nb, have);
    Node* x = self.node(n);
    self.err_owned(TYPE_MISMATCH, x.start, x.end, &nb);
}

fn String Checker.name(&self, uint n) @inline => self.ast.name_of(n);
fn Span Checker.name_span(&self, uint n) @inline => self.node(n).name;

fn uint Checker.unparen(&self, uint n)
{
    while (n && self.node(n).kind == PAREN) n = self.node(n).first;
    return n;
}

// ---------------------------------------------------------------------------------------------------------------
// Declarations

fn Ty env_ty(Types* t, EnvField* f)
{
    switch (f.kind)
    {
        case BOOL:
        case I64:
        case F64:
        case STRING:
            return { f.kind, f.optional, 0 };
        case HANDLE:
            return { HANDLE, f.optional, t.intern_kind(f.handle_kind) };
        default:
            return TY_POISON;
    }
}

fn void Checker.declare(&self)
{
    Types* t = &self.out.types;
    t.intern_kind("image");
    t.intern_kind("icon");
    if (self.env)
    {
        foreach (k : self.env.handle_kinds) t.intern_kind(k);
        foreach (&r : self.env.records)
        {
            uint first = (uint)t.fields.len();
            foreach (&f : r.fields) t.fields.push({ .name = f.name, .ty = env_ty(t, f) });
            t.records.push({ .name = r.name, .first = first, .count = (uint)r.fields.len });
        }
    }
    uint injected = (uint)t.records.len();
    // Pass 1: record names (fields may only use scalars / handles, so names first gives UI2112 over UI2109).
    for (uint c = self.node(0).first; c && !self.stop(); c = self.node(c).next)
    {
        if (self.node(c).kind != RECORD) continue;
        String name = self.name(c);
        Span sp = self.name_span(c);
        if (try prev = t.find_record(name))
        {
            self.err_at(DUPLICATE_NAME, sp.start, sp.start + sp.len, "record");
            RecordInfo* p = t.records.get_ref(prev);
            if (p.node) self.related(self.node(p.node).name.start, self.node(p.node).name.start + self.node(p.node).name.len);
            continue;
        }
        if (t.records.len() == MAX_RECORDS) self.err_at(BUNDLE_CAP, sp.start, sp.start + sp.len, "records (4096)");
        t.records.push({ .name = name, .node = c });
    }
    // Fields.
    for (uint r = injected; r < t.records.len() && !self.stop(); r++)
    {
        uint rn = t.records[r].node;
        uint first = (uint)t.fields.len();
        uint count = 0;
        for (uint f = self.node(rn).first; f && !self.stop(); f = self.node(f).next)
        {
            if (self.node(f).kind != FIELD) continue;
            String fname = self.name(f);
            Span sp = self.name_span(f);
            bool dup = false;
            for (uint i = 0; i < count; i++)
            {
                if (t.fields[(sz)(first + i)].name == fname)
                {
                    self.err_at(DUPLICATE_NAME, sp.start, sp.start + sp.len, "field");
                    Span ps = self.name_span(t.fields[(sz)(first + i)].node);
                    self.related(ps.start, ps.start + ps.len);
                    dup = true;
                    break;
                }
            }
            if (dup) continue;
            Ty ft = self.node(f).first ? self.resolve_type(self.node(f).first) : TY_POISON;
            if (!ft.silent() && !(ft.is_scalar() || ft.kind == HANDLE))
            {
                self.err(BAD_TYPE, self.node(f).first, "record fields are scalars, optionals or handles");
                ft = TY_POISON;
            }
            if (count == MAX_FIELDS) self.err_at(BUNDLE_CAP, sp.start, sp.start + sp.len, "fields per record (256)");
            t.fields.push({ .name = fname, .node = f, .ty = ft });
            count++;
        }
        RecordInfo* ri = t.records.get_ref(r);
        ri.first = first;
        ri.count = count;
    }
    // Pass 2: value slots, events, content slots.
    uint content_slots = 0;
    for (uint c = self.node(0).first; c && !self.stop(); c = self.node(c).next)
    {
        Node* x = self.node(c);
        switch (x.kind)
        {
            case PROP:
            case STATE:
            case DERIVED:
                self.declare_slot(c);
            case EVENT_DECL:
                self.declare_event(c);
            case SLOT_DECL:
                content_slots++;
                if (content_slots == MAX_CONTENT_SLOTS + 1) self.err(BUNDLE_CAP, c, "content slots (64)");
            default:
                break;
        }
    }
}

fn void Checker.declare_slot(&self, uint c)
{
    Types* t = &self.out.types;
    Node* x = self.node(c);
    String name = self.name(c);
    Span sp = x.name;
    if (try prev = self.slot_map.get(name))
    {
        self.err_at(DUPLICATE_NAME, sp.start, sp.start + sp.len, "slot");
        Span ps = self.name_span(t.slots[prev].node);
        self.related(ps.start, ps.start + ps.len);
        return;
    }
    SlotKind kind = x.kind == PROP ? SlotKind.PROP : x.kind == STATE ? SlotKind.STATE : SlotKind.DERIVED;
    Ty ty = x.first && self.node(x.first).kind == TYPE ? self.resolve_type(x.first) : TY_POISON;
    if (kind == DERIVED && ty.is_list())
    {
        self.err(BAD_TYPE, x.first, "derived values cannot be lists");
        ty = TY_POISON;
    }
    if (t.slots.len() == MAX_SLOTS) self.err_at(BUNDLE_CAP, sp.start, sp.start + sp.len, "slots per component (16384)");
    self.slot_map.set(name, (uint)t.slots.len());
    t.slots.push({ .name = name, .node = c, .kind = kind, .ty = ty });
}

fn void Checker.declare_event(&self, uint c)
{
    Types* t = &self.out.types;
    String name = self.name(c);
    Span sp = self.name_span(c);
    if (try prev = t.find_event(name))
    {
        self.err_at(DUPLICATE_NAME, sp.start, sp.start + sp.len, "event");
        Span ps = self.name_span(t.events[prev].node);
        self.related(ps.start, ps.start + ps.len);
        return;
    }
    if (t.events.len() == MAX_EVENTS) self.err_at(BUNDLE_CAP, sp.start, sp.start + sp.len, "events per component (1024)");
    uint first = (uint)t.params.len();
    uint count = 0;
    for (uint p = self.node(c).first; p && !self.stop(); p = self.node(p).next)
    {
        if (self.node(p).kind != PARAM) continue;
        String pname = self.name(p);
        Span ps = self.name_span(p);
        bool dup = false;
        for (uint i = 0; i < count; i++)
        {
            if (t.params[(sz)(first + i)].name == pname)
            {
                self.err_at(DUPLICATE_NAME, ps.start, ps.start + ps.len, "parameter");
                dup = true;
                break;
            }
        }
        if (dup) continue;
        Ty pt = self.node(p).first ? self.resolve_type(self.node(p).first) : TY_POISON;
        if (!pt.silent() && !(pt.is_scalar() || pt.kind == HANDLE))
        {
            self.err(BAD_TYPE, self.node(p).first, "event arguments are scalars, optionals or handles");
            pt = TY_POISON;
        }
        if (count == MAX_EVENT_ARGS) self.err_at(BUNDLE_CAP, ps.start, ps.start + ps.len, "arguments per event (16)");
        t.params.push({ .name = pname, .node = p, .ty = pt });
        count++;
    }
    t.events.push({ .name = name, .node = c, .first = first, .count = count });
}

fn bool is_type_word(String s) => s == "bool" || s == "i64" || s == "f64" || s == "string" || s.starts_with("handle");

fn Ty Checker.resolve_type(&self, uint n)
{
    Types* t = &self.out.types;
    Node* x = self.node(n);
    bool opt = (x.flags & F_OPTIONAL) != 0;
    switch (x.type_kind)
    {
        case BOOL: return { BOOL, opt, 0 };
        case I64: return { I64, opt, 0 };
        case F64: return { F64, opt, 0 };
        case STRING: return { STRING, opt, 0 };
        case NAMED:
            if (try r = t.find_record(self.name(n))) return { RECORD, opt, r };
            self.err(UNKNOWN_TYPE, n);
            return TY_POISON;
        case HANDLE:
            String kind = self.ast.name2_of(n);
            foreach (i, k : t.handle_kinds) if (k == kind) return { HANDLE, opt, (uint)i };
            self.err(UNKNOWN_TYPE, n, "handle kind is image, icon or a plugin kind");
            return TY_POISON;
        case LIST:
        case MODEL:
            TyKind kind = x.type_kind == LIST ? TyKind.LIST : TyKind.MODEL;
            String arg = self.ast.name2_of(n);
            if (opt)
            {
                self.err(BAD_TYPE, n, "list and model types cannot be optional");
                return TY_POISON;
            }
            if (try r = t.find_record(arg)) return { kind, false, r };
            if (is_type_word(arg))
            {
                self.err(BAD_TYPE, n, "list and model elements are records");
                return TY_POISON;
            }
            self.err(UNKNOWN_TYPE, n);
            return TY_POISON;
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Code units

fn uint Checker.begin_unit(&self, CodeKind kind, uint node, uint first = 0, uint last = 0)
{
    self.unit_errors = self.diags.errors();
    self.cur_unit = (uint)self.out.units.len();
    self.out.units.push({ .node = node, .first = first, .last = last, .kind = kind });
    return (uint)self.out.units.len() - 1;
}

fn bool Checker.unit_bad(&self) @inline => self.diags.errors() != self.unit_errors || self.stop();

fn void Checker.end_unit(&self, uint u)
{
    CodeUnit* cu = self.out.units.get_ref(u);
    if (self.unit_bad())
    {
        cu.poisoned = true;
        return;
    }
    // Fold.
    switch (cu.kind)
    {
        case HANDLER:
            self.fold_stmts(self.node(cu.node).first);
        case TEXT:
            self.fold_run(cu.first, cu.last);
        case ATTR:
            if (cu.first)
            {
                self.fold_run(cu.first, cu.last);
            }
            else
            {
                self.fold_top(cu.node);
            }
        default:
            self.fold_top(cu.node);
    }
    cu = self.out.units.get_ref(u);
    if (cu.kind == DEFAULT && !self.unit_bad()) self.fold_default_optional(cu);
    if (self.unit_bad())
    {
        cu.poisoned = true;
        return;
    }
    // Cost.
    Cost c;
    uint start;
    uint end;
    switch (cu.kind)
    {
        case HANDLER:
            c = self.cost_stmts(self.node(cu.node).first);
            c.instrs++;   // END
            start = self.node(cu.node).start;
            end = self.node(cu.node).end;
        default:
            if (cu.first)
            {
                c = self.cost_run(cu.first, cu.last);
                start = self.node(cu.first).start;
                end = self.node(cu.last).end;
            }
            else
            {
                c = self.cost(cu.node, 0);
                start = self.node(cu.node).start;
                end = self.node(cu.node).end;
            }
            c.instrs++;   // RET
    }
    if (self.unit_bad())
    {
        cu.poisoned = true;
        return;
    }
    cu.instrs = c.instrs;
    cu.max_stack = c.stack;
    NodeInfo* ri = self.info(cu.node);
    if (!cu.first && cu.kind != HANDLER && (ri.flags & NI_FOLDED))
    {
        cu.folded = true;
        cu.value = self.out.consts[ri.konst];
    }
    if (c.instrs > MAX_CODE_INSTRS || c.stack > MAX_CODE_STACK)
    {
        NoteBuf nb;
        nb.append_uint(c.instrs);
        nb.append(" instructions, stack ");
        nb.append_uint(c.stack);
        nb.append(" (limits 4096 / 64)");
        self.err_owned(CODE_TOO_LARGE, start, end, &nb);
        cu.poisoned = true;
    }
}

fn void Checker.expr_unit(&self, CodeKind kind, uint expr, Ty want, bool wrap_ok)
{
    if (!expr) return;
    uint u = self.begin_unit(kind, expr);
    Ty t = self.expr(expr, want.kind == NONE ? NO_HINT : want, 0);
    if (want.kind != NONE)
    {
        self.coerce(expr, t, want, wrap_ok);
        t = want;
    }
    else
    {
        self.root_value(expr, t);
    }
    self.out.units.get_ref(u).ty = t;
    if (kind == DEFAULT && !self.unit_bad() && !self.closed(expr, 0))
    {
        self.err(DEFAULT_NOT_CONST, expr);
    }
    self.end_unit(u);
}

<* A unit result that is not a plain value: lists / models only in @foreach, len, empty. *>
fn void Checker.root_value(&self, uint n, Ty t)
{
    if (t.is_list()) self.err(TYPE_MISMATCH, n, "list values are only allowed in @foreach, len() and empty()");
}

fn void Checker.decl_units(&self)
{
    Types* t = &self.out.types;
    foreach (&s : t.slots)
    {
        if (self.stop()) return;
        Node* x = self.node(s.node);
        if (!x.first) continue;
        uint value = self.node(x.first).next;
        if (!value) continue;
        Ty want = s.ty.silent() ? TY_POISON : s.ty;
        self.expr_unit(s.kind == DERIVED ? CodeKind.DERIVED : CodeKind.DEFAULT, value, want, true);
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Template walk: units for attribute expressions / interpolation runs / directives / @if conditions / handlers.

fn void Checker.content(&self, uint parent, uint depth)
{
    if (depth > MAX_AST_DEPTH) return;
    uint c = self.node(parent).first;
    while (c && !self.stop())
    {
        Node* x = self.node(c);
        switch (x.kind)
        {
            case TEXT:
            case INTERP:
                uint first = c;
                uint last = c;
                bool has_interp = false;
                while (c && (self.node(c).kind == TEXT || self.node(c).kind == INTERP))
                {
                    if (self.node(c).kind == INTERP) has_interp = true;
                    last = c;
                    c = self.node(c).next;
                }
                if (has_interp) self.text_run(TEXT, parent, first, last);
                continue;
            case ELEMENT:
                self.element(c, depth + 1);
            case IF:
                for (uint k = x.first; k && !self.stop(); k = self.node(k).next)
                {
                    if (self.node(k).kind == BLOCK)
                    {
                        self.content(k, depth + 2);
                    }
                    else
                    {
                        self.expr_unit(IF, k, TY_BOOL, false);
                    }
                }
            case FOREACH:
                self.foreach_block(c, depth + 1);
            default:
                break;
        }
        c = self.node(c).next;
    }
}

fn void Checker.element(&self, uint e, uint depth)
{
    String tag = self.name(e);
    for (uint a = self.node(e).first; a && !self.stop(); a = self.node(a).next)
    {
        Node* x = self.node(a);
        switch (x.kind)
        {
            case ATTR:
                if (x.attr_value == EXPR) self.expr_unit(ATTR, x.first, NO_HINT, false);
                if (x.attr_value == INTERP && x.first) self.text_run(ATTR, a, x.first, x.last);
            case ATTR_CLASS:
                self.expr_unit(CLASS, x.first, TY_BOOL, false);
            case ATTR_STYLE:
                self.expr_unit(STYLE, x.first, TY_F64, false);
            case ATTR_ON:
                self.handler(a, tag);
            default:
                break;
        }
    }
    self.content(e, depth);
}

fn void Checker.foreach_block(&self, uint n, uint depth)
{
    Node* f = self.node(n);
    self.foreach_depth++;
    defer self.foreach_depth--;
    if (self.foreach_depth > MAX_FOREACH_DEPTH && !self.foreach_reported)
    {
        self.foreach_reported = true;
        self.err_at(FOREACH_TOO_DEEP, f.start, f.name.start + f.name.len);
    }
    Types* t = &self.out.types;
    String row_name = self.name(n);
    String src = self.ast.name2_of(n);
    Ty row = TY_POISON;
    if (try s = self.slot_map.get(src))
    {
        Ty st = t.slots[s].ty;
        self.sym(n, SLOT, s);
        self.set(n, st);
        if (st.is_list())
        {
            row = { RECORD, false, st.ref };
        }
        else if (!st.silent())
        {
            self.needs(n, "@foreach", "list<R> or model<R>", st);
        }
    }
    else
    {
        self.err_at(UNKNOWN_NAME, f.name2.start, f.name2.start + f.name2.len);
    }
    // Shadowing (H6).
    bool shadow = false;
    if (try s = self.slot_map.get(row_name))
    {
        self.err_at(DUPLICATE_NAME, f.name.start, f.name.start + f.name.len, "row variable shadows a slot");
        Span ps = self.name_span(t.slots[s].node);
        self.related(ps.start, ps.start + ps.len);
        shadow = true;
    }
    foreach (&r : self.rows)
    {
        if (!shadow && r.name == row_name)
        {
            self.err_at(DUPLICATE_NAME, f.name.start, f.name.start + f.name.len, "row variable shadows an outer row");
            Span ps = self.name_span(r.node);
            self.related(ps.start, ps.start + ps.len);
            shadow = true;
        }
    }
    self.rows.push({ .name = row_name, .node = n, .ty = row });
    defer (void)self.rows.pop();
    uint block = f.last;
    if (f.first && f.first != block && !self.stop()) self.expr(f.first, NO_HINT, 0);   // key path (rules: FW-C3)
    if (block && self.node(block).kind == BLOCK) self.content(block, depth + 1);
}

// ---------------------------------------------------------------------------------------------------------------
// Interpolation runs (H7): parts = TEXT literals + INTERP conversions, left-folded with CAT.

fn void Checker.text_run(&self, CodeKind kind, uint holder, uint first, uint last)
{
    uint u = self.begin_unit(kind, holder, first, last);
    for (uint p = first; p && !self.stop(); p = self.node(p).next)
    {
        if (self.node(p).kind == INTERP) self.interp_part(p);
        if (p == last) break;
    }
    self.out.units.get_ref(u).ty = TY_STRING;
    self.end_unit(u);
}

fn void Checker.interp_part(&self, uint p)
{
    Node* x = self.node(p);
    uint e = x.first;
    self.set(p, TY_STRING);
    if (!e) return;
    if (x.flags & F_HAS_FMT)
    {
        NumSpec? spec = parse_num_spec(self.ast.text_of(p));
        if (catch err = spec)
        {
            // FW-C1 accepts a wider spec shape (UI1030 covers syntax only); the bundle grammar is the authority.
            self.err(FORMAT_MISMATCH, p, "spec is d ,d x X 0Nd .Nf or .N% (N <= 64, no leading zero)");
            self.expr(e, NO_HINT, 0);
            return;
        }
        Ty want = spec.is_float() ? TY_F64 : TY_I64;
        Ty t = self.expr(e, want, 0);
        if (self.fmt_fits(e, t, want, self.ast.text_of(p))) self.sym(p, CONV, spec.is_float() ? Conv.FMT_F.ordinal : Conv.FMT_I.ordinal);
        return;
    }
    Ty t = self.expr(e, NO_HINT, 0);
    Conv? conv = self.str_conv(e, t, "interpolation");
    if (try conv) self.sym(p, CONV, conv.ordinal);
}

fn bool Checker.fmt_fits(&self, uint e, Ty t, Ty want, String spec)
{
    if (t.silent()) return false;
    if (t.optional && t.same_base(want))
    {
        self.mismatch(OPTIONAL_AS_VALUE, e, want, t);
        return false;
    }
    if (!t.eq(want))
    {
        NoteBuf nb;
        nb.append("spec '");
        nb.append(spec);
        nb.append("' needs ");
        self.ty_note(&nb, want);
        nb.append(", found ");
        self.ty_note(&nb, t);
        Node* x = self.node(e);
        self.err_owned(FORMAT_MISMATCH, x.start, x.end, &nb);
        return false;
    }
    return true;
}

<* Conversion for `str(x)` / bare interpolation (H7): bool / i64 / f64 / string; optional -> UI2104; else UI2101. *>
fn Conv? Checker.str_conv(&self, uint e, Ty t, String what)
{
    if (t.silent()) return NO_SUCH~;
    if (t.optional && t.is_scalar())
    {
        NoteBuf nb;
        nb.append(what);
        nb.append(" of an optional; use ?? or has()");
        Node* x = self.node(e);
        self.err_owned(OPTIONAL_AS_VALUE, x.start, x.end, &nb);
        return NO_SUCH~;
    }
    switch (t.optional ? TyKind.POISON : t.kind)
    {
        case BOOL: return Conv.STR_B;
        case I64: return Conv.STR_I;
        case F64: return Conv.STR_F;
        case STRING: return Conv.STR_S;
        default:
            self.needs(e, what, "bool, i64, f64 or string", t);
            return NO_SUCH~;
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Handlers (H1): component-local statements; the whole handler is one code unit (C10).

fn void Checker.handler(&self, uint on, String tag)
{
    uint list = self.node(on).first;
    if (!list || self.node(list).kind != STMTS) return;
    uint u = self.begin_unit(HANDLER, on);
    self.in_handler = true;
    self.tag = tag;
    self.event = self.name(on);
    self.stmts(list, 0);
    self.in_handler = false;
    self.end_unit(u);
}

fn void Checker.stmts(&self, uint list, uint depth)
{
    if (depth > MAX_AST_DEPTH) return;
    for (uint s = self.node(list).first; s && !self.stop(); s = self.node(s).next)
    {
        Node* x = self.node(s);
        switch (x.kind)
        {
            case ASSIGN: self.assign(s);
            case EMIT: self.emit(s);
            case STMT_IF:
                uint cond = x.first;
                if (!cond) break;
                Ty t = self.expr(cond, TY_BOOL, 0);
                self.coerce(cond, t, TY_BOOL, false);
                for (uint k = self.node(cond).next; k; k = self.node(k).next)
                {
                    if (self.node(k).kind == STMTS) self.stmts(k, depth + 1);
                }
            default:
                break;
        }
    }
}

fn void Checker.assign(&self, uint s)
{
    Node* x = self.node(s);
    String name = self.name(s);
    uint value = x.first;
    uint ts = x.name.start;
    uint te = x.name.start + x.name.len;
    foreach (&r : self.rows)
    {
        if (r.name == name)
        {
            self.err_at(READONLY_TARGET, ts, te, "rows are read-only (D7)");
            if (value) self.expr(value, NO_HINT, 0);
            return;
        }
    }
    uint? slot = self.slot_map.get(name);
    if (catch err = slot)
    {
        self.err_at(UNKNOWN_NAME, ts, te);
        if (value) self.expr(value, NO_HINT, 0);
        return;
    }
    SlotInfo* si = self.out.types.slots.get_ref(slot);
    self.sym(s, SLOT, slot);
    self.set(s, si.ty);
    if (si.kind != STATE)
    {
        self.err_at(READONLY_TARGET, ts, te, si.kind == PROP ? "target is a @prop" : "target is a @derived value");
        if (value) self.expr(value, si.ty.is_list() ? NO_HINT : si.ty, 0);
        return;
    }
    if (si.ty.is_list())
    {
        self.err_at(BAD_ASSIGN_TARGET, ts, te, "list and model slots cannot be assigned");
        if (value) self.expr(value, NO_HINT, 0);
        return;
    }
    if (!value) return;
    Ty t = self.expr(value, si.ty, 0);
    self.coerce(value, t, si.ty, true);
}

fn void Checker.emit(&self, uint s)
{
    Node* x = self.node(s);
    Types* types = &self.out.types;
    String name = self.name(s);
    uint ns = x.name.start;
    uint ne = x.name.start + x.name.len;
    uint argc = self.ast.child_count(s);
    uint? ev = types.find_event(name);
    if (catch err = ev)
    {
        self.err_at(BAD_EMIT, ns, ne, "unknown event");
        for (uint a = x.first; a; a = self.node(a).next) self.expr(a, NO_HINT, 0);
        return;
    }
    EventInfo* ei = types.events.get_ref(ev);
    self.sym(s, NONE, ev);
    if (argc != ei.count)
    {
        NoteBuf nb;
        nb.append("event takes ");
        nb.append_uint(ei.count);
        nb.append(" argument(s), found ");
        nb.append_uint(argc);
        self.err_owned(BAD_EMIT, ns, ne, &nb);
        for (uint a = x.first; a; a = self.node(a).next) self.expr(a, NO_HINT, 0);
        return;
    }
    uint i = 0;
    for (uint a = x.first; a; a = self.node(a).next)
    {
        Ty want = types.params[(sz)(ei.first + i)].ty;
        Ty t = self.expr(a, want, 0);
        self.coerce(a, t, want, true);
        i++;
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Expressions. Bidirectional: `hint` is the context type (NO_HINT = none). Integer literals adapt to an f64 context
// (D27); `none` takes an optional type from its context. Pair rule: of two operands, a context-dependent one (integer
// literal or none, also under parens / unary minus / arithmetic of such) is checked after the other, against its type.

fn bool Checker.coerce(&self, uint n, Ty have, Ty want, bool wrap_ok)
{
    if (have.silent() || want.silent()) return true;
    if (have.eq(want)) return true;
    if (want.optional && !have.optional && have.same_base(want) && wrap_ok)
    {
        self.flag(n, NI_WRAP);
        return true;
    }
    if (have.optional && !want.optional && have.same_base(want))
    {
        self.mismatch(OPTIONAL_AS_VALUE, n, want, have, "; use ?? or has()");
        return false;
    }
    self.mismatch(TYPE_MISMATCH, n, want, have);
    return false;
}

fn bool Checker.ctx_dep(&self, uint n, uint depth = 0)
{
    if (!n || depth > MAX_AST_DEPTH) return false;
    Node* x = self.node(n);
    switch (x.kind)
    {
        case LIT_INT:
        case LIT_NONE:
            return true;
        case PAREN:
            return self.ctx_dep(x.first, depth + 1);
        case UNARY:
            return x.op == NEG && self.ctx_dep(x.first, depth + 1);
        case BINARY:
            switch (x.op)
            {
                case ADD:
                case SUB:
                case MUL:
                case DIV:
                case MOD:
                    return self.ctx_dep(x.first, depth + 1) && self.ctx_dep(self.node(x.first).next, depth + 1);
                default:
                    return false;
            }
        case TERNARY:
            uint a = self.node(x.first).next;
            return a && self.ctx_dep(a, depth + 1) && self.ctx_dep(self.node(a).next, depth + 1);
        default:
            return false;
    }
}

fn void Checker.pair(&self, uint a, uint b, Ty hint, Ty* ta, Ty* tb, uint depth)
{
    if (self.ctx_dep(a) && !self.ctx_dep(b))
    {
        *tb = self.expr(b, hint, depth);
        *ta = self.expr(a, *tb, depth);
        return;
    }
    *ta = self.expr(a, hint, depth);
    *tb = self.expr(b, ta.kind == NONE ? hint : *ta, depth);
}

<* Plain value of kind `kind` required (builtin arguments, operators). Reports UI2104 / UI2101. *>
fn bool Checker.need(&self, uint n, Ty t, TyKind kind, String what)
{
    if (t.silent()) return false;
    if (t.kind == kind && !t.optional) return true;
    if (t.kind == kind)
    {
        self.mismatch(OPTIONAL_AS_VALUE, n, { kind, false, 0 }, t, "; use ?? or has()");
        return false;
    }
    self.needs(n, what, kind.label, t);
    return false;
}

fn Ty Checker.expr(&self, uint n, Ty hint, uint depth)
{
    if (!n) return TY_POISON;
    if (depth > MAX_AST_DEPTH)
    {
        self.too_deep(n, "checker depth guard (256): type");
        return self.set(n, TY_POISON);
    }
    Node* x = self.node(n);
    switch (x.kind)
    {
        case LIT_BOOL:
            return self.set(n, TY_BOOL);
        case LIT_INT:
            if (hint.kind == F64)
            {
                self.flag(n, NI_ADAPT);
                return self.set(n, TY_F64);
            }
            return self.set(n, TY_I64);
        case LIT_FLOAT:
            double v;
            if (!parse_float_literal(self.name(n), &v))
            {
                self.err(INVALID_NUMBER, n, "float literal is not finite");
                return self.set(n, TY_POISON);
            }
            return self.set(n, TY_F64);
        case LIT_STRING:
            return self.set(n, TY_STRING);
        case LIT_NONE:
            if (hint.kind == NONE)
            {
                self.err(UNTYPED_NONE, n);
                return self.set(n, TY_POISON);
            }
            if (hint.silent()) return self.set(n, TY_POISON);
            return self.set(n, hint.opt());
        case PAREN:
            return self.set(n, self.expr(x.first, hint, depth + 1));
        case IDENT:
            return self.ident(n);
        case EVENT_REF:
            if (!self.in_handler)
            {
                self.err(EVENT_OUTSIDE_HANDLER, n);
            }
            else
            {
                self.err(TYPE_MISMATCH, n, "use event.<argument>");
            }
            return self.set(n, TY_POISON);
        case MEMBER:
        case OPT_MEMBER:
            return self.member(n, depth);
        case CALL:
            return self.call(n, hint, depth);
        case UNARY:
            return self.unary(n, hint, depth);
        case BINARY:
            return self.binary(n, hint, depth);
        case TERNARY:
            return self.ternary(n, hint, depth);
        default:
            return self.set(n, TY_POISON);
    }
}

fn Ty Checker.ident(&self, uint n)
{
    String name = self.name(n);
    for (sz i = self.rows.len(); i > 0; i--)
    {
        RowVar* r = self.rows.get_ref(i - 1);
        if (r.name == name)
        {
            self.sym(n, ROW, (uint)(i - 1));
            return self.set(n, r.ty);
        }
    }
    if (try s = self.slot_map.get(name))
    {
        self.sym(n, SLOT, s);
        return self.set(n, self.out.types.slots[s].ty);
    }
    self.err(UNKNOWN_NAME, n);
    return self.set(n, TY_POISON);
}

fn Ty Checker.member(&self, uint n, uint depth)
{
    Node* x = self.node(n);
    uint obj = x.first;
    String field = self.name(n);
    uint fs = x.name.start;
    uint fe = x.name.start + x.name.len;
    if (obj && self.node(obj).kind == EVENT_REF && x.kind == MEMBER) return self.event_arg(n, obj, field);
    Ty o = self.expr(obj, NO_HINT, depth + 1);
    if (o.silent()) return self.set(n, o);
    if (o.kind != RECORD)
    {
        NoteBuf nb;
        self.ty_note(&nb, o);
        nb.append(" has no fields");
        self.err_owned(TYPE_MISMATCH, x.start, x.end, &nb);
        return self.set(n, TY_POISON);
    }
    if (x.kind == MEMBER && o.optional)
    {
        self.err(OPTIONAL_AS_VALUE, obj, "use ?. or ??");
        return self.set(n, TY_POISON);
    }
    if (x.kind == OPT_MEMBER && !o.optional)
    {
        self.err(TYPE_MISMATCH, obj, "?. needs an optional record; use .");
        return self.set(n, TY_POISON);
    }
    Types* t = &self.out.types;
    uint? idx = t.find_field(o.ref, field);
    if (catch err = idx)
    {
        NoteBuf nb;
        nb.append("record ");
        nb.append(t.records[o.ref].name);
        nb.append(" has no field '");
        nb.append(field);
        nb.append("'");
        self.err_owned(UNKNOWN_FIELD, fs, fe, &nb);
        return self.set(n, TY_POISON);
    }
    Ty ft = t.fields[(sz)(t.records[o.ref].first + idx)].ty;
    if (x.kind == OPT_MEMBER) ft = ft.opt();
    self.sym(n, FIELD, idx);
    return self.set(n, ft);
}

fn Ty value_kind_ty(vocab::ValueKind k, bool optional)
{
    switch (k)
    {
        case BOOL: return { BOOL, optional, 0 };
        case I64: return { I64, optional, 0 };
        case F64: return { F64, optional, 0 };
        case STRING: return { STRING, optional, 0 };
        default: return TY_UNKNOWN;
    }
}

<* `event.<arg>` (H1): built-in element events from the vocab; component events through Env.event_arg, else
   UNKNOWN (silent; FW-C3 types child-component events). *>
fn Ty Checker.event_arg(&self, uint n, uint obj, String field)
{
    if (!self.in_handler)
    {
        self.err(EVENT_OUTSIDE_HANDLER, obj);
        return self.set(n, TY_POISON);
    }
    Node* x = self.node(n);
    if (try el = vocab::find(Table.ELEMENT, self.tag))
    {
        uint? ev = vocab::find(Table.EVENT, self.event);
        if (catch err = ev) return self.set(n, TY_UNKNOWN);
        if (!vocab::element_has_event(el, ev)) return self.set(n, TY_UNKNOWN);
        uint first = vocab::EVENT_ARG_FIRST[ev];
        for (uint i = 0; i < vocab::EVENT_ARG_COUNT[ev]; i++)
        {
            if (vocab::EVENT_ARG_NAMES[first + i] == field)
            {
                self.sym(n, ARG, i);
                return self.set(n, value_kind_ty(vocab::EVENT_ARG_KIND[first + i], vocab::EVENT_ARG_OPTIONAL[first + i]));
            }
        }
        NoteBuf nb;
        nb.append("event '");
        nb.append(self.event);
        nb.append("' has no argument '");
        nb.append(field);
        nb.append("'");
        self.err_owned(UNKNOWN_FIELD, x.name.start, x.name.start + x.name.len, &nb);
        return self.set(n, TY_POISON);
    }
    if (self.env && self.env.event_arg)
    {
        EnvField f;
        uint index;
        if (self.env.event_arg(self.env.ctx, self.tag, self.event, field, &f, &index))
        {
            self.sym(n, ARG, index);
            return self.set(n, env_ty(&self.out.types, &f));
        }
    }
    return self.set(n, TY_UNKNOWN);
}

fn Ty Checker.unary(&self, uint n, Ty hint, uint depth)
{
    Node* x = self.node(n);
    if (x.op == NOT)
    {
        Ty t = self.expr(x.first, TY_BOOL, depth + 1);
        if (!self.need(x.first, t, BOOL, "'!'")) return self.set(n, t.silent() ? t : TY_POISON);
        return self.set(n, TY_BOOL);
    }
    Ty t = self.expr(x.first, hint.kind == NONE ? NO_HINT : hint.base(), depth + 1);
    if (t.silent()) return self.set(n, t);
    if (t.is_numeric() && !t.optional) return self.set(n, t);
    if (t.is_numeric())
    {
        self.mismatch(OPTIONAL_AS_VALUE, x.first, t.base(), t, "; use ?? or has()");
    }
    else
    {
        self.needs(x.first, "unary '-'", "i64 or f64", t);
    }
    return self.set(n, TY_POISON);
}

fn Ty Checker.binary(&self, uint n, Ty hint, uint depth)
{
    Node* x = self.node(n);
    uint l = x.first;
    uint r = l ? self.node(l).next : 0;
    if (!l || !r) return self.set(n, TY_POISON);
    Ty tl;
    Ty tr;
    switch (x.op)
    {
        case AND:
        case OR:
            tl = self.expr(l, TY_BOOL, depth + 1);
            tr = self.expr(r, TY_BOOL, depth + 1);
            bool ok = self.need(l, tl, BOOL, x.op == AND ? "'&&'" : "'||'");
            ok = self.need(r, tr, BOOL, x.op == AND ? "'&&'" : "'||'") && ok;
            return self.set(n, ok || tl.silent() || tr.silent() ? TY_BOOL : TY_POISON);
        case COALESCE:
            return self.coalesce(n, l, r, hint, depth);
        case EQ:
        case NE:
            self.pair(l, r, NO_HINT, &tl, &tr, depth + 1);
            return self.equality(n, l, tl, r, tr);
        case LT:
        case LE:
        case GT:
        case GE:
            self.pair(l, r, NO_HINT, &tl, &tr, depth + 1);
            Ty t = self.numeric_pair(n, l, tl, r, tr, false);
            return self.set(n, t.kind == POISON ? TY_POISON : TY_BOOL);
        default:
            Ty h = hint.kind == NONE || hint.silent() ? NO_HINT : hint.base();
            self.pair(l, r, h, &tl, &tr, depth + 1);
            return self.set(n, self.numeric_pair(n, l, tl, r, tr, x.op == ADD));
    }
}

<* Arithmetic / ordering operands: both i64 or both f64 (or both string for `+`). Result = operand type. *>
fn Ty Checker.numeric_pair(&self, uint n, uint l, Ty tl, uint r, Ty tr, bool strings)
{
    if (tl.silent() || tr.silent()) return TY_UNKNOWN;
    bool ok_l = tl.is_numeric() || (strings && tl.kind == STRING);
    bool ok_r = tr.is_numeric() || (strings && tr.kind == STRING);
    if (ok_l && tl.optional)
    {
        self.mismatch(OPTIONAL_AS_VALUE, l, tl.base(), tl, "; use ?? or has()");
        return TY_POISON;
    }
    if (ok_r && tr.optional)
    {
        self.mismatch(OPTIONAL_AS_VALUE, r, tr.base(), tr, "; use ?? or has()");
        return TY_POISON;
    }
    Node* x = self.node(n);
    if (ok_l && ok_r && tl.kind == tr.kind) return tl;
    NoteBuf nb;
    nb.append("operator '");
    nb.append(x.op.label);
    nb.append(strings ? "' needs two i64, two f64 or two strings, found " : "' needs two i64 or two f64, found ");
    self.ty_note(&nb, tl);
    nb.append(" and ");
    self.ty_note(&nb, tr);
    self.err_owned(TYPE_MISMATCH, x.start, x.end, &nb);
    return TY_POISON;
}

fn bool equatable(Ty t) => t.is_scalar() || t.kind == HANDLE;

<* `==` / `!=` (C4): same type; `T? == T` wraps the plain side (C2). Records, lists, models -> UI2101. *>
fn Ty Checker.equality(&self, uint n, uint l, Ty tl, uint r, Ty tr)
{
    if (tl.silent() || tr.silent()) return self.set(n, TY_BOOL);
    Node* x = self.node(n);
    if (!equatable(tl) || !equatable(tr))
    {
        NoteBuf nb;
        nb.append("cannot compare ");
        self.ty_note(&nb, equatable(tl) ? tr : tl);
        nb.append(" values; compare fields");
        self.err_owned(TYPE_MISMATCH, x.start, x.end, &nb);
        return self.set(n, TY_BOOL);
    }
    if (!tl.same_base(tr))
    {
        NoteBuf nb;
        nb.append("cannot compare ");
        self.ty_note(&nb, tl);
        nb.append(" with ");
        self.ty_note(&nb, tr);
        self.err_owned(TYPE_MISMATCH, x.start, x.end, &nb);
        return self.set(n, TY_BOOL);
    }
    if (tl.optional && !tr.optional) self.flag(r, NI_WRAP);
    if (tr.optional && !tl.optional) self.flag(l, NI_WRAP);
    return self.set(n, TY_BOOL);
}

<* `a ?? b` (C3): left T?, right plain T, result T. *>
fn Ty Checker.coalesce(&self, uint n, uint l, uint r, Ty hint, uint depth)
{
    Ty tl;
    Ty tr;
    Ty h = hint.kind == NONE || hint.silent() ? NO_HINT : hint.base();
    if (self.ctx_dep(l) && !self.ctx_dep(r))
    {
        tr = self.expr(r, h, depth + 1);
        tl = self.expr(l, tr.kind == NONE || tr.silent() ? tr : tr.opt(), depth + 1);
    }
    else
    {
        tl = self.expr(l, h.kind == NONE ? NO_HINT : h.opt(), depth + 1);
        tr = self.expr(r, tl.silent() ? h : tl.base(), depth + 1);
    }
    if (tl.silent()) return self.set(n, tr.silent() || tr.optional ? TY_POISON : tr);
    if (!tl.optional)
    {
        self.err(TYPE_MISMATCH, l, "'??' needs an optional left side");
        return self.set(n, TY_POISON);
    }
    if (tr.silent()) return self.set(n, tl.base());
    if (tr.optional)
    {
        self.err(TYPE_MISMATCH, r, "right side of '??' must be a plain value (C3)");
        return self.set(n, TY_POISON);
    }
    if (!self.coerce(r, tr, tl.base(), false)) return self.set(n, TY_POISON);
    return self.set(n, tl.base());
}

fn Ty Checker.ternary(&self, uint n, Ty hint, uint depth)
{
    Node* x = self.node(n);
    uint c = x.first;
    uint a = c ? self.node(c).next : 0;
    uint b = a ? self.node(a).next : 0;
    if (!c || !a || !b) return self.set(n, TY_POISON);
    Ty tc = self.expr(c, TY_BOOL, depth + 1);
    self.need(c, tc, BOOL, "condition");
    Ty ta;
    Ty tb;
    self.pair(a, b, hint, &ta, &tb, depth + 1);
    if (ta.silent() || tb.silent()) return self.set(n, TY_POISON);
    if (ta.is_list() || tb.is_list())
    {
        self.err(TYPE_MISMATCH, n, "list values are only allowed in @foreach, len() and empty()");
        return self.set(n, TY_POISON);
    }
    if (ta.eq(tb)) return self.set(n, ta);
    if (ta.same_base(tb))
    {
        self.flag(ta.optional ? b : a, NI_WRAP);
        return self.set(n, ta.opt());
    }
    NoteBuf nb;
    nb.append("branches differ: ");
    self.ty_note(&nb, ta);
    nb.append(" and ");
    self.ty_note(&nb, tb);
    self.err_owned(TYPE_MISMATCH, x.start, x.end, &nb);
    return self.set(n, TY_POISON);
}

// ---------------------------------------------------------------------------------------------------------------
// Builtin calls (builtins.c3 names; C1, C5-C7, H8).

fn Ty Checker.call(&self, uint n, Ty hint, uint depth)
{
    Node* x = self.node(n);
    String name = self.name(n);
    uint argc = self.ast.child_count(n);
    uint[3] a;
    uint k = 0;
    for (uint c = x.first; c && k < 3; c = self.node(c).next) a[k++] = c;
    Fn? f = find_fn(name);
    if (catch err = f)
    {
        self.err_at(UNKNOWN_BUILTIN, x.name.start, x.name.start + x.name.len, "unknown builtin");
        for (uint c = x.first; c; c = self.node(c).next) self.expr(c, NO_HINT, depth + 1);
        return self.set(n, TY_POISON);
    }
    if (argc != f.arity)
    {
        NoteBuf nb;
        nb.append("'");
        nb.append(f.name);
        nb.append("' takes ");
        nb.append_uint(f.arity);
        nb.append(" argument(s), found ");
        nb.append_uint(argc);
        self.err_owned(UNKNOWN_BUILTIN, x.name.start, x.name.start + x.name.len, &nb);
        for (uint c = x.first; c; c = self.node(c).next) self.expr(c, NO_HINT, depth + 1);
        return self.set(n, TY_POISON);
    }
    Ty h = hint.kind == NONE || hint.silent() ? NO_HINT : hint.base();
    switch (f)
    {
        case MIN:
        case MAX:
        case CLAMP:
        case ABS:
            Ty t = self.same_numeric(n, a[:argc], h, f.name, depth + 1);
            if (t.kind == POISON) return self.set(n, TY_POISON);
            bool fl = t.kind == F64;
            ushort id;
            switch (f)
            {
                case MIN: id = fl ? vocab::BUILTIN_MIN_F : vocab::BUILTIN_MIN_I;
                case MAX: id = fl ? vocab::BUILTIN_MAX_F : vocab::BUILTIN_MAX_I;
                case CLAMP: id = fl ? vocab::BUILTIN_CLAMP_F : vocab::BUILTIN_CLAMP_I;
                default: id = fl ? vocab::BUILTIN_ABS_F : vocab::BUILTIN_ABS_I;
            }
            self.sym(n, BUILTIN, id);
            return self.set(n, t);
        case ROUND:
        case FLOOR:
        case CEIL:
            Ty t = self.expr(a[0], TY_F64, depth + 1);
            if (t.kind == I64 && !t.optional)
            {
                NoteBuf nb;
                nb.append(f.name);
                nb.append("() needs f64, found i64; write ");
                nb.append(f.name);
                nb.append("(f64(x)) (C6)");
                Node* y = self.node(a[0]);
                self.err_owned(TYPE_MISMATCH, y.start, y.end, &nb);
                return self.set(n, TY_POISON);
            }
            if (!self.need(a[0], t, F64, f.name)) return self.set(n, TY_POISON);
            self.sym(n, BUILTIN, f == ROUND ? vocab::BUILTIN_ROUND_F : f == FLOOR ? vocab::BUILTIN_FLOOR_F : vocab::BUILTIN_CEIL_F);
            return self.set(n, TY_F64);
        case LEN:
        case EMPTY:
            Ty t = self.expr(a[0], NO_HINT, depth + 1);
            Ty result = f == LEN ? TY_I64 : TY_BOOL;
            if (t.silent()) return self.set(n, TY_POISON);
            if (t.is_list())
            {
                uint bare = self.unparen(a[0]);
                if (self.node(bare).kind != IDENT)
                {
                    self.err(TYPE_MISMATCH, a[0], "list argument must be a slot name");
                    return self.set(n, TY_POISON);
                }
                self.sym(n, BUILTIN, f == LEN ? vocab::BUILTIN_LEN_L : vocab::BUILTIN_EMPTY_L);
                return self.set(n, result);
            }
            if (t.kind == STRING && t.optional)
            {
                self.mismatch(OPTIONAL_AS_VALUE, a[0], TY_STRING, t, "; use ?? or has()");
                return self.set(n, TY_POISON);
            }
            if (t.kind != STRING)
            {
                self.needs(a[0], f.name, "string, list or model", t);
                return self.set(n, TY_POISON);
            }
            self.sym(n, BUILTIN, f == LEN ? vocab::BUILTIN_LEN_S : vocab::BUILTIN_EMPTY_S);
            return self.set(n, result);
        case TRIM:
            Ty t = self.expr(a[0], TY_STRING, depth + 1);
            if (!self.need(a[0], t, STRING, "trim")) return self.set(n, TY_POISON);
            self.sym(n, BUILTIN, vocab::BUILTIN_TRIM);
            return self.set(n, TY_STRING);
        case CONTAINS:
        case STARTS_WITH:
        case ENDS_WITH:
            Ty t0 = self.expr(a[0], TY_STRING, depth + 1);
            Ty t1 = self.expr(a[1], TY_STRING, depth + 1);
            bool ok = self.need(a[0], t0, STRING, f.name);
            ok = self.need(a[1], t1, STRING, f.name) && ok;
            if (!ok) return self.set(n, TY_POISON);
            self.sym(n, BUILTIN, f == CONTAINS ? vocab::BUILTIN_CONTAINS : f == STARTS_WITH ? vocab::BUILTIN_STARTS_WITH : vocab::BUILTIN_ENDS_WITH);
            return self.set(n, TY_BOOL);
        case HAS:
            Ty t = self.expr(a[0], NO_HINT, depth + 1);
            if (t.silent()) return self.set(n, TY_POISON);
            if (!t.optional)
            {
                self.needs(a[0], "has()", "an optional value (C5)", t);
                return self.set(n, TY_POISON);
            }
            self.sym(n, CONV, Conv.HAS.ordinal);
            return self.set(n, TY_BOOL);
        case FMT:
            uint spec_node = a[1];
            self.set(spec_node, TY_STRING);
            if (self.node(spec_node).kind != LIT_STRING)
            {
                self.err(FORMAT_MISMATCH, spec_node, "format spec must be a string literal");
                self.expr(a[0], NO_HINT, depth + 1);
                return self.set(n, TY_POISON);
            }
            String text = self.ast.text_of(spec_node);
            NumSpec? spec = parse_num_spec(text);
            if (catch err = spec)
            {
                self.err(FORMAT_MISMATCH, spec_node, "spec is d ,d 0Nd x X .Nf or .N% (N <= 64, <= 5 bytes)");
                self.expr(a[0], NO_HINT, depth + 1);
                return self.set(n, TY_POISON);
            }
            Ty want = spec.is_float() ? TY_F64 : TY_I64;
            Ty t = self.expr(a[0], want, depth + 1);
            if (!self.fmt_fits(a[0], t, want, text)) return self.set(n, TY_POISON);
            self.sym(n, CONV, spec.is_float() ? Conv.FMT_F.ordinal : Conv.FMT_I.ordinal);
            return self.set(n, TY_STRING);
        case PLURAL:
            Ty tn = self.expr(a[0], TY_I64, depth + 1);
            Ty t1 = self.expr(a[1], TY_STRING, depth + 1);
            Ty t2 = self.expr(a[2], TY_STRING, depth + 1);
            bool ok = self.need(a[0], tn, I64, "plural");
            ok = self.need(a[1], t1, STRING, "plural") && ok;
            ok = self.need(a[2], t2, STRING, "plural") && ok;
            if (!ok) return self.set(n, TY_POISON);
            self.sym(n, BUILTIN, vocab::BUILTIN_PLURAL);
            return self.set(n, TY_STRING);
        case TO_F64:
            Ty t = self.expr(a[0], TY_I64, depth + 1);
            if (!self.need(a[0], t, I64, "f64()")) return self.set(n, TY_POISON);
            self.sym(n, CONV, Conv.I2F.ordinal);
            return self.set(n, TY_F64);
        case TO_I64:
            Ty t = self.expr(a[0], TY_F64, depth + 1);
            if (!self.need(a[0], t, F64, "i64()")) return self.set(n, TY_POISON);
            self.sym(n, CONV, Conv.F2I.ordinal);
            return self.set(n, TY_I64);
        case STR:
            Ty t = self.expr(a[0], NO_HINT, depth + 1);
            Conv? conv = self.str_conv(a[0], t, "str()");
            if (catch err = conv) return self.set(n, TY_POISON);
            self.sym(n, CONV, conv.ordinal);
            return self.set(n, TY_STRING);
    }
}

<* min / max / clamp / abs (C6, C7): all arguments i64 or all f64; integer literals adapt to an f64 sibling (D27). *>
fn Ty Checker.same_numeric(&self, uint n, uint[] args, Ty hint, String what, uint depth)
{
    Ty[3] ts;
    Ty common = NO_HINT;
    foreach (i, a : args)
    {
        if (self.ctx_dep(a)) continue;
        ts[i] = self.expr(a, hint, depth);
        if (common.kind == NONE && ts[i].is_numeric()) common = ts[i].base();
    }
    if (common.kind == NONE) common = hint;
    foreach (i, a : args)
    {
        if (self.ctx_dep(a)) ts[i] = self.expr(a, common, depth);
    }
    Ty result = TY_POISON;
    bool silent = false;
    foreach (i, a : args)
    {
        Ty t = ts[i];
        if (t.silent())
        {
            silent = true;
            continue;
        }
        if (t.is_numeric() && t.optional)
        {
            self.mismatch(OPTIONAL_AS_VALUE, a, t.base(), t, "; use ?? or has()");
            return TY_POISON;
        }
        if (!t.is_numeric() || (result.kind != POISON && result.kind != t.kind))
        {
            NoteBuf nb;
            nb.append(what);
            nb.append("() needs all i64 or all f64 arguments, found ");
            foreach (j, b : args)
            {
                if (j) nb.append(", ");
                self.ty_note(&nb, ts[j]);
            }
            Node* x = self.node(n);
            self.err_owned(TYPE_MISMATCH, x.start, x.end, &nb);
            return TY_POISON;
        }
        result = t;
    }
    return silent ? TY_POISON : result;
}

// ---------------------------------------------------------------------------------------------------------------
// Static cost (normative cost rule, framework-language.md §Clarifications). Counted after folding.

fn uint umax(uint a, uint b) @inline => a > b ? a : b;

fn Cost Checker.cost(&self, uint n, uint depth)
{
    if (!n) return { 1, 1 };
    if (depth > MAX_AST_DEPTH)
    {
        self.too_deep(n, "checker depth guard (256): cost");
        return { 1, 1 };
    }
    NodeInfo* i = self.info(n);
    Node* x = self.node(n);
    Cost c = { 1, 1 };
    if (!(i.flags & NI_FOLDED))
    {
        switch (x.kind)
        {
            case PAREN:
                c = self.cost(x.first, depth + 1);
            case MEMBER:
            case OPT_MEMBER:
                if (x.first && self.node(x.first).kind != EVENT_REF)
                {
                    Cost o = self.cost(x.first, depth + 1);
                    c = { o.instrs + 1, o.stack };
                }
            case UNARY:
                Cost o = self.cost(x.first, depth + 1);
                c = { o.instrs + 1, o.stack };
            case BINARY:
                uint r = x.first ? self.node(x.first).next : 0;
                Cost a = self.cost(x.first, depth + 1);
                Cost b = self.cost(r, depth + 1);
                switch (x.op)
                {
                    case AND:
                    case OR:
                    case COALESCE:
                        c = { a.instrs + b.instrs + 1, umax(a.stack, b.stack) };
                    case GT:
                    case GE:
                        c = { a.instrs + b.instrs + 1, umax(b.stack, 1 + a.stack) };
                    case NE:
                        c = { a.instrs + b.instrs + 2, umax(a.stack, 1 + b.stack) };
                    default:
                        c = { a.instrs + b.instrs + 1, umax(a.stack, 1 + b.stack) };
                }
            case TERNARY:
                uint t = x.first ? self.node(x.first).next : 0;
                uint f = t ? self.node(t).next : 0;
                Cost a = self.cost(x.first, depth + 1);
                Cost b = self.cost(t, depth + 1);
                Cost d = self.cost(f, depth + 1);
                c = { a.instrs + b.instrs + d.instrs + 2, umax(a.stack, umax(b.stack, d.stack)) };
            case CALL:
                if (i.sym == CONV && (i.index == Conv.FMT_I.ordinal || i.index == Conv.FMT_F.ordinal))
                {
                    Cost o = self.cost(x.first, depth + 1);
                    c = { o.instrs + 1, o.stack };
                }
                else if (i.sym == CONV && i.index == Conv.STR_S.ordinal)
                {
                    c = self.cost(x.first, depth + 1);
                }
                else
                {
                    c = self.cost_seq(x.first, depth + 1);
                    c.instrs++;
                }
            default:
                break;
        }
    }
    if (i.flags & NI_WRAP) c.instrs++;
    return c;
}

<* Arguments pushed in order: instrs = sum, stack = max over i of (i + depth(arg_i)). *>
fn Cost Checker.cost_seq(&self, uint first, uint depth)
{
    Cost c = { 0, 0 };
    uint i = 0;
    for (uint a = first; a; a = self.node(a).next)
    {
        Cost o = self.cost(a, depth);
        c.instrs += o.instrs;
        c.stack = umax(c.stack, i + o.stack);
        i++;
    }
    return c;
}

<* Interpolation run: parts + (k-1) CAT; part i > 1 sits on the running string. *>
fn Cost Checker.cost_run(&self, uint first, uint last)
{
    Cost c = { 0, 0 };
    uint k = 0;
    for (uint p = first; p; p = self.node(p).next)
    {
        Cost o = { 1, 1 };
        NodeInfo* pi = self.info(p);
        Node* x = self.node(p);
        if (x.kind == INTERP && !(pi.flags & NI_FOLDED) && x.first)
        {
            o = self.cost(x.first, 0);
            if (!(pi.sym == CONV && pi.index == Conv.STR_S.ordinal)) o.instrs++;
        }
        c.instrs += o.instrs;
        c.stack = umax(c.stack, (k ? 1 : 0) + o.stack);
        k++;
        if (p == last) break;
    }
    if (k) c.instrs += k - 1;
    return c;
}

fn Cost Checker.cost_stmts(&self, uint list)
{
    Cost c = { 0, 0 };
    if (!list) return c;
    for (uint s = self.node(list).first; s; s = self.node(s).next)
    {
        Node* x = self.node(s);
        Cost o = { 0, 0 };
        switch (x.kind)
        {
            case ASSIGN:
                o = self.cost(x.first, 0);
                o.instrs++;     // STORE
            case EMIT:
                o = self.cost_seq(x.first, 0);
                o.instrs++;     // EMIT
            case STMT_IF:
                o = self.cost(x.first, 0);
                o.instrs++;     // JF
                uint branches = 0;
                for (uint k = x.first ? self.node(x.first).next : 0; k; k = self.node(k).next)
                {
                    Cost b = self.cost_stmts(k);
                    o.instrs += b.instrs;
                    o.stack = umax(o.stack, b.stack);
                    branches++;
                }
                if (branches > 1) o.instrs++;   // JMP over the else branch
            default:
                break;
        }
        c.instrs += o.instrs;
        c.stack = umax(c.stack, o.stack);
    }
    return c;
}

// ---------------------------------------------------------------------------------------------------------------
// Stable text dump (typed goldens): declarations, then one block per code unit with its typed expression tree.

fn void Checked.dump_ty(&self, DString* out, Ty t)
{
    NoteBuf nb;
    self.types.render(t, &nb);
    out.append_string(nb.str());
}

fn void Checked.dump_const(&self, DString* out, ConstVal* c)
{
    if (c.none)
    {
        out.append_string("none");
        return;
    }
    switch (c.kind)
    {
        case BOOL: out.append_string(c.b ? "true" : "false");
        case I64: out.appendf("%d", c.i);
        case F64: str_f(out, c.f);
        case STRING:
            dump_quoted(out, (String)self.previews.array_view()[c.s_start:c.s_len]);
            if (c.s_full != c.s_len) out.appendf("...(%d bytes)", c.s_full);
        default: out.append_string("?");
    }
}

fn void Checked.dump(&self, Ast* ast, DString* out)
{
    SourceMap map;
    map.init(mem, ast.source);
    defer map.free();
    if (!self.ran)
    {
        out.append_string("not checked\n");
        return;
    }
    Types* t = &self.types;
    foreach (r : t.records)
    {
        out.appendf("record %s {", r.name);
        for (uint i = 0; i < r.count; i++)
        {
            FieldInfo* f = t.fields.get_ref((sz)(r.first + i));
            out.appendf(i ? ", %s: " : " %s: ", f.name);
            self.dump_ty(out, f.ty);
        }
        out.append_string(" }\n");
    }
    foreach (s : t.slots)
    {
        out.appendf("%s %s: ", s.kind.label, s.name);
        self.dump_ty(out, s.ty);
        out.append_char('\n');
    }
    foreach (e : t.events)
    {
        out.appendf("event %s(", e.name);
        for (uint i = 0; i < e.count; i++)
        {
            ParamInfo* p = t.params.get_ref((sz)(e.first + i));
            out.appendf(i ? ", %s: " : "%s: ", p.name);
            self.dump_ty(out, p.ty);
        }
        out.append_string(")\n");
    }
    foreach (&u : self.units)
    {
        uint a = u.first ? ast.at(u.first).start : ast.at(u.node).start;
        uint b = u.first ? ast.at(u.last).end : ast.at(u.node).end;
        LineCol la = map.line_col(a);
        LineCol lb = map.line_col(b);
        out.appendf("unit %s %d:%d-%d:%d", u.kind.label, la.line, la.col, lb.line, lb.col);
        if (u.kind != HANDLER)
        {
            out.append_char(' ');
            self.dump_ty(out, u.ty);
        }
        if (u.poisoned)
        {
            out.append_string(" poisoned\n");
            continue;
        }
        out.appendf(" instrs=%d stack=%d", u.instrs, u.max_stack);
        if (u.fallbacks) out.appendf(" fallbacks=%d", u.fallbacks);
        if (u.folded)
        {
            out.append_string(" const=");
            self.dump_const(out, &u.value);
        }
        out.append_char('\n');
        if (u.first)
        {
            for (uint p = u.first; p; p = ast.at(p).next)
            {
                self.dump_node(ast, out, p, 1, 0);
                if (p == u.last) break;
            }
        }
        else if (u.kind == HANDLER)
        {
            self.dump_node(ast, out, ast.at(u.node).first, 1, 0);
        }
        else
        {
            self.dump_node(ast, out, u.node, 1, 0);
        }
    }
}

fn void Checked.dump_node(&self, Ast* ast, DString* out, uint n, uint indent, uint depth)
{
    if (!n || depth > MAX_AST_DEPTH) return;
    Node* x = ast.at(n);
    NodeInfo* i = self.info.get_ref(n);
    for (uint k = 0; k < indent; k++) out.append_string("  ");
    out.append_string(x.kind.label);
    switch (x.kind)
    {
        case UNARY:
        case BINARY:
            out.appendf(" %s", x.op.label);
        case IDENT:
        case MEMBER:
        case OPT_MEMBER:
        case CALL:
        case ASSIGN:
        case EMIT:
        case LIT_FLOAT:
            out.appendf(" %s", ast.name_of(n));
        case LIT_INT:
            out.appendf(" %d", x.ival);
        case LIT_BOOL:
            out.append_string(x.ival ? " true" : " false");
        case LIT_STRING:
        case TEXT:
            out.append_char(' ');
            dump_quoted(out, ast.text_of(n));
        default:
            break;
    }
    if (i.ty.kind != POISON)   // statements, text parts and nodes under an error carry no type
    {
        out.append_string(" : ");
        self.dump_ty(out, i.ty);
    }
    switch (i.sym)
    {
        case NONE: break;
        case CONV: out.appendf(" conv=%s", ((Conv)i.index).label);
        case BUILTIN: out.appendf(" builtin=%d", i.index);
        default: out.appendf(" %s=%d", i.sym.label, i.index);
    }
    if (i.flags & NI_ADAPT) out.append_string(" adapt");
    if (i.flags & NI_WRAP) out.append_string(" wrap");
    if (i.flags & NI_FOLDED)
    {
        out.append_string(" = ");
        self.dump_const(out, self.consts.get_ref(i.konst));
        out.append_char('\n');
        return;
    }
    out.append_char('\n');
    for (uint c = x.first; c; c = ast.at(c).next) self.dump_node(ast, out, c, indent + 1, depth + 1);
}
