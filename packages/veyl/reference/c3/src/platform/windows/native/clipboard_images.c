#include "clipboard_images.h"
#include <stddef.h>
static __declspec(thread) int clipboard_image_busy;
static ClipboardImageApi clipboard_image_api(void){ClipboardImageApi api={CoInitializeEx,CoUninitialize,CoCreateInstance,CreateStreamOnHGlobal,malloc,free};return api;}
int platform_clipboard_png(uint32_t abi,uint32_t width,uint32_t height,const unsigned char* rgba,uint32_t length,ClipboardPng* output){ClipboardImageApi api=clipboard_image_api();return clipboard_png(&api,abi,width,height,rgba,length,output,&clipboard_image_busy);}
void platform_clipboard_png_free(unsigned char* bytes){free(bytes);}
uint32_t platform_clipboard_png_fact(uint32_t field){static const uint32_t facts[]={1,sizeof(ClipboardPng),offsetof(ClipboardPng,bytes),512,4*1024*1024,4};return field<sizeof(facts)/sizeof(facts[0])?facts[field]:UINT32_MAX;}
