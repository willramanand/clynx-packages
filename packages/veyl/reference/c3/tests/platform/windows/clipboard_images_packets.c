// Exact SDK COM vtables against app-owned fake objects; no clipboard access.
#include "../../../src/platform/windows/native/clipboard_images.h"
#include <stdio.h>
static int fail_stage,busy,refs,blocks,inits,uninitializes,nested;static HRESULT init_result=S_OK;static ClipboardPng* caller;
static IWICImagingFactory factory;static IWICBitmapEncoder encoder;static IWICBitmapFrameEncode frame;static IPropertyBag2 options;static IStream stream;
static const ClipboardImageApi* api;static const unsigned char rgba[]={255,1,2,255,3,254,4,128};
static void check(int yes,int code){if(!yes){fprintf(stderr,"Clipboard image fake failed: %d\n",code);exit(code);}}
static HRESULT WINAPI initialize(LPVOID reserved,DWORD mode){check(!reserved&&mode==COINIT_APARTMENTTHREADED,1);inits++;return init_result;}
static void WINAPI uninitialize(void){check(!refs&&caller->bytes==(unsigned char*)(uintptr_t)777&&busy,2);uninitializes++;}
static void* allocate(size_t size){if((size==sizeof(rgba)&&fail_stage==10)||(size==6&&fail_stage==16))return NULL;blocks++;return malloc(size);}
static void release_memory(void* data){if(data){blocks--;free(data);}}
static ULONG STDMETHODCALLTYPE release_factory(IWICImagingFactory* self){check(self==&factory,3);refs--;return 0;}
static ULONG STDMETHODCALLTYPE release_encoder(IWICBitmapEncoder* self){check(self==&encoder,4);refs--;return 0;}
static ULONG STDMETHODCALLTYPE release_frame(IWICBitmapFrameEncode* self){check(self==&frame,5);refs--;return 0;}
static ULONG STDMETHODCALLTYPE release_options(IPropertyBag2* self){check(self==&options,6);refs--;return 0;}
static ULONG STDMETHODCALLTYPE release_stream(IStream* self){check(self==&stream,7);refs--;return 0;}
static HRESULT WINAPI create(REFCLSID cls,LPUNKNOWN outer,DWORD context,REFIID iid,LPVOID* output){
 check(IsEqualGUID(cls,&CLSID_WICImagingFactory)&&!outer&&context==CLSCTX_INPROC_SERVER&&IsEqualGUID(iid,&IID_IWICImagingFactory),8);refs++;*output=&factory;
 if(nested){ClipboardPng unchanged={.bytes=(unsigned char*)(uintptr_t)123};check(clipboard_png(api,1,2,1,rgba,sizeof(rgba),&unchanged,&busy)==-2&&unchanged.bytes==(unsigned char*)(uintptr_t)123,9);}
 return fail_stage==1?E_FAIL:S_OK;
}
static HRESULT WINAPI create_stream(HGLOBAL memory,BOOL own,LPSTREAM* output){check(!memory&&own,10);refs++;*output=&stream;return fail_stage==2?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE create_encoder(IWICImagingFactory* self,REFGUID format,const GUID* vendor,IWICBitmapEncoder** output){check(self==&factory&&IsEqualGUID(format,&GUID_ContainerFormatPng)&&!vendor,11);refs++;*output=&encoder;return fail_stage==3?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE initialize_encoder(IWICBitmapEncoder* self,IStream* source,WICBitmapEncoderCacheOption cache){check(self==&encoder&&source==&stream&&cache==WICBitmapEncoderNoCache,12);return fail_stage==4?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE create_frame(IWICBitmapEncoder* self,IWICBitmapFrameEncode** output,IPropertyBag2** properties){check(self==&encoder,13);refs+=2;*output=&frame;*properties=&options;return fail_stage==5?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE initialize_frame(IWICBitmapFrameEncode* self,IPropertyBag2* properties){check(self==&frame&&properties==&options,14);return fail_stage==6?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE set_size(IWICBitmapFrameEncode* self,UINT width,UINT height){check(self==&frame&&width==2&&height==1,15);return fail_stage==7?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE set_format(IWICBitmapFrameEncode* self,WICPixelFormatGUID* format){check(self==&frame&&IsEqualGUID(format,&GUID_WICPixelFormat32bppBGRA),16);if(fail_stage==9)*format=GUID_WICPixelFormat24bppBGR;return fail_stage==8?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE pixels(IWICBitmapFrameEncode* self,UINT rows,UINT stride,UINT size,BYTE* bytes){static const BYTE bgra[]={2,1,255,255,4,254,3,128};check(self==&frame&&rows==1&&stride==8&&size==8&&!memcmp(bytes,bgra,8),17);return fail_stage==11?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE commit_frame(IWICBitmapFrameEncode* self){check(self==&frame,18);return fail_stage==12?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE commit_encoder(IWICBitmapEncoder* self){check(self==&encoder,19);return fail_stage==13?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE stat_stream(IStream* self,STATSTG* output,DWORD flags){check(self==&stream&&flags==STATFLAG_NONAME,20);memset(output,0,sizeof(*output));output->cbSize.QuadPart=fail_stage==15?4*1024*1024+1:6;return fail_stage==14?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE seek_stream(IStream* self,LARGE_INTEGER position,DWORD mode,ULARGE_INTEGER* result){check(self==&stream&&!position.QuadPart&&mode==STREAM_SEEK_SET&&!result,21);return fail_stage==17?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE read_stream(IStream* self,void* output,ULONG count,ULONG* copied){check(self==&stream&&count==6,22);memcpy(output,"\x89PNG\r\n",6);*copied=fail_stage==19?5:6;return fail_stage==18?E_FAIL:S_OK;}
static IWICImagingFactoryVtbl factory_table={.Release=release_factory,.CreateEncoder=create_encoder};
static IWICBitmapEncoderVtbl encoder_table={.Release=release_encoder,.Initialize=initialize_encoder,.CreateNewFrame=create_frame,.Commit=commit_encoder};
static IWICBitmapFrameEncodeVtbl frame_table={.Release=release_frame,.Initialize=initialize_frame,.SetSize=set_size,.SetPixelFormat=set_format,.WritePixels=pixels,.Commit=commit_frame};
static IPropertyBag2Vtbl options_table={.Release=release_options};
static IStreamVtbl stream_table={.Release=release_stream,.Read=read_stream,.Seek=seek_stream,.Stat=stat_stream};
int main(void){
 factory.lpVtbl=&factory_table;encoder.lpVtbl=&encoder_table;frame.lpVtbl=&frame_table;options.lpVtbl=&options_table;stream.lpVtbl=&stream_table;
 ClipboardImageApi functions={initialize,uninitialize,create,create_stream,allocate,release_memory};api=&functions;ClipboardPng output={.bytes=(unsigned char*)(uintptr_t)777};caller=&output;
 check(clipboard_png(api,2,2,1,rgba,sizeof(rgba),&output,&busy)==0&&!inits&&output.bytes==(unsigned char*)(uintptr_t)777,23);
 check(clipboard_png(api,1,513,1,rgba,sizeof(rgba),&output,&busy)==0&&!inits,24);
 for(int point=1;point<=19;point++){fail_stage=point;int prior=uninitializes;check(clipboard_png(api,1,2,1,rgba,sizeof(rgba),&output,&busy)==-1&&!refs&&!blocks&&!busy&&uninitializes==prior+1&&output.bytes==(unsigned char*)(uintptr_t)777,30+point);}
 fail_stage=0;nested=1;init_result=S_FALSE;check(clipboard_png(api,1,2,1,rgba,sizeof(rgba),&output,&busy)==1&&output.abi==1&&output.length==6&&!refs&&blocks==1&&!busy,50);release_memory(output.bytes);output.bytes=(unsigned char*)(uintptr_t)777;
 init_result=RPC_E_CHANGED_MODE;int prior=uninitializes;check(clipboard_png(api,1,2,1,rgba,sizeof(rgba),&output,&busy)==1&&uninitializes==prior&&!refs&&blocks==1,51);release_memory(output.bytes);output.bytes=(unsigned char*)(uintptr_t)777;
 init_result=E_FAIL;check(clipboard_png(api,1,2,1,rgba,sizeof(rgba),&output,&busy)==-1&&uninitializes==prior&&!refs&&!blocks&&!busy&&output.bytes==(unsigned char*)(uintptr_t)777,52);
 puts("Clipboard PNG SDK fake passed: exact BGRA channels/stride, strict bounds/ABI,19 late failure stages, object/string-free COM cleanup before publication, owned init balance/MTA borrow and nested busy guard; no clipboard");return 0;
}
