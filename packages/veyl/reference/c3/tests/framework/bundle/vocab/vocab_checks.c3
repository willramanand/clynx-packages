// Vocab checks (framework-bundle.md step 2): generated tables consistent, lookups round trip, load rule edges,
// cross references in range, spec-pinned rows present. Python side (tests/tools/test_fw_vocab.py) guards stability
// and engine drift; this side checks what the compiled C3 tables actually hold.
module fw::tests::bundle_checks;
import fw::bundle, fw::bundle::vocab;

const uint NO = 0xFFFF_FFFF;   // lookups use `?? NO` so a broken table fails a check instead of panicking

fn void vocab_checks()
{
	vocab_built_minors();
	vocab_tables_round_trip();
	vocab_load_rule();
	vocab_nested_values();
	vocab_cross_refs();
	vocab_pinned_rows();
}

fn void vocab_built_minors()
{
	check(vocab::FORMAT_MINOR_BUILT == bundle::FORMAT_MINOR, "vocab generated for this format minor");
	check(vocab::ISA_MINOR_BUILT == bundle::ISA_MINOR, "vocab generated for this ISA minor");
}

fn bool kebab(String s)
{
	if (!s.len || s[0] < 'a' || s[0] > 'z' || s[^1] == '-') return false;
	foreach (i, c : s)
	{
		bool ok = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || (c == '-' && s[i - 1] != '-');
		if (!ok) return false;
	}
	return true;
}

fn void vocab_tables_round_trip()
{
	foreach (t : Table::values)
	{
		uint n = vocab::count(t);
		ushort minor = vocab::uses_isa_minor(t) ? bundle::ISA_MINOR : bundle::FORMAT_MINOR;
		bool names_ok = n > 0;
		bool round_trip = true;
		bool sorted = true;
		bool since_ok = true;
		for (uint id = 0; id < n; id++)
		{
			String s = (vocab::name(t, id) ?? "");
			if (t != BINDABLE && t != BUILTIN && !kebab(s)) names_ok = false;
			if ((vocab::find(t, s) ?? NO) != id) round_trip = false;
			if (id && vocab::row_since(t, id) < vocab::row_since(t, id - 1)) since_ok = false;
			if (vocab::row_since(t, id) > minor) since_ok = false;
			if (id && vocab::compare_bytes(vocab::row_name(t, vocab::sorted_at(t, id - 1)), vocab::row_name(t, vocab::sorted_at(t, id))) >= 0) sorted = false;
		}
		check(names_ok, "vocab names non-empty + kebab where required");
		check(round_trip, "vocab find(name(id)) == id for every row");
		check(sorted, "vocab sorted index strictly ascending");
		check(since_ok, "vocab since non-decreasing and <= reader minor");
		check(vocab::count_at(t, minor) == n, "vocab count_at(reader minor) == count");
		check(@catch(vocab::name(t, n)) == vocab::NOT_FOUND, "vocab name(count) not found");
		check(@catch(vocab::find(t, "")) == vocab::NOT_FOUND, "vocab find(\"\") not found");
		check(@catch(vocab::find(t, "zzzz-not-a-name")) == vocab::NOT_FOUND, "vocab find(unknown) not found");
	}
	check(@catch(vocab::find(ELEMENT, "Box")) == vocab::NOT_FOUND, "vocab find is case-sensitive");
	check(@catch(vocab::find(ELEMENT, "bo")) == vocab::NOT_FOUND, "vocab find rejects a prefix");
	check(@catch(vocab::find(ELEMENT, "boxx")) == vocab::NOT_FOUND, "vocab find rejects an extension");
	check(vocab::compare_bytes("a", "ab") < 0 && vocab::compare_bytes("b", "ab") > 0 && vocab::compare_bytes("", "") == 0, "vocab byte order");
}

fn void vocab_load_rule()
{
	foreach (t : Table::values)
	{
		uint n = vocab::count(t);
		ushort minor = vocab::uses_isa_minor(t) ? bundle::ISA_MINOR : bundle::FORMAT_MINOR;
		check(vocab::check(t, 0, minor) == OK, "vocab value 0 OK");
		check(vocab::check(t, n - 1, minor) == OK, "vocab value count-1 OK");
		check(vocab::check(t, n, minor) == UNSUPPORTED, "vocab value count → UNSUPPORTED (newer vocab)");
		check(vocab::check(t, 0xFFFF_FFFF, minor) == UNSUPPORTED, "vocab value u32 max → UNSUPPORTED");
	}
	// Rule edges with synthetic rows (1.0 has no row from a later minor yet).
	check(vocab::status_for(4, 5, 1, 1) == OK, "rule: row of stamped minor OK");
	check(vocab::status_for(4, 5, 1, 0) == BUNDLE_INVALID, "rule: row newer than stamped minor → BUNDLE_INVALID");
	check(vocab::status_for(5, 5, 0, 9) == UNSUPPORTED, "rule: value >= reader size → UNSUPPORTED");
	check(vocab::status_for(0, 0, 0, 0) == UNSUPPORTED, "rule: empty list → UNSUPPORTED");
}

fn void vocab_nested_values()
{
	uint live = (vocab::find(A11Y_PROP, "aria-live") ?? NO);
	check(vocab::values_of(A11Y_PROP, live) == 3, "aria-live has 3 values");
	check((vocab::value_name(A11Y_PROP, live, 0) ?? "") == "off" && (vocab::value_name(A11Y_PROP, live, 2) ?? "") == "assertive", "aria-live value names");
	check((vocab::find_value(A11Y_PROP, live, "polite") ?? NO) == 1, "aria-live find polite");
	check(@catch(vocab::find_value(A11Y_PROP, live, "rude")) == vocab::NOT_FOUND, "aria-live unknown value");
	check(vocab::check_value(A11Y_PROP, live, 2, 0) == OK, "aria-live value 2 OK");
	check(vocab::check_value(A11Y_PROP, live, 3, 0) == UNSUPPORTED, "aria-live value 3 UNSUPPORTED");
	check(@catch(vocab::value_name(A11Y_PROP, live, 3)) == vocab::NOT_FOUND, "aria-live value 3 has no name");
	check(vocab::values_of(A11Y_PROP, vocab::A11Y_ARIA_LABEL) == 0, "aria-label has no values");
	check(vocab::check_value(A11Y_PROP, vocab::A11Y_ARIA_LABEL, 0, 0) == BUNDLE_INVALID, "value on value-less a11y row BUNDLE_INVALID");
	check(vocab::check_value(ATTR, vocab::ATTR_SRC, 0, 0) == BUNDLE_INVALID, "value on value-less attr row BUNDLE_INVALID");
	check(vocab::check_value(STYLE_PROP, vocab::PROP_FLEX_GROW, 0, 0) == UNSUPPORTED, "value on value-less style row UNSUPPORTED");
	check(vocab::check_value(A11Y_PROP, vocab::A11Y_COUNT, 0, 0) == UNSUPPORTED, "value on row past table UNSUPPORTED");
	check(vocab::values_of(ELEMENT, 0) == 0 && vocab::values_of(A11Y_PROP, vocab::A11Y_COUNT) == 0, "values_of off-table / past end = 0");
	check((vocab::find_value(STYLE_PROP, vocab::PROP_DISPLAY, "grid") ?? NO) == 1, "display: grid keyword id");
	check((vocab::find_value(STYLE_PROP, vocab::PROP_WIDTH, "auto") ?? NO) == 0, "width: auto keyword");
	check((vocab::find_value(ATTR, vocab::ATTR_FIT, "cover") ?? NO) == 1, "fit=cover value id");
	bool pool_ok = true;
	foreach (t : (Table[]){ ATTR, STYLE_PROP, A11Y_PROP })
	{
		for (uint id = 0; id < vocab::count(t); id++)
		{
			uint n = vocab::values_of(t, id);
			if (n && vocab::value_first(t, id) + n > vocab::VALUE_POOL_COUNT) pool_ok = false;
			for (uint v = 0; v < n; v++)
			{
				String s = (vocab::value_name(t, id, v) ?? "");
				if (!kebab(s) || (vocab::find_value(t, id, s) ?? NO) != v) pool_ok = false;
			}
		}
	}
	check(pool_ok, "nested values in pool range, kebab, round trip");
}

fn void vocab_cross_refs()
{
	bool ok = true;
	for (uint e = 0; e < vocab::ELEMENT_COUNT; e++)
	{
		if (vocab::ELEMENT_ROLE[e] >= vocab::ROLE_COUNT) ok = false;
		if ((usz)vocab::ELEMENT_ATTR_FIRST[e] + vocab::ELEMENT_ATTR_COUNT[e] > vocab::ELEMENT_ATTRS.len) ok = false;
		if ((usz)vocab::ELEMENT_EVENT_FIRST[e] + vocab::ELEMENT_EVENT_COUNT[e] > vocab::ELEMENT_EVENTS.len) ok = false;
	}
	foreach (a : vocab::ELEMENT_ATTRS) if (a >= vocab::ATTR_COUNT) ok = false;
	foreach (v : vocab::ELEMENT_EVENTS) if (v >= vocab::EVENT_COUNT) ok = false;
	foreach (b : vocab::BIND_ELEMENT) if (b >= vocab::ELEMENT_COUNT) ok = false;
	for (uint v = 0; v < vocab::EVENT_COUNT; v++)
	{
		if (vocab::EVENT_ARG_FIRST[v] + vocab::EVENT_ARG_COUNT[v] > vocab::EVENT_ARG_TOTAL) ok = false;
	}
	for (uint b = 0; b < vocab::BUILTIN_COUNT; b++)
	{
		if ((usz)vocab::BUILTIN_PARAM_FIRST[b] + vocab::BUILTIN_PARAM_COUNT[b] > vocab::BUILTIN_PARAMS.len) ok = false;
	}
	foreach (u : vocab::PROP_UNITS) if (u >> vocab::UNIT_COUNT) ok = false;
	check(ok, "vocab cross references in range");
	check(vocab::EVENT_ARG_NAMES.len == vocab::EVENT_ARG_TOTAL && vocab::EVENT_ARG_KIND.len == vocab::EVENT_ARG_TOTAL, "event arg arrays agree");
}

fn void vocab_pinned_rows()
{
	// framework-language.md §Built-in elements / §Accessibility attributes / D6, framework-bundle.md U4.
	check((vocab::find(ELEMENT, "text-input") ?? NO) == vocab::ELEMENT_TEXT_INPUT, "element text-input");
	check(vocab::ELEMENT_ROLE[vocab::ELEMENT_BUTTON] == vocab::ROLE_BUTTON, "button default role button");
	check(vocab::ELEMENT_ROLE[vocab::ELEMENT_SCROLL] == vocab::ROLE_SCROLL_VIEW, "scroll default role scroll-view");
	check(vocab::ELEMENT_ROLE[vocab::ELEMENT_TEXT_INPUT] == vocab::ROLE_TEXT_INPUT, "text-input default role");
	check(vocab::ELEMENT_ROLE[vocab::ELEMENT_TOOLTIP] == vocab::ROLE_TOOLTIP, "tooltip default role");
	check((vocab::find(ROLE, "switch") ?? NO) == vocab::ROLE_SWITCH && (vocab::find(ROLE, "check-box") ?? NO) == vocab::ROLE_CHECK_BOX, "roles switch, check-box");
	check((vocab::find(ROLE, "list-item") ?? NO) == vocab::ROLE_LIST_ITEM && (vocab::find(ROLE, "dialog") ?? NO) == vocab::ROLE_DIALOG, "roles list-item, dialog");
	check(vocab::element_has_attr(vocab::ELEMENT_VIRTUAL_LIST, vocab::ATTR_ROW_HEIGHT), "virtual-list accepts row-height");
	check(vocab::ELEMENT_ATTR_REQUIRED[vocab::ELEMENT_ATTR_FIRST[vocab::ELEMENT_VIRTUAL_LIST]], "row-height required");
	check(!vocab::element_has_attr(vocab::ELEMENT_BOX, vocab::ATTR_SRC), "box rejects src");
	check(vocab::element_has_event(vocab::ELEMENT_BUTTON, vocab::EVENT_CLICK), "button emits click");
	check(!vocab::element_has_event(vocab::ELEMENT_TEXT, vocab::EVENT_CLICK), "text emits no click");
	check(!vocab::element_has_attr(vocab::ELEMENT_COUNT, vocab::ATTR_SRC), "element past table: no attr");
	check(!vocab::element_has_attr(0xFFFF_FFFF, 0), "element id max: no attr");
	check(!vocab::element_has_event(vocab::ELEMENT_COUNT, vocab::EVENT_CLICK), "element past table: no event");
	check(!vocab::element_has_event(0xFFFF_FFFF, 0), "element id max: no event");
	check(vocab::element_has_event(vocab::ELEMENT_TEXT_INPUT, vocab::EVENT_COMMIT), "text-input emits commit");
	check(vocab::BIND_COUNT == 4, "D6: four bindables");
	check(vocab::BIND_ELEMENT[vocab::BIND_TEXT_INPUT_VALUE] == vocab::ELEMENT_TEXT_INPUT && vocab::BIND_PROP[vocab::BIND_TEXT_INPUT_VALUE] == "value", "bindable text-input.value");
	check(vocab::BIND_TYPE[vocab::BIND_POPOVER_OPEN] == ValueKind.BOOL && vocab::BIND_TYPE[vocab::BIND_SCROLL_OFFSET_X] == ValueKind.F64, "bindable types");
	check(vocab::PROP_DEGRADE[vocab::PROP_TRANSITION] == Degrade.INSTANT, "U4 transition → instant");
	check(vocab::PROP_DEGRADE[vocab::PROP_MATERIAL] == Degrade.FALLBACK, "U4 material → fallback");
	check(vocab::PROP_DEGRADE[vocab::PROP_BOX_SHADOW] == Degrade.BASE, "U4 state shadow → base");
	check(vocab::PROP_DEGRADE[vocab::PROP_WIDTH] == Degrade.NONE, "width never degrades");
	check(vocab::prop_allows_unit(vocab::PROP_WIDTH, vocab::UNIT_PERCENT) && !vocab::prop_allows_unit(vocab::PROP_WIDTH, vocab::UNIT_MS), "width units");
	check(!vocab::prop_allows_unit(vocab::PROP_WIDTH, 40), "unit id past mask rejected");
	check(!vocab::prop_allows_unit(vocab::PROP_WIDTH, vocab::UNIT_COUNT), "unit id past table rejected");
	check(!vocab::prop_allows_unit(vocab::PROP_COUNT, vocab::UNIT_PX), "prop past table rejected");
	check(!vocab::prop_allows_unit(0xFFFF_FFFF, vocab::UNIT_PX), "prop id max rejected");
	check(vocab::UNIT_CSS[vocab::UNIT_PERCENT] == "%", "unit percent css %");
	check(vocab::MEDIA_COUNT == 3 && (vocab::find(MEDIA, "reduced-motion") ?? NO) == vocab::MEDIA_REDUCED_MOTION, "three media prefs");
	check((vocab::find(STATE, "focus-visible") ?? NO) == vocab::STATE_FOCUS_VISIBLE, "state focus-visible");
	check(vocab::A11Y_TYPE[vocab::A11Y_ARIA_CHECKED] == ValueKind.TRISTATE, "aria-checked bool|mixed");
	uint drop = vocab::EVENT_DROP;
	uint first = vocab::EVENT_ARG_FIRST[drop];
	check(vocab::EVENT_ARG_NAMES[first + 1] == "payload_i64" && vocab::EVENT_ARG_OPTIONAL[first + 1] && !vocab::EVENT_ARG_OPTIONAL[first], "drop args");
	uint pl = vocab::BUILTIN_PLURAL;
	uint pf = vocab::BUILTIN_PARAM_FIRST[pl];
	check(vocab::BUILTIN_PARAM_COUNT[pl] == 3 && vocab::BUILTIN_PARAMS[pf] == ValueKind.I64 && vocab::BUILTIN_RESULT[pl] == ValueKind.STRING, "plural(i64, string, string) → string");
	check(vocab::uses_isa_minor(BUILTIN) && !vocab::uses_isa_minor(ROLE), "builtins numbered by ISA minor");
}
