// Bundle vocabulary lookups over the generated tables (vocab_gen.c3; docs/architecture/framework-bundle.md step 2).
// Ids are bundle numbering owned here (primitives.json + vocab.lock.json); FW-D maps them to engine values.
// Framework layer (R1): imports std + fw::bundle only, never an engine module.
module fw::bundle::vocab;
import fw::bundle;

excuse { NOT_FOUND }

<* Name of row `id`, or NOT_FOUND when `id` is past the table. *>
fn String? name(Table t, uint id)
{
	if (id >= count(t)) return NOT_FOUND~;
	return row_name(t, id);
}

<* Row id for `name` (exact bytes; binary search over the name-sorted index). Retired rows are found too. *>
fn uint? find(Table t, String key)
{
	uint lo = 0;
	uint hi = count(t);
	while (lo < hi)
	{
		uint mid = lo + (hi - lo) / 2;
		ushort id = sorted_at(t, mid);
		int c = compare_bytes(row_name(t, id), key);
		if (c == 0) return id;
		if (c < 0)
		{
			lo = mid + 1;
		}
		else
		{
			hi = mid;
		}
	}
	return NOT_FOUND~;
}

<* Rows a bundle stamped with `minor` may use: since is non-decreasing by id, so they are a prefix. *>
fn uint count_at(Table t, ushort minor)
{
	uint n = count(t);
	uint i = 0;
	while (i < n && row_since(t, i) <= minor) i++;
	return i;
}

<*
 Load rule for a vocab value in a bundle stamped with `minor` (format minor; ISA minor for `uses_isa_minor` tables).
 value >= reader vocab size -> UNSUPPORTED (newer vocab, §Load validation 6); value the reader knows but the stamped
 minor does not -> BUNDLE_INVALID (writer stamped too low a minor); else OK.
*>
fn LoadStatus check(Table t, uint value, ushort minor)
{
	uint size = count(t);
	return status_for(value, size, value < size ? row_since(t, value) : 0, minor);
}

<* The rule itself: `since` = minor of row `value` (ignored when value >= size). *>
fn LoadStatus status_for(uint value, uint size, char since, ushort minor)
{
	if (value >= size) return UNSUPPORTED;
	if (since > minor) return BUNDLE_INVALID;
	return OK;
}

<* Nested values (attr enum, style keyword, a11y enum) of row `id`; empty for rows or tables without values. *>
fn uint values_of(Table t, uint id)
{
	if (id >= count(t)) return 0;
	return value_count(t, id);
}

<* Name of nested value `value` of row `id`. *>
fn String? value_name(Table t, uint id, uint value)
{
	if (value >= values_of(t, id)) return NOT_FOUND~;
	return VALUE_NAMES[value_first(t, id) + value];
}

<* Nested value id by name (short lists: linear). *>
fn uint? find_value(Table t, uint id, String key)
{
	uint n = values_of(t, id);
	uint first = n ? value_first(t, id) : 0;
	for (uint i = 0; i < n; i++)
	{
		if (VALUE_NAMES[first + i] == key) return i;
	}
	return NOT_FOUND~;
}

<*
 Same rule as `check` for a nested value of row `id` (the row itself must already be checked; a row past the table
 is UNSUPPORTED). A value on a row without a value list is BUNDLE_INVALID: attr / a11y rows never gain a list
 (an enum type is fixed by the row's signature); only a style_prop row may gain keywords later -> UNSUPPORTED.
*>
fn LoadStatus check_value(Table t, uint id, uint value, ushort minor)
{
	if (id >= count(t)) return UNSUPPORTED;
	uint size = values_of(t, id);
	if (size == 0 && t != STYLE_PROP) return BUNDLE_INVALID;
	return status_for(value, size, value < size ? VALUE_SINCE[value_first(t, id) + value] : 0, minor);
}

<* Unit `unit` allowed on style prop `prop`; false for an id past either table. *>
fn bool prop_allows_unit(uint prop, uint unit)
{
	if (prop >= PROP_COUNT || unit >= UNIT_COUNT) return false;
	return (PROP_UNITS[prop] & (1u << unit)) != 0;
}

<* Element `elem` accepts attr `attr`; false for an element id past the table. *>
fn bool element_has_attr(uint elem, uint attr)
{
	if (elem >= ELEMENT_COUNT) return false;
	uint first = ELEMENT_ATTR_FIRST[elem];
	for (uint i = 0; i < ELEMENT_ATTR_COUNT[elem]; i++)
	{
		if (ELEMENT_ATTRS[first + i] == attr) return true;
	}
	return false;
}

<* Element `elem` emits event `event`; false for an element id past the table. *>
fn bool element_has_event(uint elem, uint event)
{
	if (elem >= ELEMENT_COUNT) return false;
	uint first = ELEMENT_EVENT_FIRST[elem];
	for (uint i = 0; i < ELEMENT_EVENT_COUNT[elem]; i++)
	{
		if (ELEMENT_EVENTS[first + i] == event) return true;
	}
	return false;
}

<* Byte order (the generator sorts the same way): negative, zero, positive. *>
fn int compare_bytes(String a, String b)
{
	usz n = a.len < b.len ? a.len : b.len;
	for (usz i = 0; i < n; i++)
	{
		if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
	}
	if (a.len == b.len) return 0;
	return a.len < b.len ? -1 : 1;
}
