/* Inbound CF_HDROP path from pinned GPUI Windows window.rs f0d896f2,
 * Zed Industries Apache-2.0. Original bounded C queue/apartment ownership.
 * OLE methods copy into native input; they never invoke C3/App callbacks. */
#pragma once
#include <ole2.h>
#include <shellapi.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
enum { WINDOW_FILE_PATH_LIMIT=4096,WINDOW_FILE_PATH_COUNT=32,WINDOW_FILE_BYTES=65536 };
typedef struct {uint32_t offset,length;} WindowFileSpan;
typedef struct {uint32_t count,used;WindowFileSpan spans[32];char bytes[65536];} WindowFilePaths;
typedef int (*WindowDropAdmit)(void*,uint32_t,float,float,uint64_t,const WindowFilePaths*);
typedef struct {
 HRESULT (WINAPI *initialize)(LPVOID);void (WINAPI *uninitialize)(void);
 HRESULT (WINAPI *register_drop)(HWND,LPDROPTARGET);HRESULT (WINAPI *revoke)(HWND);
 void (WINAPI *release_medium)(LPSTGMEDIUM);UINT (WINAPI *file)(HDROP,UINT,LPWSTR,UINT);
 BOOL (WINAPI *client)(HWND,LPPOINT);int (WINAPI *utf8)(UINT,DWORD,LPCWCH,int,LPSTR,int,LPCCH,LPBOOL);
} WindowDropApi;
typedef struct {
 IDropTarget object;LONG references;WindowDropApi api;WindowDropAdmit admit;
 void* context;HWND window;DWORD thread;uint64_t identity,session;
 uint32_t registered,ole,active,error,busy;
} WindowDrop;
static WindowDrop* window_drop_object(IDropTarget* object){return (WindowDrop*)object;}
static ULONG STDMETHODCALLTYPE window_drop_addref(IDropTarget* object){return (ULONG)InterlockedIncrement(&window_drop_object(object)->references);}
static ULONG STDMETHODCALLTYPE window_drop_release(IDropTarget* object){WindowDrop* self=window_drop_object(object);LONG count=InterlockedDecrement(&self->references);if(!count)free(self);return (ULONG)count;}
static HRESULT STDMETHODCALLTYPE window_drop_query(IDropTarget* object,REFIID iid,void** result){
 if(!result)return E_POINTER;*result=NULL;
 if(IsEqualIID(iid,&IID_IUnknown)||IsEqualIID(iid,&IID_IDropTarget)){*result=object;window_drop_addref(object);return S_OK;}return E_NOINTERFACE;
}
static int window_drop_live(WindowDrop* self){return self->context&&self->window&&self->registered&&GetCurrentThreadId()==self->thread;}
// IDataObject and STGMEDIUM release are external COM calls and may pump a
// nested close/disable. Pin this object explicitly for the whole method, then
// reacquire detached target authority before admitting any queued event.
static WindowDrop* window_drop_begin_call(IDropTarget* object){
 WindowDrop* self=window_drop_object(object);window_drop_addref(object);
 if(self->busy||!window_drop_live(self)){window_drop_release(object);return NULL;}self->busy=1;return self;
}
static HRESULT window_drop_end_call(WindowDrop* self){
 self->busy=0;
 // The owned apartment lease outlives external STGMEDIUM/pUnkForRelease
 // cleanup, even when a nested disable already detached queue authority.
 if(!self->context&&self->ole){self->ole=0;self->api.uninitialize();}
 window_drop_release(&self->object);return S_OK;
}
static HRESULT window_drop_position(WindowDrop* self,const POINTL* point,POINT* client){
 *client=(POINT){point->x,point->y};return self->api.client(self->window,client)?S_OK:E_FAIL;
}
static int window_drop_paths(WindowDrop* self,HDROP source,WindowFilePaths* result){
 UINT count=self->api.file(source,0xffffffffU,NULL,0);if(!count)return 0;if(count>32){self->error=2;return 0;}
 for(UINT i=0;i<count;i++){
  UINT length=self->api.file(source,i,NULL,0);if(!length)return 0;if(length>32767){self->error=2;return 0;}
  WCHAR* text=(WCHAR*)calloc((size_t)length+1,sizeof(WCHAR));if(!text){self->error=2;return 0;}
  UINT copied=self->api.file(source,i,text,length+1);int bytes=0;
  if(copied==length&&!text[length])bytes=self->api.utf8(CP_UTF8,WC_ERR_INVALID_CHARS,text,(int)length,NULL,0,NULL,NULL);
  if(bytes<=0||bytes>4096||(uint32_t)bytes>65536-result->used){if(bytes>4096||(bytes>0&&(uint32_t)bytes>65536-result->used))self->error=2;free(text);return 0;}
  int done=self->api.utf8(CP_UTF8,WC_ERR_INVALID_CHARS,text,(int)length,result->bytes+result->used,bytes,NULL,NULL);free(text);
  if(done!=bytes)return 0;for(int j=0;j<bytes;j++)if(!result->bytes[result->used+(uint32_t)j])return 0;
  result->spans[result->count++]=(WindowFileSpan){result->used,(uint32_t)bytes};result->used+=(uint32_t)bytes;
 }return 1;
}
static HRESULT STDMETHODCALLTYPE window_drop_enter(IDropTarget* object,IDataObject* data,DWORD keys,POINTL point,DWORD* effect){
 (void)keys;if(!effect)return E_POINTER;DWORD offered=*effect;*effect=DROPEFFECT_NONE;
 WindowDrop* self=window_drop_begin_call(object);if(!self)return S_OK;
 if(self->active){(void)self->admit(self->context,25,0,0,self->session,NULL);self->active=0;}
 if(!window_drop_live(self))return window_drop_end_call(self);
 if(!data){self->error=1;return window_drop_end_call(self);}if(!(offered&DROPEFFECT_COPY))return window_drop_end_call(self);
 FORMATETC format={CF_HDROP,NULL,DVASPECT_CONTENT,-1,TYMED_HGLOBAL};
 if(data->lpVtbl->QueryGetData(data,&format)!=S_OK||!window_drop_live(self))return window_drop_end_call(self);
 STGMEDIUM medium={0};HRESULT status=data->lpVtbl->GetData(data,&format,&medium);if(FAILED(status)){self->error=1;return window_drop_end_call(self);}
 self->error=1;
 WindowFilePaths* paths=(WindowFilePaths*)calloc(1,sizeof(WindowFilePaths));POINT client={0};
 int valid=paths&&medium.tymed==TYMED_HGLOBAL&&medium.hGlobal&&window_drop_paths(self,(HDROP)medium.hGlobal,paths)&&window_drop_live(self)&&SUCCEEDED(window_drop_position(self,&point,&client));
 self->api.release_medium(&medium);
 if(valid&&window_drop_live(self)&&self->session!=UINT64_MAX&&self->admit(self->context,22,(float)client.x,(float)client.y,self->session+1,paths)){
  self->session++;self->active=1;self->error=0;*effect=DROPEFFECT_COPY;
 }else if(valid){self->error=3;}free(paths);return window_drop_end_call(self);
}
static HRESULT STDMETHODCALLTYPE window_drop_over(IDropTarget* object,DWORD keys,POINTL point,DWORD* effect){
 (void)keys;if(!effect)return E_POINTER;DWORD offered=*effect;*effect=DROPEFFECT_NONE;WindowDrop* self=window_drop_begin_call(object);if(!self)return S_OK;POINT client={0};
 if(self->active&&(offered&DROPEFFECT_COPY)&&SUCCEEDED(window_drop_position(self,&point,&client))&&window_drop_live(self)){if(self->admit(self->context,23,(float)client.x,(float)client.y,self->session,NULL))*effect=DROPEFFECT_COPY;else self->error=3;}return window_drop_end_call(self);
}
static HRESULT STDMETHODCALLTYPE window_drop_leave(IDropTarget* object){
 WindowDrop* self=window_drop_begin_call(object);if(!self)return S_OK;if(self->active)(void)self->admit(self->context,25,0,0,self->session,NULL);self->active=0;return window_drop_end_call(self);
}
static HRESULT STDMETHODCALLTYPE window_drop_submit(IDropTarget* object,IDataObject* data,DWORD keys,POINTL point,DWORD* effect){
 (void)keys;if(!effect)return E_POINTER;DWORD offered=*effect;*effect=DROPEFFECT_NONE;WindowDrop* self=window_drop_begin_call(object);if(!self)return S_OK;POINT client={0};
 if(self->active){
  if(data&&(offered&DROPEFFECT_COPY)&&SUCCEEDED(window_drop_position(self,&point,&client))){if(window_drop_live(self)){if(self->admit(self->context,24,(float)client.x,(float)client.y,self->session,NULL))*effect=DROPEFFECT_COPY;else self->error=3;}}
  else {self->error=1;if(window_drop_live(self))(void)self->admit(self->context,25,0,0,self->session,NULL);}
 }self->active=0;return window_drop_end_call(self);
}
static IDropTargetVtbl window_drop_vtable={window_drop_query,window_drop_addref,window_drop_release,window_drop_enter,window_drop_over,window_drop_leave,window_drop_submit};
//1enabled,-2apartment mismatch,-1other failure. One local and one OLE reference
// are distinct; a retained OS reference sees a detached tombstone after close.
static int window_drop_enable(WindowDrop** target,const WindowDropApi* api,HWND window,uint64_t identity,uint64_t session,void* context,WindowDropAdmit admit){
 if(*target)return 1;if(!window||!identity||!context||!admit)return -1;
 HRESULT init=api->initialize(NULL);if(init==RPC_E_CHANGED_MODE)return -2;if(FAILED(init))return -1;
 WindowDrop* self=(WindowDrop*)calloc(1,sizeof(WindowDrop));if(!self){api->uninitialize();return -1;}
 self->object.lpVtbl=&window_drop_vtable;self->references=1;self->api=*api;self->window=window;self->identity=identity;self->session=session;self->thread=GetCurrentThreadId();self->context=context;self->admit=admit;self->ole=1;
 HRESULT registered=api->register_drop(window,&self->object);if(FAILED(registered)){self->context=NULL;self->window=NULL;api->uninitialize();window_drop_release(&self->object);return -1;}
 self->registered=1;*target=self;return 1;
}
static int window_drop_disable(WindowDrop** target){
 WindowDrop* self=*target;if(!self)return 1;
 if(GetCurrentThreadId()!=self->thread)return -1;
 if(self->active&&window_drop_live(self))(void)self->admit(self->context,25,0,0,self->session,NULL);
 *target=NULL;self->context=NULL;self->active=0;HWND window=self->window;self->window=NULL;
 HRESULT revoked=self->registered?self->api.revoke(window):S_OK;self->registered=0;
 if(FAILED(revoked))self->error=4;
 if(self->ole&&!self->busy){self->ole=0;self->api.uninitialize();}window_drop_release(&self->object);
 return SUCCEEDED(revoked)?1:-1;
}
