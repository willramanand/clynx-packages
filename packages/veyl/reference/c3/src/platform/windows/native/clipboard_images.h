// Scoped WIC PNG encoder for copied clipboard images. SDK interfaces stay
// private; no clipboard operation, retained callback or apartment-policy write.
#pragma once
#define COBJMACROS
#include <windows.h>
#include <objbase.h>
#include <wincodec.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
typedef struct {uint32_t abi,length;unsigned char* bytes;} ClipboardPng;
typedef struct {
 HRESULT(WINAPI*initialize)(LPVOID,DWORD);void(WINAPI*uninitialize)(void);
 HRESULT(WINAPI*create)(REFCLSID,LPUNKNOWN,DWORD,REFIID,LPVOID*);
 HRESULT(WINAPI*stream)(HGLOBAL,BOOL,LPSTREAM*);
 void*(*allocate)(size_t);void(*free)(void*);
} ClipboardImageApi;
static int clipboard_png(const ClipboardImageApi* api,uint32_t abi,uint32_t width,uint32_t height,const unsigned char* rgba,uint32_t length,ClipboardPng* output,int* busy){
 if(abi!=1||!output||!busy||!rgba||!width||!height||width>512||height>512||length!=width*height*4)return 0;
 if(*busy)return -2;*busy=1;
 int result=-1,owned=0;IWICImagingFactory* factory=NULL;IWICBitmapEncoder* encoder=NULL;IWICBitmapFrameEncode* frame=NULL;IPropertyBag2* options=NULL;IStream* stream=NULL;
 unsigned char* bgra=NULL;unsigned char* encoded=NULL;uint32_t encoded_length=0;
 HRESULT status=api->initialize(NULL,COINIT_APARTMENTTHREADED);owned=SUCCEEDED(status);if(!owned&&status!=RPC_E_CHANGED_MODE)goto done;
 status=api->create(&CLSID_WICImagingFactory,NULL,CLSCTX_INPROC_SERVER,&IID_IWICImagingFactory,(void**)&factory);if(FAILED(status)||!factory)goto done;
 status=api->stream(NULL,TRUE,&stream);if(FAILED(status)||!stream)goto done;
 status=IWICImagingFactory_CreateEncoder(factory,&GUID_ContainerFormatPng,NULL,&encoder);if(FAILED(status)||!encoder)goto done;
 if(FAILED(IWICBitmapEncoder_Initialize(encoder,stream,WICBitmapEncoderNoCache)))goto done;
 status=IWICBitmapEncoder_CreateNewFrame(encoder,&frame,&options);if(FAILED(status)||!frame)goto done;
 if(FAILED(IWICBitmapFrameEncode_Initialize(frame,options))||FAILED(IWICBitmapFrameEncode_SetSize(frame,width,height)))goto done;
 WICPixelFormatGUID format=GUID_WICPixelFormat32bppBGRA;
 if(FAILED(IWICBitmapFrameEncode_SetPixelFormat(frame,&format))||!IsEqualGUID(&format,&GUID_WICPixelFormat32bppBGRA))goto done;
 bgra=(unsigned char*)api->allocate(length);if(!bgra)goto done;
 for(uint32_t i=0;i<length;i+=4){bgra[i]=rgba[i+2];bgra[i+1]=rgba[i+1];bgra[i+2]=rgba[i];bgra[i+3]=rgba[i+3];}
 if(FAILED(IWICBitmapFrameEncode_WritePixels(frame,height,width*4,length,bgra))||FAILED(IWICBitmapFrameEncode_Commit(frame))||FAILED(IWICBitmapEncoder_Commit(encoder)))goto done;
 STATSTG stat={0};if(FAILED(IStream_Stat(stream,&stat,STATFLAG_NONAME))||stat.cbSize.QuadPart==0||stat.cbSize.QuadPart>4*1024*1024)goto done;
 encoded_length=(uint32_t)stat.cbSize.QuadPart;encoded=(unsigned char*)api->allocate(encoded_length);if(!encoded)goto done;
 LARGE_INTEGER zero={0};ULONG read=0;if(FAILED(IStream_Seek(stream,zero,STREAM_SEEK_SET,NULL))||FAILED(IStream_Read(stream,encoded,encoded_length,&read))||read!=encoded_length)goto done;
 result=1;
done:
 if(options)IPropertyBag2_Release(options);if(frame)IWICBitmapFrameEncode_Release(frame);if(encoder)IWICBitmapEncoder_Release(encoder);if(stream)IStream_Release(stream);if(factory)IWICImagingFactory_Release(factory);
 if(bgra)api->free(bgra);if(owned)api->uninitialize();
 if(result==1){ClipboardPng staged={1,encoded_length,encoded};*output=staged;}else if(encoded){api->free(encoded);}
 *busy=0;return result;
}
