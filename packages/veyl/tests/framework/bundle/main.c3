// fw::bundle container checks entry (tools/check-framework-bundle.ps1).
// Normal build: all checks + every corrupt fixture → expected status + UI51xx code, no leak.
// `-D FW_BUNDLE_MUTATION` build: each fixture re-run with its own check disabled → outcome must change (red).
module fw::tests::bundle_main;
import std::io, fw::bundle, fw::tests::bundle_checks;

fn int main()
{
	CaseList* cases = mem::new(CaseList);
	defer mem::free(cases);
	bundle_checks::container_cases(cases);
	bundle_checks::strings_cases(cases);
	$if $feat(FW_BUNDLE_MUTATION):
		return mutation_run(cases);
	$else
		bundle_checks::container_checks();
		bundle_checks::strings_checks();
		bundle_checks::vocab_checks();
		for (uint i = 0; i < cases.count; i++)
		{
			Case* c = &cases.items[i];
			char[] b = c.build();
			bundle_checks::expect(b, c.want, c.code, c.name);
			bundle_checks::free_bytes(b);
		}
		io::printfn("fw::bundle checks: %d passed, %d failed (%d corrupt fixtures)", bundle_checks::g_pass, bundle_checks::g_fail, cases.count);
		return bundle_checks::g_fail ? 1 : 0;
	$endif
}

fn int mutation_run(CaseList* cases) @feat(FW_BUNDLE_MUTATION)
{
	uint red;
	uint not_red;
	for (uint i = 0; i < cases.count; i++)
	{
		Case* c = &cases.items[i];
		char[] b = c.build();
		fw::bundle::mutation_disable(ALL_ON);
		Outcome base = bundle_checks::load(b);
		fw::bundle::mutation_disable(c.check);
		Outcome off = bundle_checks::load(b);
		fw::bundle::mutation_disable(ALL_ON);
		bundle_checks::free_bytes(b);
		bool caught = base.status == c.want && base.code == c.code;
		if (caught && !off.same(&base) && !off.leaked)
		{
			red++;
		}
		else
		{
			not_red++;
			io::printfn("NOT RED %s (check %s): with check %s → status %s code %d", c.name, c.check, caught ? "off" : "on (baseline wrong)", off.status, off.code);
		}
	}
	// Truncation: every prefix >= 64 is caught by TOTAL_LENGTH; with it disabled the outcome changes.
	char[] b = bundle_checks::make_basic();
	uint changed;
	fw::bundle::mutation_disable(TOTAL_LENGTH);
	for (usz n = 64; n < b.len; n++)
	{
		Outcome o = bundle_checks::load(b[:n]);
		if (o.code != fw::bundle::UI5105_TOTAL_LENGTH) changed++;
	}
	fw::bundle::mutation_disable(ALL_ON);
	usz prefixes = b.len - 64;
	bundle_checks::free_bytes(b);
	if (changed == prefixes)
	{
		red++;
	}
	else
	{
		not_red++;
		io::printfn("NOT RED truncation prefixes");
	}
	io::printfn("fw::bundle mutation: %d red, %d not red (each fixture with its check disabled)", red, not_red);
	return not_red ? 1 : 0;
}
