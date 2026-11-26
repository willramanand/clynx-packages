// fw::bundle container checks entry (tools/check-framework-bundle.ps1).
// Normal build: all checks + every corrupt / verifier fixture → expected status + UI51xx code, no leak;
// verifier examples, goldens, property test and fuzz.
// `-D FW_BUNDLE_MUTATION` build: each fixture re-run with its own check disabled → outcome must change (red);
// every verifier check disabled in turn under fuzzed codes → no trap.
module fw::tests::bundle_main;
import std::io, fw::bundle, fw::tests::bundle_checks;

fn int main()
{
	CaseList* cases = mem::new(CaseList);
	defer mem::free(cases);
	bundle_checks::container_cases(cases);
	bundle_checks::strings_cases(cases);
	VCaseList* vcases = mem::new(VCaseList);
	defer mem::free(vcases);
	bundle_checks::verify_cases(vcases);
	defer bundle_checks::verify_cleanup();
	defer bundle_checks::free_examples();
	$if $feat(FW_BUNDLE_MUTATION):
		int rc = mutation_run(cases);
		int vrc = verify_mutation_run(vcases);
		bundle_checks::fuzz_disabled_checks();
		return rc | vrc;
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
		bundle_checks::verify_checks();
		bundle_checks::example_checks();
		bundle_checks::verify_case_checks(vcases);
		bundle_checks::property_checks();
		bundle_checks::fuzz_checks();
		io::printfn("fw::bundle checks: %d passed, %d failed (%d corrupt fixtures, %d verifier fixtures)", bundle_checks::g_pass, bundle_checks::g_fail, cases.count, vcases.count);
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

<* Verifier fixtures: baseline must hit the expected status + code; with the fixture's check disabled the outcome
   (status, code, text) must change and nothing may leak or trap. *>
fn int verify_mutation_run(VCaseList* cases) @feat(FW_BUNDLE_MUTATION)
{
	uint red;
	uint not_red;
	for (uint i = 0; i < cases.count; i++)
	{
		VCase* c = &cases.items[i];
		fw::bundle::mutation_disable(ALL_ON);
		Outcome base = c.run();
		fw::bundle::mutation_disable(c.check);
		Outcome off = c.run();
		fw::bundle::mutation_disable(ALL_ON);
		bool caught = base.status == c.want && base.code == c.code && !base.leaked;
		if (caught && !off.same(&base) && !off.leaked)
		{
			red++;
		}
		else
		{
			not_red++;
			io::printfn("NOT RED verifier %s (check %s): with check %s → status %s code %d", c.name, c.check, caught ? "off" : "on (baseline wrong)", off.status, off.code);
		}
	}
	io::printfn("fw::bundle verifier mutation: %d red, %d not red (each fixture with its check disabled)", red, not_red);
	return not_red ? 1 : 0;
}
