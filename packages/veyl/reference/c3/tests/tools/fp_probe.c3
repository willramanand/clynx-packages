// Floating-point codegen probe for tools/check-fp-math.ps1. Each export is a
// pattern LLVM rewrites only under relaxed/fast math: a*b+c fuses to fmuladd
// (contract), regrouped sums need reassoc, and x/3 becomes x*(1/3) under arcp.
// Not part of any runtime or portable source list.
module fp_probe;

fn double mul_add(double a, double b, double c) @export("fp_probe_mul_add") => a * b + c;

fn float mul_add_f(float a, float b, float c) @export("fp_probe_mul_add_f") => a * b + c;

fn double regroup(double a, double b, double c) @export("fp_probe_regroup") => (a + b) + c - b;

fn double divide(double a) @export("fp_probe_divide") => a / 3.0;

fn double sum(double* values, usz count) @export("fp_probe_sum")
{
	double total = 0;
	for (usz i = 0; i < count; i++) total += values[i];
	return total;
}
