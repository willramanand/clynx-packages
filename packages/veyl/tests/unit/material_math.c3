// E-M step M2 checks: render::material filter math against the CPU twin
// (tests/data/material_reference.c3).
module material_math_checks;
import render::material, material_reference, std::math, std::io, libc;

fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("MATERIAL MATH CHECK FAILED: %s", message); libc::exit(1); }
}
fn bool near(double a, double b, double tolerance) => math::abs(a - b) <= tolerance;
fn double nan() { double zero = 0; return zero / zero; }
fn double inf() { double zero = 0; return 1 / zero; }

const double[*] SIGMAS = { 1, 4, 8, 24, 36, 54, 128 };
const double SIGMA_TOLERANCE = 0.03;
const double EDGE_TOLERANCE = 2.0 / 255;
const double SHAPE_TOLERANCE = 0.5 / 255;

fn void pair_weights()
{
    for (int step = 1; step <= 400; step++)
    {
        double variance = step * 0.05; // 0.05 .. 20 level texel²
        material::GaussPairs g = material::gauss_pairs(variance);
        check(g.count >= 1 && g.count <= material::MAX_PAIRS, "pair count within the uniform");
        check(g.radius == math::min((int)math::ceil(4 * math::sqrt(variance)), material::MAX_RADIUS), "radius is ceil(4 sigma_r)");
        double sum = g.center;
        // Re-expand each bilinear pair into its two discrete taps.
        double[material::MAX_RADIUS + 2] taps;
        taps[0] = g.center;
        for (int p = 0; p < g.count; p++)
        {
            sum += 2 * g.weight[p];
            int low = 2 * p + 1;
            double t = g.offset[p] - low;
            check(t >= -1e-12 && t <= 1 + 1e-12, "pair offset between its two taps");
            taps[low] += g.weight[p] * (1 - t);
            taps[low + 1] += g.weight[p] * t;
        }
        check(near(sum, 1, 1e-6), "Gaussian pair weights sum to 1");
        double moment = 0;
        for (int i = 1; i <= g.radius + 1; i++) moment += 2 * (double)(i * i) * taps[i];
        check(near(moment, variance, 1e-6 * math::max(variance, 1.0)), "discrete kernel variance equals sigma_r^2");
        for (int i = 1; i <= g.radius; i++) check(taps[i] <= taps[i - 1] + 1e-15, "taps fall off monotonically");
    }
    material::GaussPairs none = material::gauss_pairs(0);
    check(none.count == 0 && none.center == 1, "zero variance is the identity");
    material::GaussPairs invalid = material::gauss_pairs(nan());
    check(invalid.count == 0 && invalid.center == 1, "NaN variance is the identity");
    material::GaussPairs huge = material::gauss_pairs(inf());
    check(huge.radius == material::MAX_RADIUS && huge.count == material::MAX_PAIRS, "infinite variance clamps the radius");
    for (int step = 0; step < 64; step++)
    {
        double f = step / 64.0;
        double[4] w = material::bspline_weights(f);
        check(near(w[0] + w[1] + w[2] + w[3], 1, 1e-6), "B-spline weights sum to 1");
        double mean = -w[0] + w[2] + 2 * w[3];
        check(near(mean, f, 1e-12), "B-spline is unbiased");
        material::BsplineTaps taps = material::bspline_taps(f);
        check(near(taps.weight0 + taps.weight1, 1, 1e-6), "B-spline tap weights sum to 1");
        check(taps.offset0 >= -1 && taps.offset0 <= 0 && taps.offset1 >= 1 && taps.offset1 <= 2, "B-spline tap offsets bracket their texels");
        // Two bilinear reads reproduce the four cubic weights.
        check(near(taps.weight0 * (0 - taps.offset0), w[0], 1e-12), "tap 0 left weight");
        check(near(taps.weight0 * (taps.offset0 + 1), w[1], 1e-12), "tap 0 right weight");
        check(near(taps.weight1 * (2 - taps.offset1), w[2], 1e-12), "tap 1 left weight");
        check(near(taps.weight1 * (taps.offset1 - 1), w[3], 1e-12), "tap 1 right weight");
    }
}

fn void level_table()
{
    int[*] expected_levels = { 0, 0, 1, 1, 1, 2, 2, 3, 3, 4, 4, 4, 5, 5 };
    double[*] sigmas = { 0.5, 1.7, 1.8, 4, 8, 8.01, 16, 24, 32, 36, 54, 64, 64.01, 128 };
    foreach (i, sigma : sigmas)
    {
        material::Plan p = material::plan(sigma, 1);
        check(!p.copy && !p.clamped && p.level == expected_levels[i], "k table");
        if (p.level >= 2) check(sigma / (1 << p.level) <= 4 && sigma / (1 << (p.level - 1)) > 4, "k is the smallest level with sigma/2^k <= 4");
    }
    material::Plan copy = material::plan(0.49, 1);
    check(copy.copy && !copy.gaussian, "sigma < 0.5 copies");
    check(material::plan(nan(), 1).copy && material::plan(-1, 1).copy && material::plan(1, nan()).copy, "NaN or negative sigma copies");
    material::Plan big = material::plan(200, 1);
    check(big.clamped && big.sigma_device == 128 && big.level == 5, "sigma clamps to 128 device px");
    check(material::plan(inf(), 1).clamped, "infinite sigma clamps");
    material::Plan scaled = material::plan(24, 1.5);
    check(scaled.sigma_device == 36 && scaled.level == 4 && !scaled.clamped, "150%: 24 css px -> 36 device px, k 4");
    material::Plan edge = material::plan(128, 1);
    check(!edge.clamped, "sigma 128 is not clamped");
    for (int k = 0; k <= material::MAX_LEVEL; k++)
    {
        double scale = (double)(1 << (2 * k));
        check(near(material::V_DOWN[k], (scale - 1) / 4, 1e-12), "V_down(k) = (4^k - 1) / 4");
        check(near(material::V_UP[k], k ? scale / 3 : 0, 1e-12), "V_up(k) = 4^k / 3, direct read at k 0");
    }
    // Every plan from the copy floor up runs its residual Gaussian (no skip band).
    for (int step = 50; step <= 12800; step++)
    {
        double sigma = step * 0.01;
        material::Plan p = material::plan(sigma, 1);
        check(p.residual_variance <= 16 + 1e-9, "residual sigma_r <= 4 level texels");
        check(!p.copy && p.gaussian, "sigma >= 0.5 always runs the residual Gaussian");
        if (sigma < 1.755) check(p.level == 0, "sigma < 1.756 uses the k 0 tier");
        if (sigma > 1.756) check(p.level >= 1, "sigma > 1.756 downsamples");
    }
}

fn void saturate_matrix()
{
    double[9] one = material::saturate_matrix(1);
    for (int i = 0; i < 9; i++) check(near(one[i], i % 4 == 0 ? 1 : 0, 1e-12), "saturate(1) is the identity");
    double[9] zero = material::saturate_matrix(0);
    for (int r = 0; r < 3; r++)
    {
        check(zero[r * 3] == 0.213 && zero[r * 3 + 1] == 0.715 && zero[r * 3 + 2] == 0.072, "saturate(0) rows are FE1 luma");
    }
    double[*] saturations = { 0, 0.5, 1, 1.8, 4 };
    foreach (s : saturations)
    {
        double[9] m = material::saturate_matrix(s);
        for (int r = 0; r < 3; r++) check(near(m[r * 3] + m[r * 3 + 1] + m[r * 3 + 2], 1, 1e-12), "saturate keeps greys");
    }
    // Twin, copy plan: saturate(0) writes encoded luma to every channel.
    material_reference::Image input = material_reference::image(2, 1);
    defer input.free();
    input.set(0, 0, 0.8, 0.2, 0.05);
    input.set(1, 0, 0.1, 0.6, 0.9);
    material::Plan copy = material::plan(0, 1);
    material_reference::Image out = material_reference::run(&input, copy, 0, false);
    defer out.free();
    for (int x = 0; x < 2; x++)
    {
        double luma = 0.213 * material_reference::encode(input.get(x, 0, 0)) + 0.715 * material_reference::encode(input.get(x, 0, 1)) + 0.072 * material_reference::encode(input.get(x, 0, 2));
        for (int c = 0; c < 3; c++) check(near(material_reference::encode(out.get(x, 0, c)), luma, 1e-9), "twin saturate(0) is FE1 luma");
    }
    material_reference::Image same = material_reference::run(&input, copy, 1, false);
    defer same.free();
    for (int i = 0; i < 6; i++) check(near(same.px[i], input.px[i], 1e-12), "twin saturate(1) is the identity");
}

// Band of `width` ones (y-constant), so 8-bit tails keep their mass at large sigma.
struct Measure { double sigma; double worst; double mean; int level; double residual; }

fn int margin_for(double sigma, int level) @private
{
    int unit = 1 << level;
    int margin = (int)math::ceil(6 * sigma) + 4 * unit + 8;
    return (margin + unit - 1) / unit * unit;
}

fn double band_sigma(material::Plan plan, int phase, int band, bool quantize)
{
    int unit = 1 << plan.level;
    double sigma = math::max(plan.sigma_device, 1.0);
    int margin = margin_for(sigma, plan.level);
    int width = (2 * margin + band + unit - 1) / unit * unit;
    material_reference::Image input = material_reference::image(width, unit);
    defer input.free();
    int start = margin + phase;
    for (int y = 0; y < unit; y++) for (int x = start; x < start + band; x++) input.set(x, y, 1, 1, 1);
    material_reference::Image out = material_reference::run(&input, plan, 1, quantize);
    defer out.free();
    double centre = (double)start + (double)(band - 1) / 2;
    double mass = 0;
    double moment = 0;
    for (int x = 0; x < width; x++)
    {
        double v = out.get(x, 0, 0);
        mass += v;
        double offset = (double)x - centre;
        moment += v * offset * offset;
    }
    double variance = moment / mass - (double)(band * band - 1) / 12;
    return math::sqrt(variance);
}

fn Measure measure(double sigma, bool drop_subtraction)
{
    material::Plan plan = material::plan(sigma, 1);
    if (drop_subtraction)
    {
        plan.residual_variance = plan.sigma_device * plan.sigma_device / (double)(1 << (2 * plan.level));
        plan.gaussian = plan.residual_variance >= material::SKIP_VARIANCE;
    }
    int unit = 1 << plan.level;
    int band = math::max(1, (int)(sigma / 2));
    int stride = math::max(1, unit / 8);
    Measure m = { sigma, 0, 0, plan.level, plan.residual_variance };
    int count = 0;
    for (int phase = 0; phase < unit; phase += stride) // up to 8 phases per level grid
    {
        double error = math::abs(band_sigma(plan, phase, band, true) / sigma - 1);
        m.worst = math::max(m.worst, error);
        m.mean += error;
        count++;
    }
    m.mean /= count;
    return m;
}

fn void effective_sigma()
{
    foreach (sigma : SIGMAS)
    {
        Measure m = measure(sigma, false);
        if (m.worst > SIGMA_TOLERANCE) io::eprintfn("sigma %s: worst error %s", sigma, m.worst);
        check(m.worst <= SIGMA_TOLERANCE, "twin impulse sigma within 3% (8-bit sRGB levels, up to 8 phases)");
    }
    // Mutation guard: without the chain-variance subtraction, 24 and 36 miss.
    double[*] mutated = { 24, 36 };
    foreach (sigma : mutated)
    {
        check(measure(sigma, true).worst > SIGMA_TOLERANCE, "dropping the variance subtraction is caught");
    }
}

// Re-derive V_down(k) and V_down(k) + V_up(k) from the unquantised twin with
// an impulse, averaged over all 2^k phases, about the true impulse position.
struct Derived { double down; double total; }

fn Derived derive(int level)
{
    material::Plan plan = { .sigma_device = 0, .level = level };
    int unit = 1 << level;
    int margin = margin_for(2.0 * unit, level);
    int width = 2 * margin + unit;
    Derived d;
    for (int phase = 0; phase < unit; phase++)
    {
        material_reference::Image input = material_reference::image(width, unit);
        int at = margin + phase;
        for (int y = 0; y < unit; y++) input.set(at, y, 1, 1, 1);
        material_reference::Image low = material_reference::level(&input, plan, false);
        double mass = 0;
        double moment = 0;
        for (int j = 0; j < low.width; j++)
        {
            double position = j * (double)unit + (double)(unit - 1) / 2;
            double v = low.get(j, 0, 0);
            mass += v;
            moment += v * (position - at) * (position - at);
        }
        d.down += moment / mass;
        material_reference::Image out = material_reference::composite(&low, level, width, unit, 1, false);
        mass = 0;
        moment = 0;
        for (int x = 0; x < width; x++)
        {
            double v = out.get(x, 0, 0);
            mass += v;
            double offset = (double)(x - at);
            moment += v * offset * offset;
        }
        d.total += moment / mass;
        out.free();
        low.free();
        input.free();
    }
    d.down /= unit;
    d.total /= unit;
    return d;
}

fn void variance_table()
{
    for (int k = 0; k <= material::MAX_LEVEL; k++)
    {
        Derived d = derive(k);
        check(near(d.down, material::V_DOWN[k], 1e-6 * math::max(1.0, material::V_DOWN[k])), "twin re-derives V_down(k)");
        check(near(d.total, material::chain_variance(k), 1e-6 * material::chain_variance(k)), "twin re-derives V_down(k) + V_up(k)");
    }
}

// Step edge vs erf. The σ contract is the discrete kernel variance (the
// impulse check above); a discrete kernel of variance σ² is the pixel-binned
// continuous Gaussian of variance σ² - 1/12 (Sheppard), whose response to a
// pixel step at pixel centres is exactly Φ((x + 0.5 - edge) / s).
// encoded: |out - Φ| in sRGB-encoded units (what the 8-bit output shows);
// linear: the same in linear light. Near white one 8-bit sRGB code is
// 2.27/255 linear, so the quantised gate is in encoded units and the linear
// gate applies to the unquantised twin (filter shape alone).
struct Edge { double linear; double encoded; }

fn double phi(double z) => 0.5 * (1 + math::erf(z / math::sqrt(2.0)));

fn Edge edge_error(double sigma, bool quantize = true)
{
    material::Plan plan = material::plan(sigma, 1);
    int unit = 1 << plan.level;
    int margin = margin_for(sigma, plan.level);
    int width = 2 * margin;
    int stride = math::max(1, unit / 4); // up to 4 edge phases per level grid
    double parent = math::sqrt(sigma * sigma - 1.0 / 12);
    Edge worst;
    for (int phase = 0; phase < unit; phase += stride)
    {
        material_reference::Image input = material_reference::image(width, unit);
        int at = margin + phase;
        for (int y = 0; y < unit; y++) for (int x = at; x < width; x++) input.set(x, y, 1, 1, 1);
        material_reference::Image out = material_reference::run(&input, plan, 1, quantize);
        for (int x = 0; x < width; x++)
        {
            double expected = phi(((double)(x - at) + 0.5) / parent);
            double v = out.get(x, 0, 0);
            worst.linear = math::max(worst.linear, math::abs(v - expected));
            worst.encoded = math::max(worst.encoded, math::abs(material_reference::encode(v) - material_reference::encode(expected)));
        }
        out.free();
        input.free();
    }
    return worst;
}

fn void step_edge()
{
    foreach (sigma : SIGMAS)
    {
        Edge e = edge_error(sigma);
        check(e.encoded <= EDGE_TOLERANCE, "step edge vs erf <= 2/255 (8-bit sRGB levels, encoded)");
        Edge shape = edge_error(sigma, false);
        check(shape.linear <= SHAPE_TOLERANCE, "unquantised step edge vs erf <= 0.5/255 (linear light)");
    }
}

fn void run()
{
    pair_weights();
    level_table();
    saturate_matrix();
    variance_table();
    effective_sigma();
    step_edge();
}

// Focused entry only: measured table for the step report.
fn void report()
{
    io::printfn("sigma  k  sigma_r^2  pairs  worst_err  mean_err  no_subtract | edge*255 8-bit: enc  lin | unquantised: enc  lin");
    foreach (sigma : SIGMAS)
    {
        Measure m = measure(sigma, false);
        Measure bad = measure(sigma, true);
        Edge e = edge_error(sigma);
        Edge shape = edge_error(sigma, false);
        int pairs = material::gauss_pairs(m.residual).count;
        io::printfn("%5.0f  %d  %9.4f  %5d  %8.3f%%  %7.3f%%  %10.2f%% | %5.2f  %5.2f | %5.2f  %5.2f", sigma, m.level, m.residual, pairs, m.worst * 100, m.mean * 100, bad.worst * 100, e.encoded * 255, e.linear * 255, shape.encoded * 255, shape.linear * 255);
    }
    for (int k = 0; k <= material::MAX_LEVEL; k++)
    {
        Derived d = derive(k);
        io::printfn("k %d: twin V_down %.9f (table %.9f)  V_down+V_up %.9f (table %.9f)", k, d.down, material::V_DOWN[k], d.total, material::chain_variance(k));
    }
}
