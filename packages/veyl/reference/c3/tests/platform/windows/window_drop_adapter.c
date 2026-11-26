// Actual native adapter plus fake HWND/COM/HDROP surfaces. No real OLE target,
// desktop drag, window, file reads or native input drain is used.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include "../../../src/platform/windows/native/window_drop.h"
static HRESULT WINAPI native_ole_init(LPVOID);
static void WINAPI native_ole_done(void);
static HRESULT WINAPI native_register(HWND,LPDROPTARGET);
static HRESULT WINAPI native_revoke(HWND);
static void WINAPI release_medium(LPSTGMEDIUM);
static UINT WINAPI query_file(HDROP,UINT,LPWSTR,UINT);
static BOOL WINAPI native_client(HWND,LPPOINT);
static BOOL WINAPI native_peek(LPMSG,HWND,UINT,UINT,UINT);
#define OleInitialize native_ole_init
#define OleUninitialize native_ole_done
#define RegisterDragDrop native_register
#define RevokeDragDrop native_revoke
#define ReleaseStgMedium release_medium
#define DragQueryFileW query_file
#define ScreenToClient native_client
#define PeekMessageW native_peek
#define main controls_main
#include "window_controls_packets.c"
#undef main
#define main packets_main
#define require packet_require
#include "window_drop_packets.c"
#undef require
#undef main
static unsigned native_inits,native_dones,native_registers,native_revokes;
static int native_fail_revoke;
static IDropTarget* native_registered;
static HRESULT WINAPI native_ole_init(LPVOID value){require(!value,101);native_inits++;return S_OK;}
static void WINAPI native_ole_done(void){native_dones++;}
static HRESULT WINAPI native_register(HWND window,LPDROPTARGET target){require(fake(window)->alive&&!native_registered,102);native_registered=target;target->lpVtbl->AddRef(target);native_registers++;return S_OK;}
static HRESULT WINAPI native_revoke(HWND window){require(fake(window)->alive,103);native_revokes++;if(native_fail_revoke)return E_FAIL;IDropTarget* old=native_registered;native_registered=NULL;if(old)old->lpVtbl->Release(old);return S_OK;}
static BOOL WINAPI native_client(HWND window,LPPOINT point){POINT origin={0};if(!client_screen(window,&origin))return FALSE;point->x-=origin.x;point->y-=origin.y;return TRUE;}
static BOOL WINAPI native_peek(LPMSG out,HWND window,UINT first,UINT last,UINT remove){(void)out;(void)window;(void)first;(void)last;(void)remove;return FALSE;}
int main(void){
 require(controls_main()==0,104);require(packets_main()==0,105);created=destroyed=0;fake_active=NULL;memset(windows,0,sizeof(windows));
 WindowOptions opts=options();creation_dpi=144;NativeWindow* app=platform_window_open_options(&opts);require(app!=NULL&&!native_inits,106);
 WindowFileDropStatus status={0};require(platform_window_file_drop_status(app,&status)==1&&status.abi==1&&!status.enabled&&status.window==app->identity&&!status.session,107);
 require(platform_window_file_drop_enable(app,1,&status)==1&&status.enabled&&native_inits==1&&native_registers==1,108);
 require(platform_window_file_drop_enable(app,1,&status)==1&&native_inits==1,109);
 DWORD thread=app->thread;app->thread=0;status.session=777;require(!platform_window_file_drop_status(app,&status)&&status.session==777&&!platform_window_file_drop_enable(app,0,&status),110);app->thread=thread;
 IDropTarget* target=native_registered;IDataObject data={&data_vtable};names_count=2;names[0]=L"C:\\a.txt";names[1]=L"D:\\folder";
 POINT origin={0};client_screen(app->window,&origin);POINTL point={origin.x+30,origin.y+40};DWORD effect=DROPEFFECT_COPY;
 app->input.count=0;target->lpVtbl->DragEnter(target,&data,0,point,&effect);require(effect==DROPEFFECT_COPY&&app->input.count==1&&app->input.file_count==2&&app->input.events[0].file_first==0&&app->input.events[0].file_count==2&&app->input.events[0].x==30&&app->input.events[0].y==40,111);
 for(unsigned i=0;i<400;i++){effect=DROPEFFECT_COPY;target->lpVtbl->DragOver(target,0,point,&effect);require(effect==DROPEFFECT_COPY,112);}
 require(app->input.count==2&&!app->input.overflow,113);
 Input* first=calloc(1,sizeof(Input));Input* second=calloc(1,sizeof(Input));require(first&&second,114);
 require(platform_window_poll_wake(app,0,0,NULL,first)==1&&first->count==2&&first->file_count==2&&!app->input.count&&!app->input.file_count&&!app->input.file_used,115);
 uint64_t session=first->events[0].file_session;require(session==1&&app->file_drop_sequence==1,116);
 effect=DROPEFFECT_COPY;target->lpVtbl->DragOver(target,0,point,&effect);enqueue(app,(InputEvent){.kind=INPUT_KEY_UP,.key=INPUT_KEY_F5});
 effect=DROPEFFECT_COPY;target->lpVtbl->DragOver(target,0,point,&effect);effect=DROPEFFECT_COPY;target->lpVtbl->Drop(target,&data,0,point,&effect);
 require(effect==DROPEFFECT_COPY&&platform_window_poll_wake(app,0,0,NULL,second)==1&&second->count==4&&!second->file_count&&second->events[0].kind==INPUT_FILE_PENDING&&second->events[1].kind==INPUT_KEY_UP&&second->events[2].kind==INPUT_FILE_PENDING&&second->events[3].kind==INPUT_FILE_SUBMIT&&second->events[3].file_session==session&&first->file_count==2,117);
 require(platform_window_file_drop_enable(app,0,&status)==1&&!status.enabled&&status.session==1&&native_dones==1&&!native_registered,118);
 require(platform_window_file_drop_enable(app,1,&status)==1,119);target=native_registered;
 effect=DROPEFFECT_COPY;target->lpVtbl->DragEnter(target,&data,0,point,&effect);require(effect==DROPEFFECT_COPY&&app->file_drop_sequence==2,120);
 unsigned count=app->input.count,paths=app->input.file_count,used=app->input.file_used;names_count=33;effect=DROPEFFECT_COPY;target->lpVtbl->DragEnter(target,&data,0,point,&effect);
 require(effect==DROPEFFECT_NONE&&app->input.count==count+1&&app->input.events[count].kind==INPUT_FILE_EXIT&&app->input.file_count==paths&&app->input.file_used==used,121);
 effect=DROPEFFECT_COPY;target->lpVtbl->Drop(target,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&app->input.count==count+1,122);
 require(platform_window_file_drop_status(app,&status)==1&&status.error==2&&status.session==2,123);
 target->lpVtbl->AddRef(target);platform_window_close(app);require(native_dones==2&&native_revokes==2&&!native_registered&&created==destroyed&&!owned_windows,124);
 effect=DROPEFFECT_COPY;target->lpVtbl->DragEnter(target,&data,0,point,&effect);require(effect==DROPEFFECT_NONE&&target->lpVtbl->Release(target)==0,125);
 app=platform_window_open_options(&opts);require(app!=NULL&&platform_window_file_drop_enable(app,1,&status)==1,127);target=native_registered;native_fail_revoke=1;
 status.session=777;require(platform_window_file_drop_enable(app,0,&status)==-1&&status.session==777,128);
 require(platform_window_file_drop_status(app,&status)==1&&!status.enabled&&status.error==4&&native_dones==3,129);
 effect=DROPEFFECT_COPY;target->lpVtbl->DragOver(target,0,point,&effect);require(effect==DROPEFFECT_NONE,130);
 platform_window_close(app);native_registered=NULL;native_fail_revoke=0;require(target->lpVtbl->Release(target)==0&&created==destroyed&&!owned_windows,131);
 require(platform_window_file_drop_fact(0)==1&&platform_window_file_drop_fact(1)==32&&platform_window_file_drop_fact(2)==8&&platform_window_file_drop_fact(3)==24&&platform_window_file_drop_fact(4)==65800,126);
 free(first);free(second);puts("File-drop actual adapter passed: default-off/thread guards, copied/split sessions,400over/key barriers, malformed atomicity, detached revoke failure diagnostic, COM/close/late-ref cleanup; no native drop/window/input");return 0;
}
