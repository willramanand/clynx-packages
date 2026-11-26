// Independent WIC PNG and HDROP memory oracle. Never opens the clipboard.
#include <windows.h>
#include <objbase.h>
#include <wincodec.h>
#include <shellapi.h>
#include <shlobj_core.h>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
struct Packet{uint32_t abi,length;unsigned char* bytes;};
extern "C" int platform_clipboard_png(uint32_t,uint32_t,uint32_t,const unsigned char*,uint32_t,Packet*);
extern "C" void platform_clipboard_png_free(unsigned char*);
extern "C" uint32_t platform_clipboard_png_fact(uint32_t);
static void require(bool yes,int code){if(!yes){std::fprintf(stderr,"Clipboard SDK memory oracle failed: %d\n",code);std::exit(code);}}
static void png(){
 static const BYTE rgba[]={255,0,0,255,0,255,0,128,0,0,255,64,17,31,63,255};Packet packet{};require(platform_clipboard_png(1,2,2,rgba,sizeof(rgba),&packet)==1&&packet.abi==1&&packet.length>8,1);
 IWICImagingFactory* factory=nullptr;require(SUCCEEDED(CoCreateInstance(CLSID_WICImagingFactory,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&factory))),2);
 IWICStream* stream=nullptr;require(SUCCEEDED(factory->CreateStream(&stream))&&SUCCEEDED(stream->InitializeFromMemory(packet.bytes,packet.length)),3);
 IWICBitmapDecoder* decoder=nullptr;require(SUCCEEDED(factory->CreateDecoderFromStream(stream,nullptr,WICDecodeMetadataCacheOnDemand,&decoder)),4);
 UINT count;require(SUCCEEDED(decoder->GetFrameCount(&count))&&count==1,5);IWICBitmapFrameDecode* frame=nullptr;require(SUCCEEDED(decoder->GetFrame(0,&frame)),6);
 UINT width,height;require(SUCCEEDED(frame->GetSize(&width,&height))&&width==2&&height==2,7);IWICFormatConverter* converter=nullptr;require(SUCCEEDED(factory->CreateFormatConverter(&converter))&&SUCCEEDED(converter->Initialize(frame,GUID_WICPixelFormat32bppRGBA,WICBitmapDitherTypeNone,nullptr,0,WICBitmapPaletteTypeCustom)),8);
 BYTE decoded[16];require(SUCCEEDED(converter->CopyPixels(nullptr,8,sizeof(decoded),decoded))&&!memcmp(decoded,rgba,sizeof(rgba)),9);
 converter->Release();frame->Release();decoder->Release();stream->Release();factory->Release();platform_clipboard_png_free(packet.bytes);
}
int main(){
 require(sizeof(Packet)==16&&platform_clipboard_png_fact(0)==1&&platform_clipboard_png_fact(1)==16&&platform_clipboard_png_fact(2)==8&&platform_clipboard_png_fact(3)==512,10);
 APTTYPE type;APTTYPEQUALIFIER qualifier;require(CoGetApartmentType(&type,&qualifier)==CO_E_NOTINITIALIZED,11);Packet packet{};BYTE pixel[4]={1,2,3,255};require(platform_clipboard_png(1,1,1,pixel,4,&packet)==1,12);platform_clipboard_png_free(packet.bytes);require(CoGetApartmentType(&type,&qualifier)==CO_E_NOTINITIALIZED,13);
 require(SUCCEEDED(CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED)),14);png();CoUninitialize();require(CoGetApartmentType(&type,&qualifier)==CO_E_NOTINITIALIZED,15);
 require(SUCCEEDED(CoInitializeEx(nullptr,COINIT_MULTITHREADED)),16);png();require(SUCCEEDED(CoGetApartmentType(&type,&qualifier))&&type==APTTYPE_MTA,17);CoUninitialize();
 static const WCHAR names[]=L"C:\\synthetic\\caf\x00e9.txt\0D:\\other\\item.png\0";SIZE_T bytes=sizeof(DROPFILES)+sizeof(names);HGLOBAL memory=GlobalAlloc(GMEM_MOVEABLE,bytes);require(memory!=nullptr,18);
 auto* drop=static_cast<DROPFILES*>(GlobalLock(memory));require(drop!=nullptr,19);memset(drop,0,bytes);drop->pFiles=sizeof(DROPFILES);drop->fWide=TRUE;memcpy(reinterpret_cast<BYTE*>(drop)+sizeof(DROPFILES),names,sizeof(names));GlobalUnlock(memory);
 require(DragQueryFileW(static_cast<HDROP>(memory),0xffffffff,nullptr,0)==2,20);WCHAR first[128];require(DragQueryFileW(static_cast<HDROP>(memory),0,first,128)>0&&!wcscmp(first,L"C:\\synthetic\\caf\x00e9.txt"),21);GlobalFree(memory);
 std::puts("Clipboard readonly SDK memory oracle passed: private ABI, independent2x2straight RGBA PNG decode, STA/MTA/uninitialized balance and Unicode HDROP queried by actual HGLOBAL; no clipboard/window/filesystem operations");return 0;
}
