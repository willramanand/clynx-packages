module gpu;
import std::math, input, text, image;

// Typed application policy; raw backend values remain private to adapters.
enum BackendPreference : uint { AUTO, WINDOWS_D3D12_FIRST }

excuse { INITIALIZATION_FAILED, RENDER_FAILED, INVALID_SCENE, WRONG_THREAD }
// Eight float4 attributes: rect, color0, atlas/payload, original shape,
// radius/stroke/modes, color1, gradient direction/stops and corner radii.
// Triangle mode (2) uses shape.xy/zw and radius/stroke
// for its three client-pixel points; rect is its clipped bounding rectangle.
// Subpixel mode (7): RGB0 coverage in the shared image atlas (linear view);
// color0 is linear foreground/opacity, color1 is gamma ratios, gradient.xy
// carries contrast/BGR. Other shape, paint and stop fields remain zero.
// Grayscale glyph mode (8): A8 text atlas; color1 gamma ratios and gradient.x
// independent grayscale contrast. Generic mode0 masks keep raw coverage.
// Shape coordinates remain in client pixels when rect
// coordinates are converted to clip space by the renderer.
// Sprite paint_mode3: actual transformed origin, X edge, Y edge occupy
// shape4 + radius/stroke; corner4 is world clip left/top/right/bottom.
// Image paint_mode4: linear sampled RGB luma before tint; mode5 combines both.
// Background paint_mode6 PatternSlash / 7 Checkerboard: see valid_shape.
struct Quad
{
    float x, y, width, height, r, g, b, a, u, v, uw, vh;
    float shape_x, shape_y, shape_width, shape_height, radius, stroke, image_mode, paint_mode;
    float color1_r,color1_g,color1_b,color1_a,gradient_x,gradient_y,stop0,stop1;
    float corner_tl,corner_tr,corner_br,corner_bl;
    // CPU batch selector, outside the eight shader attributes.
    uint image_page;
}
$assert Quad::size == 132 && $reflect(Quad.r).offset == 16 && $reflect(Quad.u).offset == 32 &&
    $reflect(Quad.shape_x).offset == 48 && $reflect(Quad.radius).offset == 64 && $reflect(Quad.color1_r).offset == 80 && $reflect(Quad.gradient_x).offset == 96 && $reflect(Quad.corner_tl).offset == 112 && $reflect(Quad.image_page).offset == 128 : "Quad retains eight shader float4 attributes followed by CPU page selector";
alias Input = input::Batch;
const QUAD_CAPACITY = 8192;
// Shared UI/renderer admission: bound derived f32 phase and reciprocal width,
// rather than imposing an arbitrary minimum authored border width.
fn bool dash_range(float width,float height,float top,float right,float bottom,float left) @private
{
    double maximum=0;
    float[4] widths={top,right,bottom,left};
    foreach (value : widths)
    {
        if (!math::is_finite(value) || value<0) return false;
        if (value>0) maximum=math::max(maximum,1.0/(3*(double)value));
    }
    double perimeter=2*((double)width+height)+3.141592653589793*math::min((double)width,(double)height);
    double limit=(double)float::max/16;
    return math::is_finite(width) && math::is_finite(height) && width>=0 && height>=0 && maximum<=limit && maximum*perimeter<=limit;
}
// RGBA image (image_mode 1) source run: gradient.xy = untrimmed sprite origin,
// stop0/stop1 = its texel size; all zero = clamp to the uv run. Filtering clamps
// to this run, so it must lie in its page and contain the sampled uv run.
fn bool valid_source_run(Quad q) @private
{
    if (!q.gradient_x && !q.gradient_y && !q.stop0 && !q.stop1) return true;
    float[4] lanes={q.gradient_x,q.gradient_y,q.stop0,q.stop1};
    foreach (value : lanes) if (!math::is_finite(value)) return false;
    float width=q.image_page ? (float)image::MAX_DIMENSION : (float)image::WIDTH;
    float height=q.image_page ? (float)image::MAX_DIMENSION : (float)image::HEIGHT;
    // 1/1024 texel absorbs float rounding of clip offsets added to integer origins.
    float slack=1.0f/1024;
    return q.gradient_x>=0 && q.gradient_y>=0 && q.stop0>0 && q.stop1>0 &&
        q.gradient_x+q.stop0<=width && q.gradient_y+q.stop1<=height &&
        q.u>=q.gradient_x-slack && q.v>=q.gradient_y-slack &&
        q.u+q.uw<=q.gradient_x+q.stop0+slack && q.v+q.vh<=q.gradient_y+q.stop1+slack;
}
fn bool has_corners(Quad q) @private => q.corner_tl || q.corner_tr || q.corner_br || q.corner_bl;
fn bool valid_corners(Quad q) @private
{
    if (!math::is_finite(q.corner_tl) || !math::is_finite(q.corner_tr) || !math::is_finite(q.corner_br) || !math::is_finite(q.corner_bl)) return false;
    if (q.corner_tl<0 || q.corner_tr<0 || q.corner_br<0 || q.corner_bl<0 || (has_corners(q) && q.radius)) return false;
    if (q.image_mode == 2) return !has_corners(q);
    float half=math::min(q.shape_width,q.shape_height)/2;
    return q.corner_tl<=half && q.corner_tr<=half && q.corner_br<=half && q.corner_bl<=half;
}
fn bool valid_shadow(Quad q) @private
{
    if (q.paint_mode || (q.image_mode == 3 && (q.u || q.v || q.uw || q.vh)) || q.radius<0 || q.stroke<0 || q.stroke>256 || q.r<0 || q.r>1 || q.g<0 || q.g>1 || q.b<0 || q.b>1 || q.a<0 || q.a>1 || q.shape_width<0 || q.shape_height<0 || q.shape_width>1000000 || q.shape_height>1000000 || math::abs(q.shape_x)>1000000 || math::abs(q.shape_y)>1000000 || math::abs(q.shape_x+q.shape_width)>1000000 || math::abs(q.shape_y+q.shape_height)>1000000 || q.radius>math::min(q.shape_width,q.shape_height)/2) return false;
    if (q.image_mode == 3)
    {
        if (!q.shape_width || !q.shape_height || q.color1_r || q.color1_g || q.color1_b || q.color1_a || q.gradient_x || q.gradient_y || q.stop0 || q.stop1) return false;
        float margin=3*q.stroke;
        return q.x>=q.shape_x-margin && q.y>=q.shape_y-margin && q.x+q.width<=q.shape_x+q.shape_width+margin && q.y+q.height<=q.shape_y+q.shape_height+margin;
    }
    if (!math::is_finite(q.color1_r) || !math::is_finite(q.color1_g) || !math::is_finite(q.color1_b) || !math::is_finite(q.color1_a) || !math::is_finite(q.gradient_x) || q.gradient_x<0 || q.gradient_y || q.stop0 || q.stop1 || q.color1_b<=0 || q.color1_a<=0 || q.color1_b>1000000 || q.color1_a>1000000 || math::abs(q.color1_r)>1000000 || math::abs(q.color1_g)>1000000 || math::abs(q.color1_r+q.color1_b)>1000000 || math::abs(q.color1_g+q.color1_a)>1000000 || q.gradient_x>math::min(q.color1_b,q.color1_a)/2) return false;
    float element_half=math::min(q.color1_b,q.color1_a)/2;
    if (q.u<0 || q.v<0 || q.uw<0 || q.vh<0 || q.u>element_half || q.v>element_half || q.uw>element_half || q.vh>element_half || ((q.u || q.v || q.uw || q.vh) && q.gradient_x)) return false;
    return q.x>=q.color1_r && q.y>=q.color1_g && q.x+q.width<=q.color1_r+q.color1_b && q.y+q.height<=q.color1_g+q.color1_a;
}

fn bool valid_shape(Quad q) @private
{
    if(q.paint_mode==3 || q.paint_mode==5)
    {
        if((q.image_mode!=0 && q.image_mode!=1 && q.image_mode!=7 && q.image_mode!=8) || (q.paint_mode==5 && q.image_mode!=1))return false;
        float[10] values={q.shape_x,q.shape_y,q.shape_width,q.shape_height,q.radius,q.stroke,q.corner_tl,q.corner_tr,q.corner_br,q.corner_bl};
        foreach(value:values)if(!math::is_finite(value) || math::abs(value)>float::max/16)return false;
        if(q.corner_tl!=q.x || q.corner_tr!=q.y || q.corner_br<q.corner_tl || q.corner_bl<q.corner_tr)return false;
        double area=(double)q.shape_width*q.stroke-(double)q.shape_height*q.radius;
        if(!area)return false;
        q.shape_x=0;q.shape_y=0;q.shape_width=0;q.shape_height=0;q.radius=0;q.stroke=0;
        q.corner_tl=0;q.corner_tr=0;q.corner_br=0;q.corner_bl=0;q.paint_mode=0;
        return valid_shape(q);
    }
    if(q.paint_mode==4)
    {
        if(q.image_mode!=1)return false;
        q.paint_mode=0;return valid_shape(q);
    }
    if (!math::is_finite(q.shape_x) || !math::is_finite(q.shape_y) ||
        !math::is_finite(q.shape_width) || !math::is_finite(q.shape_height) ||
        !math::is_finite(q.radius) || !math::is_finite(q.stroke) || !valid_corners(q)) return false;
    if (q.image_mode == 7 || q.image_mode == 8)
    {
        text::SubpixelSettings settings={{q.color1_r,q.color1_g,q.color1_b,q.color1_a},q.image_mode==7 ? q.gradient_x : 0,q.gradient_y==1,q.image_mode==8 ? q.gradient_x : 0};
        return settings.valid() && (q.image_mode==8 ? q.gradient_y==0 : (q.gradient_y==0 || q.gradient_y==1)) && !q.paint_mode && !q.shape_x && !q.shape_y && !q.shape_width && !q.shape_height && !q.radius && !q.stroke && !q.stop0 && !q.stop1 && !has_corners(q) && q.r>=0 && q.r<=1 && q.g>=0 && q.g<=1 && q.b>=0 && q.b<=1 && q.a>=0 && q.a<=1;
    }
    if (q.image_mode == 3 || q.image_mode == 4) return valid_shadow(q);
    if (q.image_mode == 6)
    {
        if (q.paint_mode || q.radius || q.stroke<1 || q.stroke>128 || q.shape_width<0 || q.shape_width>1000000 || q.shape_height != 3*q.stroke || math::abs(q.shape_x)>1000000 || math::abs(q.shape_y)>1000000 || math::abs(q.shape_x+q.shape_width)>1000000 || math::abs(q.shape_y+q.shape_height)>1000000 || q.u || q.v || q.uw || q.vh || q.color1_r || q.color1_g || q.color1_b || q.color1_a || q.gradient_x || q.gradient_y || q.stop0 || q.stop1 || has_corners(q)) return false;
        return q.r>=0 && q.r<=1 && q.g>=0 && q.g<=1 && q.b>=0 && q.b<=1 && q.a>=0 && q.a<=1 && q.x>=q.shape_x && q.y>=q.shape_y && q.x+q.width<=q.shape_x+q.shape_width && q.y+q.height<=q.shape_y+q.shape_height;
    }
    if (q.image_mode == 5)
    {
        if (q.paint_mode || q.radius || (q.stroke != 0 && q.stroke != 1) || q.shape_width<0 || q.shape_height<0 || q.u<0 || q.v<0 || q.uw<0 || q.vh<0 || q.u>1000000 || q.v>1000000 || q.uw>1000000 || q.vh>1000000 || q.color1_r || q.color1_g || q.color1_b || q.color1_a || q.gradient_x || q.gradient_y || q.stop0 || q.stop1) return false;
        if (q.stroke == 1 && !dash_range(q.shape_width,q.shape_height,q.u,q.v,q.uw,q.vh)) return false;
        return math::is_finite(q.shape_x+q.shape_width) && math::is_finite(q.shape_y+q.shape_height) && q.x>=q.shape_x && q.y>=q.shape_y && q.x+q.width<=q.shape_x+q.shape_width && q.y+q.height<=q.shape_y+q.shape_height;
    }
    if (q.paint_mode != 0 && q.paint_mode != 1 && q.paint_mode != 2 && q.paint_mode != 6 && q.paint_mode != 7) return false;
    if (q.paint_mode == 6 || q.paint_mode == 7)
    {
        // GPUI PatternSlash(6): gradient.xy = width, interval. Checkerboard(7):
        // gradient.x = cell size. Device-pixel parameters, linear solid color.
        if (q.image_mode || q.color1_r || q.color1_g || q.color1_b || q.color1_a || q.stop0 || q.stop1 || q.shape_width<=0 || q.shape_height<=0) return false;
        if (!math::is_finite(q.gradient_x) || !math::is_finite(q.gradient_y) || q.gradient_x<0 || q.gradient_y<0 || q.gradient_x>1000000 || q.gradient_y>1000000) return false;
        // Nonzero lengths are at least one 1/255 quantization step.
        float step=1.0f/255;
        if ((q.gradient_x && q.gradient_x<step) || (q.gradient_y && q.gradient_y<step)) return false;
        if (q.paint_mode == 6 ? q.gradient_x+q.gradient_y<step : (q.gradient_x<step || q.gradient_y)) return false;
        if (q.r<0 || q.r>1 || q.g<0 || q.g>1 || q.b<0 || q.b>1 || q.a<0 || q.a>1) return false;
    }
    else if (!q.paint_mode)
    {
        if (q.color1_r || q.color1_g || q.color1_b || q.color1_a) return false;
        if (q.image_mode == 1 ? !valid_source_run(q) : (q.gradient_x || q.gradient_y || q.stop0 || q.stop1)) return false;
    }
    else
    {
        if (q.image_mode || !math::is_finite(q.color1_r) || !math::is_finite(q.color1_g) || !math::is_finite(q.color1_b) || !math::is_finite(q.color1_a) || !math::is_finite(q.gradient_x) || !math::is_finite(q.gradient_y) || !math::is_finite(q.stop0) || !math::is_finite(q.stop1)) return false;
        if (q.a<0 || q.a>1 || q.color1_a<0 || q.color1_a>1 || q.stop0<0 || q.stop1>1 || q.stop0>q.stop1 || math::abs(q.gradient_x*q.gradient_x+q.gradient_y*q.gradient_y-1)>0.0001f || q.shape_width<=0 || q.shape_height<=0) return false;
        if (q.paint_mode == 1 && (q.r<0 || q.r>1 || q.g<0 || q.g>1 || q.b<0 || q.b>1 || q.color1_r<0 || q.color1_r>1 || q.color1_g<0 || q.color1_g>1 || q.color1_b<0 || q.color1_b>1)) return false;
        if (q.paint_mode == 2 && (q.r<0 || q.r>1.00001f || math::abs(q.g)>1 || math::abs(q.b)>1 || q.color1_r<0 || q.color1_r>1.00001f || math::abs(q.color1_g)>1 || math::abs(q.color1_b)>1)) return false;
    }
    if (q.image_mode == 2)
    {
        double area=((double)q.shape_width-q.shape_x)*((double)q.stroke-q.shape_y)-((double)q.shape_height-q.shape_y)*((double)q.radius-q.shape_x);
        float left=math::min(q.shape_x,math::min(q.shape_width,q.radius));
        float top=math::min(q.shape_y,math::min(q.shape_height,q.stroke));
        float right=math::max(q.shape_x,math::max(q.shape_width,q.radius));
        float bottom=math::max(q.shape_y,math::max(q.shape_height,q.stroke));
        return area > 0 && left >= -1000000 && top >= -1000000 && right <= 1000000 && bottom <= 1000000 &&
            q.x >= left && q.y >= top && q.x+q.width <= right && q.y+q.height <= bottom && !q.u && !q.v && !q.uw && !q.vh;
    }
    if (q.radius < 0 || q.stroke < 0 || q.shape_width < 0 || q.shape_height < 0 || (q.image_mode != 0 && q.image_mode != 1)) return false;
    if (q.image_mode && (q.radius || q.stroke)) return false;
    if (!q.radius && !q.stroke && !q.paint_mode && !has_corners(q)) return true;
    float half = (q.shape_width < q.shape_height ? q.shape_width : q.shape_height) / 2;
    return q.radius <= half && q.stroke <= half &&
        math::is_finite(q.shape_x + q.shape_width) && math::is_finite(q.shape_y + q.shape_height) &&
        q.x >= q.shape_x && q.y >= q.shape_y &&
        q.x + q.width <= q.shape_x + q.shape_width && q.y + q.height <= q.shape_y + q.shape_height &&
        (q.image_mode == 1 || (!q.u && !q.v && !q.uw && !q.vh));
}
fn bool valid_quad(Quad q) @private =>
    math::is_finite(q.x) && math::is_finite(q.y) && math::is_finite(q.width) && math::is_finite(q.height) &&
    q.width >= 0 && q.height >= 0 && math::is_finite(q.x + q.width) && math::is_finite(q.y + q.height) &&
    math::is_finite(q.r) && math::is_finite(q.g) && math::is_finite(q.b) && math::is_finite(q.a) &&
    math::is_finite(q.u) && math::is_finite(q.v) && math::is_finite(q.uw) && math::is_finite(q.vh) &&
    ((q.image_mode == 4 || q.image_mode == 5 || q.image_mode == 6) || (q.u >= 0 && q.v >= 0 && q.u < ((q.image_mode && q.image_mode!=8) ? (q.image_page ? image::MAX_DIMENSION : image::WIDTH) : text::WIDTH) && q.v < ((q.image_mode && q.image_mode!=8) ? (q.image_page ? image::MAX_DIMENSION : image::HEIGHT) : text::HEIGHT) &&
    q.uw >= 0 && q.vh >= 0 && q.u + q.uw <= ((q.image_mode && q.image_mode!=8) ? (q.image_page ? image::MAX_DIMENSION : image::WIDTH) : text::WIDTH) &&
    q.v + q.vh <= ((q.image_mode && q.image_mode!=8) ? (q.image_page ? image::MAX_DIMENSION : image::HEIGHT) : text::HEIGHT))) && valid_shape(q);
fn void? validate_scene(Quad[] quads, char[] pixels = {}, char[] image_pixels = {}, image::Page[] image_pages = {})
{
    if (quads.len > QUAD_CAPACITY) return INVALID_SCENE~;
    if (pixels.len && pixels.len != text::WIDTH * text::HEIGHT) return INVALID_SCENE~;
    if (pixels.len && pixels[0] != 255) return INVALID_SCENE~;
    if (image_pixels.len && image_pixels.len != image::WIDTH * image::HEIGHT * image::CHANNELS) return INVALID_SCENE~;
    if (image_pages.len>image::EXTRA_PAGE_LIMIT) return INVALID_SCENE~;
    sz extra_bytes=0;
    foreach (page : image_pages)
    {
        if (!page.width || !page.height || page.width>image::MAX_DIMENSION || page.height>image::MAX_DIMENSION || page.pixels.len!=(sz)page.width*page.height*4 || page.pixels.len>image::EXTRA_PAGE_BYTES-extra_bytes) return INVALID_SCENE~;
        extra_bytes+=page.pixels.len;
    }
    foreach (quad : quads)
    {
        if (quad.image_page)
        {
            if (quad.image_mode!=1 || quad.image_page>image_pages.len) return INVALID_SCENE~;
            image::Page page=image_pages[quad.image_page-1];
            if (quad.u+quad.uw>page.width || quad.v+quad.vh>page.height) return INVALID_SCENE~;
            if (quad.gradient_x+quad.stop0>page.width || quad.gradient_y+quad.stop1>page.height) return INVALID_SCENE~;
        }
        if (!valid_quad(quad) || ((quad.image_mode == 1 || quad.image_mode == 7) && !quad.image_page && !image_pixels.len) ||
            ((!quad.image_mode || quad.image_mode==8) && !pixels.len && (quad.image_mode==8 || quad.u || quad.v || quad.uw || quad.vh))) return INVALID_SCENE~;
    }
}
