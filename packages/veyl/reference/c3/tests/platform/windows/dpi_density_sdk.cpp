// Independent typed Windows SDK oracle. Reads only the repository-authored
// MetricFont fixture; no production C3 layout/raster entry point is called.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <dwrite.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
extern "C" int dpi_metric_mask(const char* path,uint32_t length,float em,float density,
    float x,float y,uint32_t width,uint32_t height,unsigned char* output) {
    if (!path || !length || length>4095 || !output || !width || !height || width>2048 || height>1024) return 0;
    wchar_t wide[4096];
    int used=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,path,(int)length,wide,4095);
    if (!used) return 0; wide[used]=0;
    IDWriteFactory* factory=nullptr; IDWriteFontFile* file=nullptr;
    IDWriteFontFace* face=nullptr; IDWriteGlyphRunAnalysis* analysis=nullptr;
    HRESULT status=DWriteCreateFactory(DWRITE_FACTORY_TYPE_ISOLATED,__uuidof(IDWriteFactory),(IUnknown**)&factory);
    if (SUCCEEDED(status)) status=factory->CreateFontFileReference(wide,nullptr,&file);
    if (SUCCEEDED(status)) status=factory->CreateFontFace(DWRITE_FONT_FACE_TYPE_TRUETYPE,1,&file,0,DWRITE_FONT_SIMULATIONS_NONE,&face);
    UINT16 glyph=0; UINT32 scalar='m'; DWRITE_FONT_METRICS metrics={};
    if (SUCCEEDED(status)) { status=face->GetGlyphIndices(&scalar,1,&glyph); face->GetMetrics(&metrics); }
    DWRITE_GLYPH_RUN run={};
    run.fontFace=face; run.fontEmSize=em; run.glyphCount=1; run.glyphIndices=&glyph;
    FLOAT advance=em; DWRITE_GLYPH_OFFSET offset={}; run.glyphAdvances=&advance; run.glyphOffsets=&offset;
    FLOAT baseline=metrics.designUnitsPerEm ? em*metrics.ascent/metrics.designUnitsPerEm : 0;
    // IDWriteTextRenderer pixel snapping: identity transform, ppdip=density.
    FLOAT snapped=(FLOAT)(floor(((double)y+baseline)*density+0.5)/density);
    if (SUCCEEDED(status)) status=factory->CreateGlyphRunAnalysis(&run,density,nullptr,
        DWRITE_RENDERING_MODE_NATURAL_SYMMETRIC,DWRITE_MEASURING_MODE_NATURAL,x,snapped,&analysis);
    memset(output,0,(size_t)width*height);
    for (int kind=0;SUCCEEDED(status) && kind<2;kind++) {
        RECT bounds={}; status=analysis->GetAlphaTextureBounds((DWRITE_TEXTURE_TYPE)kind,&bounds);
        if (FAILED(status)) break;
        if (bounds.left<0) bounds.left=0; if (bounds.top<0) bounds.top=0;
        if (bounds.right>(LONG)width) bounds.right=(LONG)width; if (bounds.bottom>(LONG)height) bounds.bottom=(LONG)height;
        if (bounds.right<=bounds.left || bounds.bottom<=bounds.top) continue;
        uint32_t w=(uint32_t)(bounds.right-bounds.left),h=(uint32_t)(bounds.bottom-bounds.top),channels=kind ? 3U : 1U;
        uint32_t size=w*h*channels; unsigned char* bytes=(unsigned char*)malloc(size);
        if (!bytes) { status=E_OUTOFMEMORY; break; }
        status=analysis->CreateAlphaTexture((DWRITE_TEXTURE_TYPE)kind,&bounds,bytes,size);
        if (SUCCEEDED(status)) for (uint32_t row=0;row<h;row++) for (uint32_t col=0;col<w;col++) {
            uint32_t index=(row*w+col)*channels,coverage=bytes[index];
            if (kind) coverage=(coverage+bytes[index+1]+bytes[index+2]+1)/3;
            uint32_t target=((uint32_t)bounds.top+row)*width+(uint32_t)bounds.left+col;
            output[target]=(unsigned char)(coverage+output[target]*(255-coverage)/255);
        }
        free(bytes);
    }
    if (analysis) analysis->Release(); if (face) face->Release();
    if (file) file->Release(); if (factory) factory->Release();
    return SUCCEEDED(status) && glyph && metrics.designUnitsPerEm==1000;
}
