// CPU twin of the backdrop material chain (E-M step M2): dual-filter down
// passes, residual linear-sampled Gaussian (H then V), cubic B-spline
// composite read of level k, Filter Effects 1 saturate on straight encoded
// sRGB. Double precision; with `quantize` every stored level (input, each down
// pass, each Gaussian pass, final output) is rounded to 8-bit sRGB, as the GPU
// stores rgba8unorm-srgb and filters decoded linear values. Bilinear sampling
// is exact (GPU sub-texel weight precision is not modelled). RGB only; alpha
// and tint/noise/mask stages are outside the filter math. Original code; the
// algorithms are cited in src/render/material_math.c3.
module material_reference;
import render::material, std::math;

struct Image
{
    int width, height;
    double[] px; // linear RGB, 3 per pixel, row-major
}

fn Image image(int width, int height)
    => { width, height, mem::new_array(double, (usz)width * (usz)height * 3) };

fn void Image.free(&self)
{
    if (self.px.len) mem::free(self.px);
    self.px = {};
}

fn usz Image.index(&self, int x, int y) => ((usz)y * (usz)self.width + (usz)x) * 3;

fn void Image.set(&self, int x, int y, double r, double g, double b)
{
    usz i = self.index(x, y);
    self.px[i] = r;
    self.px[i + 1] = g;
    self.px[i + 2] = b;
}

fn double Image.get(&self, int x, int y, int channel) => self.px[self.index(x, y) + (usz)channel];

fn double encode(double value) => value <= 0.0031308 ? value * 12.92 : 1.055 * math::pow(value, 1.0 / 2.4) - 0.055;
fn double decode(double value) => value <= 0.04045 ? value / 12.92 : math::pow((value + 0.055) / 1.055, 2.4);
fn double clamp01(double value) => value > 0 ? (value < 1 ? value : 1) : 0;

// Linear value -> stored 8-bit sRGB code -> decoded linear.
fn double stored(double value) => decode(math::round(encode(clamp01(value)) * 255) / 255);

fn void Image.quantize(&self)
{
    foreach (&value : self.px) *value = stored(*value);
}

fn int clampi(int value, int high) @private => value < 0 ? 0 : (value > high ? high : value);

// Bilinear, clamp-to-edge, at continuous coordinates (texel t centre = t + 0.5).
fn double[3] Image.sample(&self, double x, double y)
{
    double tx = x - 0.5;
    double ty = y - 0.5;
    double fx0 = math::floor(tx);
    double fy0 = math::floor(ty);
    double fx = tx - fx0;
    double fy = ty - fy0;
    int x0 = clampi((int)fx0, self.width - 1);
    int x1 = clampi((int)fx0 + 1, self.width - 1);
    int y0 = clampi((int)fy0, self.height - 1);
    int y1 = clampi((int)fy0 + 1, self.height - 1);
    double[3] out;
    for (int c = 0; c < 3; c++)
    {
        double top = self.get(x0, y0, c) * (1 - fx) + self.get(x1, y0, c) * fx;
        double bottom = self.get(x0, y1, c) * (1 - fx) + self.get(x1, y1, c) * fx;
        out[c] = top * (1 - fy) + bottom * fy;
    }
    return out;
}

fn Image Image.copy(&self)
{
    Image result = image(self.width, self.height);
    result.px[..] = self.px[..];
    return result;
}

// Bjørge dual-filter down pass: destination texel centre c = 2j + 1 in source
// coordinates; 0.5 * S(c) + 0.125 * S(c +- 1, c +- 1).
fn Image down(Image* source, bool quantize)
{
    Image result = image((source.width + 1) / 2, (source.height + 1) / 2);
    for (int y = 0; y < result.height; y++)
    {
        for (int x = 0; x < result.width; x++)
        {
            double cx = 2.0 * x + 1;
            double cy = 2.0 * y + 1;
            double[3] centre = source.sample(cx, cy);
            double[3] a = source.sample(cx - 1, cy - 1);
            double[3] b = source.sample(cx + 1, cy - 1);
            double[3] c = source.sample(cx - 1, cy + 1);
            double[3] d = source.sample(cx + 1, cy + 1);
            usz i = result.index(x, y);
            for (int k = 0; k < 3; k++)
            {
                result.px[i + (usz)k] = 0.5 * centre[k] + 0.125 * (a[k] + b[k] + c[k] + d[k]);
            }
        }
    }
    if (quantize) result.quantize();
    return result;
}

// One separable linear-sampled Gaussian pass.
fn Image gauss(Image* source, material::GaussPairs* pairs, bool horizontal, bool quantize)
{
    Image result = image(source.width, source.height);
    double dx = horizontal ? 1 : 0;
    double dy = horizontal ? 0 : 1;
    for (int y = 0; y < result.height; y++)
    {
        for (int x = 0; x < result.width; x++)
        {
            double cx = x + 0.5;
            double cy = y + 0.5;
            double[3] sum = source.sample(cx, cy);
            for (int k = 0; k < 3; k++) sum[k] *= pairs.center;
            for (int p = 0; p < pairs.count; p++)
            {
                double o = pairs.offset[p];
                double[3] plus = source.sample(cx + dx * o, cy + dy * o);
                double[3] minus = source.sample(cx - dx * o, cy - dy * o);
                for (int k = 0; k < 3; k++) sum[k] += pairs.weight[p] * (plus[k] + minus[k]);
            }
            usz i = result.index(x, y);
            for (int k = 0; k < 3; k++) result.px[i + (usz)k] = sum[k];
        }
    }
    if (quantize) result.quantize();
    return result;
}

// Level-k texture after the down chain and the residual Gaussian.
fn Image level(Image* input, material::Plan plan, bool quantize)
{
    Image current = input.copy();
    if (quantize) current.quantize();
    for (int k = 0; k < plan.level; k++)
    {
        Image next = down(&current, quantize);
        current.free();
        current = next;
    }
    if (plan.gaussian)
    {
        material::GaussPairs pairs = material::gauss_pairs(plan.residual_variance);
        Image across = gauss(&current, &pairs, true, quantize);
        current.free();
        Image along = gauss(&across, &pairs, false, quantize);
        across.free();
        current = along;
    }
    return current;
}

fn double[3] saturate(double[3] linear, double[9]* matrix)
{
    double[3] e;
    for (int k = 0; k < 3; k++) e[k] = encode(clamp01(linear[k]));
    double[3] out;
    for (int r = 0; r < 3; r++)
    {
        double v = (*matrix)[r * 3] * e[0] + (*matrix)[r * 3 + 1] * e[1] + (*matrix)[r * 3 + 2] * e[2];
        out[r] = decode(clamp01(v));
    }
    return out;
}

// Composite read: device pixel (x, y) samples level k at (x + 0.5) / 2^k with
// the 2x2 bilinear-tap cubic B-spline (k = 0: the texel itself), then
// saturates.
fn Image composite(Image* source, int level, int width, int height, double saturation, bool quantize)
{
    Image result = image(width, height);
    double scale = (double)(1 << level);
    double[9] matrix = material::saturate_matrix(saturation);
    for (int y = 0; y < height; y++)
    {
        double ty = (y + 0.5) / scale - 0.5;
        double iy = math::floor(ty);
        material::BsplineTaps vy = material::bspline_taps(ty - iy);
        for (int x = 0; x < width; x++)
        {
            double tx = (x + 0.5) / scale - 0.5;
            double ix = math::floor(tx);
            material::BsplineTaps vx = material::bspline_taps(tx - ix);
            double[2] px = { ix + vx.offset0 + 0.5, ix + vx.offset1 + 0.5 };
            double[2] py = { iy + vy.offset0 + 0.5, iy + vy.offset1 + 0.5 };
            double[2] wx = { vx.weight0, vx.weight1 };
            double[2] wy = { vy.weight0, vy.weight1 };
            double[3] sum;
            if (level == 0)
            {
                sum = source.sample(x + 0.5, y + 0.5); // direct texel read
            }
            else
            {
                for (int b = 0; b < 2; b++)
                {
                    for (int a = 0; a < 2; a++)
                    {
                        double[3] s = source.sample(px[a], py[b]);
                        for (int k = 0; k < 3; k++) sum[k] += wx[a] * wy[b] * s[k];
                    }
                }
            }
            double[3] out = saturate(sum, &matrix);
            result.set(x, y, out[0], out[1], out[2]);
        }
    }
    if (quantize) result.quantize();
    return result;
}

// Full chain for `plan`; the copy plan reads the input texel unfiltered.
fn Image run(Image* input, material::Plan plan, double saturation, bool quantize)
{
    if (plan.copy)
    {
        Image result = input.copy();
        double[9] matrix = material::saturate_matrix(saturation);
        for (int y = 0; y < result.height; y++)
        {
            for (int x = 0; x < result.width; x++)
            {
                usz i = result.index(x, y);
                double[3] linear = { result.px[i], result.px[i + 1], result.px[i + 2] };
                if (quantize) for (int k = 0; k < 3; k++) linear[k] = stored(linear[k]);
                double[3] out = saturate(linear, &matrix);
                result.set(x, y, out[0], out[1], out[2]);
            }
        }
        if (quantize) result.quantize();
        return result;
    }
    Image blurred = level(input, plan, quantize);
    Image result = composite(&blurred, plan.level, input.width, input.height, saturation, quantize);
    blurred.free();
    return result;
}
