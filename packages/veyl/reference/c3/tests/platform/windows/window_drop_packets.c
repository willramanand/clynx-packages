// SDK COM/vtable proof with fake OLE, IDataObject and HDROP. No OS registration,
// desktop drag, window, path access or filesystem operation takes place.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <wchar.h>
#include "../../../src/platform/windows/native/window_drop.h"
static unsigned initialized,uninitialized,registrations,revocations,mediums,admissions;
static HRESULT initialization=S_OK;static int fail_register,fail_revoke,fail_admit,fail_get,wrong_medium,invalid_client;
static IDropTarget* registered;static const WCHAR* names[40];static UINT names_count;
static WindowDrop** disable_in_get;static WindowDrop** disable_in_release;static WindowDrop* nested_in_get;
static unsigned held_apartment;static int expect_apartment;
static uint32_t last_kind;static uint64_t last_session;static float last_x,last_y;static WindowFilePaths captured;
static void require(int value,int code){if(!value){fprintf(stderr,"DROP SDK failed%d\n",code);exit(code);}}
static HRESULT WINAPI init(LPVOID ignored){(void)ignored;initialized++;return initialization;}
static void WINAPI uninit(void){uninitialized++;}
static HRESULT WINAPI reg(HWND window,LPDROPTARGET target){require(window==(HWND)(uintptr_t)1,1);registrations++;if(fail_register)return E_FAIL;registered=target;target->lpVtbl->AddRef(target);return S_OK;}
static HRESULT WINAPI revoke(HWND window){require(window==(HWND)(uintptr_t)1,2);revocations++;if(fail_revoke)return E_FAIL;IDropTarget* old=registered;registered=NULL;if(old)old->lpVtbl->Release(old);return S_OK;}
static void WINAPI release_medium(LPSTGMEDIUM medium){require(medium!=NULL,3);mediums++;if(expect_apartment)require(uninitialized==held_apartment,44);if(disable_in_release){WindowDrop** target=disable_in_release;disable_in_release=NULL;require((*target)->references>=3,34);require(window_drop_disable(target)==1,35);if(expect_apartment)require(uninitialized==held_apartment,45);}}
static UINT WINAPI query_file(HDROP source,UINT index,LPWSTR output,UINT capacity){
 require(source==(HDROP)(uintptr_t)2,4);if(index==0xffffffffU)return names_count;if(index>=names_count)return 0;
 UINT length=(UINT)wcslen(names[index]);if(output&&capacity>length)memcpy(output,names[index],((size_t)length+1)*sizeof(WCHAR));return length;
}
static BOOL WINAPI client(HWND window,LPPOINT point){require(window==(HWND)(uintptr_t)1,5);if(invalid_client)return FALSE;point->x-=100;point->y-=200;return TRUE;}
static int admit(void* context,uint32_t kind,float x,float y,uint64_t session,const WindowFilePaths* paths){
 require(context==(void*)(uintptr_t)3,6);if(fail_admit)return 0;admissions++;last_kind=kind;last_session=session;last_x=x;last_y=y;if(paths)captured=*paths;return 1;
}
static HRESULT STDMETHODCALLTYPE query_data(IDataObject* self,FORMATETC* format){(void)self;require(format->cfFormat==CF_HDROP&&format->dwAspect==DVASPECT_CONTENT&&format->lindex==-1&&format->tymed==TYMED_HGLOBAL,7);return S_OK;}
static HRESULT STDMETHODCALLTYPE get_data(IDataObject* self,FORMATETC* format,STGMEDIUM* medium){
 (void)format;if(fail_get)return E_FAIL;
 if(disable_in_get){WindowDrop** target=disable_in_get;disable_in_get=NULL;require((*target)->references>=3,34);require(window_drop_disable(target)==1,35);}
 if(nested_in_get){WindowDrop* target=nested_in_get;nested_in_get=NULL;DWORD effect=DROPEFFECT_COPY;target->object.lpVtbl->DragEnter(&target->object,self,0,(POINTL){130,240},&effect);require(effect==DROPEFFECT_NONE,36);}
 medium->tymed=wrong_medium?TYMED_ISTREAM:TYMED_HGLOBAL;medium->hGlobal=(HGLOBAL)(uintptr_t)2;return S_OK;
}
static IDataObjectVtbl data_vtable={NULL,NULL,NULL,get_data,NULL,query_data,NULL,NULL,NULL,NULL,NULL,NULL};
int main(void){
 WindowDropApi api={init,uninit,reg,revoke,release_medium,query_file,client,WideCharToMultiByte};WindowDrop* drop=NULL;
 initialization=RPC_E_CHANGED_MODE;require(window_drop_enable(&drop,&api,(HWND)(uintptr_t)1,7,0,(void*)(uintptr_t)3,admit)==-2&&!drop&&initialized==1&&!uninitialized,10);
 initialization=S_FALSE;fail_register=1;require(window_drop_enable(&drop,&api,(HWND)(uintptr_t)1,7,0,(void*)(uintptr_t)3,admit)==-1&&!drop&&uninitialized==1,11);fail_register=0;
 require(window_drop_enable(&drop,&api,(HWND)(uintptr_t)1,7,9,(void*)(uintptr_t)3,admit)==1&&drop->references==2&&drop->session==9,12);
 require(window_drop_enable(&drop,&api,(HWND)(uintptr_t)1,7,9,(void*)(uintptr_t)3,admit)==1&&initialized==3,13);
 void* queried=NULL;require(drop->object.lpVtbl->QueryInterface(&drop->object,&IID_IDropTarget,&queried)==S_OK&&queried==&drop->object&&drop->references==3,14);IDropTarget* retained=queried;
 IDataObject data={&data_vtable};POINTL point={130,240};names[0]=L"C:\\a\u00e9.txt";names[1]=L"D:\\folder";names_count=2;
 DWORD effect=DROPEFFECT_COPY;require(drop->object.lpVtbl->DragEnter(&drop->object,&data,0,point,&effect)==S_OK&&effect==DROPEFFECT_COPY&&mediums==1&&admissions==1&&last_kind==22&&last_session==10&&last_x==30&&last_y==40&&captured.count==2&&drop->active&&!drop->error,15);
 require(captured.spans[0].length==10&&!memcmp(captured.bytes,"C:\\a\xc3\xa9.txt",10),16);
 effect=DROPEFFECT_COPY;drop->object.lpVtbl->DragOver(&drop->object,0,(POINTL){140,250},&effect);require(effect==DROPEFFECT_COPY&&last_kind==23&&last_session==10&&last_x==40,17);
 effect=DROPEFFECT_COPY;drop->object.lpVtbl->Drop(&drop->object,&data,0,point,&effect);require(effect==DROPEFFECT_COPY&&last_kind==24&&!drop->active,18);
 unsigned before=admissions;effect=DROPEFFECT_COPY;drop->object.lpVtbl->Drop(&drop->object,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&admissions==before,19);
 names_count=33;effect=DROPEFFECT_COPY;drop->object.lpVtbl->DragEnter(&drop->object,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&drop->error==2&&!drop->active&&mediums==2&&admissions==before,20);
 names_count=1;names[0]=L"\xd800";effect=DROPEFFECT_COPY;drop->object.lpVtbl->DragEnter(&drop->object,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&drop->error==1&&!drop->active&&mediums==3,21);
 names[0]=L"C:\\ok";fail_admit=1;effect=DROPEFFECT_COPY;drop->object.lpVtbl->DragEnter(&drop->object,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&drop->error==3&&!drop->active&&mediums==4,22);fail_admit=0;
 effect=DROPEFFECT_COPY;drop->object.lpVtbl->DragEnter(&drop->object,&data,0,point,&effect);require(effect==DROPEFFECT_COPY&&!drop->error&&drop->session==11,23);
 effect=DROPEFFECT_COPY;drop->object.lpVtbl->Drop(&drop->object,NULL,0,point,&effect);require(effect==DROPEFFECT_NONE&&!drop->active&&drop->error==1&&last_kind==25,24);
 fail_get=1;before=mediums;effect=DROPEFFECT_COPY;drop->object.lpVtbl->DragEnter(&drop->object,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&!drop->active&&mediums==before,25);fail_get=0;
 wrong_medium=1;effect=DROPEFFECT_COPY;drop->object.lpVtbl->DragEnter(&drop->object,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&!drop->active&&mediums==before+1,26);wrong_medium=0;
 require(window_drop_disable(&drop)==1&&!drop&&uninitialized==2&&!registered&&revocations==1,27);
 before=admissions;effect=DROPEFFECT_COPY;retained->lpVtbl->DragEnter(retained,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&admissions==before,28);require(retained->lpVtbl->Release(retained)==0,29);
 require(window_drop_enable(&drop,&api,(HWND)(uintptr_t)1,7,11,(void*)(uintptr_t)3,admit)==1&&drop->session==11,30);
 fail_revoke=1;retained=&drop->object;require(window_drop_disable(&drop)==-1&&!drop&&uninitialized==3&&registered==retained,31);effect=DROPEFFECT_COPY;retained->lpVtbl->DragOver(retained,0,point,&effect);require(effect==DROPEFFECT_NONE,32);registered=NULL;require(retained->lpVtbl->Release(retained)==0,33);
 fail_revoke=0;before=admissions;
 require(window_drop_enable(&drop,&api,(HWND)(uintptr_t)1,7,11,(void*)(uintptr_t)3,admit)==1,37);disable_in_get=&drop;retained=&drop->object;effect=DROPEFFECT_COPY;held_apartment=uninitialized;expect_apartment=1;
 retained->lpVtbl->DragEnter(retained,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&!drop&&!registered&&admissions==before&&uninitialized==held_apartment+1,38);
 require(window_drop_enable(&drop,&api,(HWND)(uintptr_t)1,7,11,(void*)(uintptr_t)3,admit)==1,39);disable_in_release=&drop;retained=&drop->object;effect=DROPEFFECT_COPY;held_apartment=uninitialized;
 retained->lpVtbl->DragEnter(retained,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&!drop&&!registered&&admissions==before&&uninitialized==held_apartment+1,40);expect_apartment=0;
 require(window_drop_enable(&drop,&api,(HWND)(uintptr_t)1,7,11,(void*)(uintptr_t)3,admit)==1,41);nested_in_get=drop;effect=DROPEFFECT_COPY;
 drop->object.lpVtbl->DragEnter(&drop->object,&data,0,point,&effect);require(effect==DROPEFFECT_COPY&&admissions==before+1,42);require(window_drop_disable(&drop)==1,43);
 puts("File-drop SDK COM fake passed: explicit STA balance/mismatch, refcounts/revoke/late tombstones, CF_HDROP/data rejection, sessions, GetData/medium-release disable pins, apartment held through medium cleanup, nested guards; no OS registration");return 0;
}
