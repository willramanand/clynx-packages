// Read-only GPUI Windows font policy/settings. Zed Industries, Apache-2.0.
// DirectWrite RenderingParams1 supplies independent grayscale contrast;
// no native object or OS pointer escapes these copied C3 values.
module platform::windows::dwrite @private;
import text @public;
import std::math;
alias SubpixelCreateFactory=fn int(uint,Guid*,Object**);
alias CreateRenderingParams=fn int(Object*,Object**);
alias RenderingFloat=fn float(Object*);
alias RenderingGeometry=fn uint(Object*);
alias SubpixelSystemQuery=fn int(uint,uint,void*,uint);
extern fn int subpixel_system_parameters(uint action,uint size,void* output,uint flags) @cname("SystemParametersInfoW");
SubpixelSystemQuery subpixel_system_query=&subpixel_system_parameters;
fn int subpixel_create_parameters(Object* factory,Object** output) @private
    => ((CreateRenderingParams)factory.table[10])(factory,output);
fn float subpixel_gamma(Object* params) @private => ((RenderingFloat)params.table[3])(params);
fn float subpixel_contrast(Object* params) @private => ((RenderingFloat)params.table[4])(params);
Guid grayscale_params_guid={0x94413cf4,0xa6fc,0x4248,{0x8b,0x50,0x66,0x74,0x34,0x8f,0xca,0xd3}};
fn int subpixel_params1(Object* params,Guid* guid,Object** output) @private
    => ((QueryObject)params.table[0])(params,guid,output);
fn float subpixel_grayscale_contrast(Object* params) @private => ((RenderingFloat)params.table[8])(params);
fn uint subpixel_geometry(Object* params) @private => ((RenderingGeometry)params.table[6])(params);
struct SubpixelSettingsApi
{
    SubpixelCreateFactory factory; CreateRenderingParams parameters;
    RenderingFloat gamma,contrast; RenderingGeometry geometry;
    QueryObject params1; RenderingFloat grayscale_contrast;
}
SubpixelSettingsApi subpixel_settings_api={&create_factory,&subpixel_create_parameters,&subpixel_gamma,&subpixel_contrast,&subpixel_geometry,&subpixel_params1,&subpixel_grayscale_contrast};
fn bool query_subpixel_rendering()
{
    uint value;
    // SPI_GETFONTSMOOTHINGTYPE; FE_FONTSMOOTHINGCLEARTYPE. Source defaults true on failure.
    return !subpixel_system_query(0x200a,0,&value,0) || value==2;
}
fn text::SubpixelSettings? query_subpixel_settings()
{
    Object* factory; Object* parameters; Object* extended; defer { release(&extended); release(&parameters); release(&factory); }
    if (!subpixel_settings_api.factory || !subpixel_settings_api.parameters || !subpixel_settings_api.gamma ||
        !subpixel_settings_api.contrast || !subpixel_settings_api.geometry || !subpixel_settings_api.params1 || !subpixel_settings_api.grayscale_contrast) return text::GLYPH_RASTER_UNAVAILABLE~;
    int status=subpixel_settings_api.factory(0,&factory_guid,&factory);
    if (!acquired(status,factory)) return text::GLYPH_RASTER_UNAVAILABLE~;
    // SDK IDWriteFactory::CreateRenderingParams slot10; RenderingParams getters slots3/4/6.
    status=subpixel_settings_api.parameters(factory,&parameters);
    if (!acquired(status,parameters)) return text::TEXT_FAILED~;
    // Params1 extends the eight base slots with GetGrayscaleEnhancedContrast.
    status=subpixel_settings_api.params1(parameters,&grayscale_params_guid,&extended);
    if (!acquired(status,extended)) return text::GLYPH_RASTER_UNAVAILABLE~;
    float grayscale_contrast=subpixel_settings_api.grayscale_contrast(extended);
    float gamma=subpixel_settings_api.gamma(parameters);
    float contrast=subpixel_settings_api.contrast(parameters);
    uint geometry=subpixel_settings_api.geometry(parameters);
    if (!math::is_finite(gamma) || gamma<=0 || geometry>2) return text::TEXT_FAILED~;
    text::SubpixelSettings value=text::subpixel_settings(gamma,contrast,geometry==2,grayscale_contrast);
    if (!value.valid()) return text::TEXT_FAILED~;
    return value;
}

module text;
import platform::windows::dwrite @public;
fn SubpixelSettings? read_subpixel_settings() @private => dwrite::query_subpixel_settings();
fn bool read_subpixel_rendering() @private => dwrite::query_subpixel_rendering();
