// Backdrop material filter math (E-M step M2): blur level chooser, chain
// variance table, residual Gaussian pair weights, saturate matrix and cubic
// B-spline taps. Pure, allocation-free and double precision; shared by the
// renderer chain (M3, which narrows to float for uniforms) and the CPU twin
// (tests/data/material_reference.c3). Original code. Algorithms:
// - Bjørge 2015, "Bandwidth-Efficient Rendering", SIGGRAPH course (dual
//   filter): downsample = 0.5*S(c) + 0.125 * four diagonal bilinear taps at
//   c +- half a destination texel (= one source texel).
// - Rákos 2010, "Efficient Gaussian blur with linear sampling": two discrete
//   taps folded into one bilinear fetch at their weighted mean offset.
// - Sigg & Hadwiger 2005, GPU Gems 2 ch. 20 "Fast Third-Order Texture
//   Filtering": cubic B-spline from two bilinear fetches per axis.
// - W3C Filter Effects Module Level 1, feColorMatrix type="saturate".
// Variances are per axis. "Device" values are in device px, "level" values
// in level-k texels (1 level-k texel = 2^k device px).
module render::material;
import std::math;

const double MAX_SIGMA = 128;      // σ_d clamp (device px); plan() reports it
const double LEVEL_SIGMA = 4;      // residual σ bound per level: σ_d / 2^k <= 4
const double COPY_SIGMA = 0.5;     // σ_d below this: nearest copy, no chain
const double SKIP_VARIANCE = 0.25; // residual level variance below this: no Gaussian passes
const int MAX_LEVEL = 5;           // 128 / 2^5 = 4
const int MAX_PAIRS = 8;           // uniform holds <= 8 pair weights
const int MAX_RADIUS = 2 * MAX_PAIRS;
const double RADIUS_SIGMAS = 4;    // Gaussian radius ceil(4 σ_r) <= 16 = 8 pairs

// Effective variance (device px²) of k dual-filter down passes. One pass is
// 0.5 box2 + 0.25 box2 shifted by +-1 source texel per axis: 1/4 + 1/2 = 3/4
// source px², and pass i runs on 2^(i-1) px texels: sum 3/4 * 4^(i-1) =
// (4^k - 1) / 4. Re-measured by the twin (tests/unit/material_math.c3).
const double[MAX_LEVEL + 1] V_DOWN = { 0.0, 0.75, 3.75, 15.75, 63.75, 255.75 };
// Effective variance (device px²) of the cubic B-spline composite read of
// level k >= 1: B3 = four unit boxes, 4/12 level texel², i.e. 4^k / 3. At
// k = 0 the composite reads the texel directly (the B-spline at integer phase
// would add a fixed 1/6, 2/3, 1/6 blur, 1/3 px², visibly non-Gaussian at
// σ 1), so V_up(0) = 0. Twin re-checked.
const double[MAX_LEVEL + 1] V_UP = { 0.0, 4.0 / 3, 16.0 / 3, 64.0 / 3, 256.0 / 3, 1024.0 / 3 };

fn double chain_variance(int level) => V_DOWN[level] + V_UP[level];

struct Plan
{
    double sigma_device;      // σ_css * scale, clamped to MAX_SIGMA
    bool clamped;             // feeds the material_clamped counter
    bool copy;                // σ_d < COPY_SIGMA (or NaN / negative): no chain
    int level;                // k down passes
    double residual_variance; // σ_r² in level texel²; >= 0.25 for every non-copy plan()
    bool gaussian;            // residual_variance >= SKIP_VARIANCE: run H+V passes
}

// Smallest k >= 1 with σ_d / 2^k <= 4. Below the floor of the k = 1 chain
// (σ_d² < V(1) + 0.25 * 4, σ_d < ~1.756) the Gaussian runs at device
// resolution instead (k = 0): the k = 1 chain alone already spreads σ ~1.44.
fn int level_for(double sigma_device)
{
    if (sigma_device * sigma_device < chain_variance(1) + SKIP_VARIANCE * 4) return 0;
    for (int k = 1; k < MAX_LEVEL; k++)
    {
        if (sigma_device <= LEVEL_SIGMA * (double)(1 << k)) return k;
    }
    return MAX_LEVEL;
}

// σ_r² = (σ_d² - V_down(k) - V_up(k)) / 4^k, in level-k texel². Negative
// only when called directly with a level too deep for σ_d.
<*
 @require level >= 0 && level <= MAX_LEVEL
*>
fn double residual_variance(double sigma_device, int level)
    => (sigma_device * sigma_device - chain_variance(level)) / (double)(1 << (2 * level));

fn Plan plan(double sigma_css, double scale)
{
    Plan result;
    double sigma = sigma_css * scale;
    if (!(sigma >= COPY_SIGMA))
    {
        result.copy = true;
        result.sigma_device = sigma > 0 ? sigma : 0;
        return result;
    }
    if (sigma > MAX_SIGMA) { sigma = MAX_SIGMA; result.clamped = true; }
    result.sigma_device = sigma;
    result.level = level_for(sigma);
    result.residual_variance = residual_variance(sigma, result.level);
    result.gaussian = result.residual_variance >= SKIP_VARIANCE;
    return result;
}

// One-sided linear-sampled Gaussian: out = center * S(0) + sum over pairs of
// weight * (S(+offset) + S(-offset)). Pair p folds discrete taps 2p+1, 2p+2.
struct GaussPairs
{
    int radius;
    int count;
    double center;
    double[MAX_PAIRS] weight;
    double[MAX_PAIRS] offset;
}

fn double sampled_variance(double spread, int radius) @private
{
    double sum = 1;
    double moment = 0;
    for (int i = 1; i <= radius; i++)
    {
        double w = math::exp(-(double)(i * i) / (2 * spread * spread));
        sum += 2 * w;
        moment += 2 * (double)(i * i) * w;
    }
    return moment / sum;
}

// Discrete Gaussian of radius ceil(4σ_r) (capped at MAX_RADIUS; σ_r <= 4 by
// the level choice, so it always fits 8 pairs), whose spread parameter is
// solved so the truncated, sampled kernel's variance equals `variance` exactly
// (plain sampling at σ_r undershoots for σ_r < 1: σ_r = 0.5 gives 0.214
// instead of 0.25). A 3σ radius cuts the tail at Φ(-3) = 0.00135, which the
// 8-bit sRGB output shows as up to 2.7 codes near black (twin, σ 128).
// Non-positive variance -> identity.
fn GaussPairs gauss_pairs(double variance)
{
    GaussPairs result;
    result.center = 1;
    if (!(variance > 0)) return result;
    // Clamp in double before the cast: a huge or infinite variance must not
    // overflow the int conversion.
    int radius = (int)math::min(math::ceil(RADIUS_SIGMAS * math::sqrt(variance)), (double)MAX_RADIUS);
    if (radius < 1) radius = 1;
    double target = variance;
    double limit = (double)(radius * (radius + 1)) / 3; // uniform kernel bound
    if (target > limit * 0.999999) target = limit * 0.999999;
    double low = 1e-6;
    double high = math::sqrt(variance);
    while (sampled_variance(high, radius) < target) high *= 2;
    for (int step = 0; step < 200 && high - low > 1e-15 * high; step++)
    {
        double middle = (low + high) / 2;
        if (sampled_variance(middle, radius) < target)
        {
            low = middle;
        }
        else
        {
            high = middle;
        }
    }
    double spread = (low + high) / 2;
    double[MAX_RADIUS + 2] taps;
    double sum = 1;
    taps[0] = 1;
    for (int i = 1; i <= radius; i++)
    {
        taps[i] = math::exp(-(double)(i * i) / (2 * spread * spread));
        sum += 2 * taps[i];
    }
    for (int i = 0; i <= radius; i++) taps[i] /= sum;
    result.radius = radius;
    result.center = taps[0];
    result.count = (radius + 1) / 2;
    for (int p = 0; p < result.count; p++)
    {
        int near = 2 * p + 1;
        double a = taps[near];
        double b = near + 1 <= radius ? taps[near + 1] : 0;
        result.weight[p] = a + b;
        result.offset[p] = ((double)near * a + (double)(near + 1) * b) / (a + b);
    }
    return result;
}

// Filter Effects 1 saturate matrix, row-major 3x3 on straight encoded sRGB.
// s = 1 is the identity, s = 0 maps every row to luma (0.213, 0.715, 0.072).
fn double[9] saturate_matrix(double s)
{
    return {
        0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s,
        0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s,
        0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s,
    };
}

// Uniform cubic B-spline weights for texels i-1, i, i+1, i+2 at fraction f
// in [0, 1) past texel i.
fn double[4] bspline_weights(double f)
{
    double g = 1 - f;
    return {
        g * g * g / 6,
        (3 * f * f * f - 6 * f * f + 4) / 6,
        (-3 * f * f * f + 3 * f * f + 3 * f + 1) / 6,
        f * f * f / 6,
    };
}

// Two bilinear taps per axis reproducing bspline_weights(f): tap n reads at
// texel position i + offset_n (offset0 in [-1, 0], offset1 in [1, 2]).
struct BsplineTaps { double weight0, weight1, offset0, offset1; }

fn BsplineTaps bspline_taps(double f)
{
    double[4] w = bspline_weights(f);
    double first = w[0] + w[1];
    double second = w[2] + w[3];
    return { first, second, -1 + w[1] / first, 1 + w[3] / second };
}
