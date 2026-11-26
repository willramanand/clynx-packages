/* Actual native poll adapter, fake queue/objects only; no OS input or windows. */
#define main multi_window_legacy_main
#include "multi_window_packets.c"
#undef main
int main(void) {
    require(multi_window_legacy_main()==0,100);thread_quit_requested=0;
    NativeWindow* a=make_window(10);NativeWindow* b=make_window(11);
    Input* input=calloc(1,sizeof(*input));require(input!=NULL,101);
    auxiliary_calls=wait_calls=0;
    post(NULL,WM_APP+10,0);
    require(platform_window_poll_timeout(a,1,50,input)==1 && !input->count && !test_queue_count && auxiliary_calls==1 && !wait_calls,102);
    require(platform_window_poll_timeout(a,1,50,input)==1 && wait_calls==1,103);
    post(a,WM_KEYDOWN,VK_F5);require(platform_window_poll_timeout(a,0,0,input)==1 && a->pending_key,120);
    post(NULL,WM_APP+10,0);unsigned pending_calls=auxiliary_calls;
    require(platform_window_poll_timeout(a,1,50,input)==-3 && test_queue_count==1 && auxiliary_calls==pending_calls,121);
    require(platform_window_key_decision(a,a->identity,a->pending_key,1)==1 && platform_window_poll_timeout(a,0,0,input)==1 && !test_queue_count,122);
    post((NativeWindow*)AUX_WINDOW,WM_APP+10,0);post(a,WM_CHAR,'A');
    unsigned calls=auxiliary_calls;
    require(platform_window_poll_timeout(a,1,50,input)==1 && input->count==1 && input->events[0].scalar=='A' && auxiliary_calls==calls+1,104);
    post(b,WM_KEYDOWN,VK_F5);post(NULL,WM_APP+10,0);calls=auxiliary_calls;
    require(platform_window_poll_timeout(a,0,0,input)==1 && test_queue_count==2 && !b->pending_key && auxiliary_calls==calls && !translated_keys,105);
    require(platform_window_poll_timeout(b,0,0,input)==1 && input->count==1 && b->pending_key,106);
    require(platform_window_poll_timeout(a,0,0,input)==1 && !test_queue_count && b->pending_key && !translated_keys,107);
    require(platform_window_key_decision(b,b->identity,b->pending_key,1)==1,108);
    post((NativeWindow*)AUX_WINDOW,WM_APP+10,0);inject_before_remove=b->window;
    require(platform_window_poll_timeout(a,0,0,input)==1 && test_queue_count==1 && queue[0].hwnd==b->window && !translated_keys,109);
    require(platform_window_poll_timeout(b,0,0,input)==1 && b->pending_key && platform_window_key_decision(b,b->identity,b->pending_key,1)==1,110);
    calls=auxiliary_calls;for(unsigned i=0;i<80;i++)post(NULL,WM_APP+10,0);post(a,WM_CHAR,'B');
    require(platform_window_poll_timeout(a,1,50,input)==1 && input->count==1 && input->events[0].scalar=='B' && test_queue_count==16 && auxiliary_calls==calls+64,111);
    require(platform_window_poll_timeout(a,1,50,input)==1 && !test_queue_count && auxiliary_calls==calls+80,112);
    auxiliary_target=a;post(NULL,WM_APP+4,0);
    require(platform_window_poll_timeout(a,1,50,input)==1 && input->count==1 && input->events[0].scalar=='w',113);
    input->width=777;post(NULL,WM_APP+2,0);
    require(platform_window_poll_timeout(a,1,50,input)==-2 && input->width==777,114);a->input_error=0;
    post(NULL,WM_APP+3,0);require(platform_window_poll_timeout(a,1,50,input)==-1 && input->width==777,115);a->input.overflow=0;
    NativeWindow* c=make_window(12);auxiliary_target=c;post(NULL,WM_APP+1,0);post(b,WM_CHAR,'C');
    require(platform_window_poll_timeout(c,1,50,input)==0 && input->width==777 && test_queue_count==1 && !b->input.count,116);free_window(c);
    require(platform_window_poll_timeout(b,0,0,input)==1 && input->count==1 && input->events[0].scalar=='C',117);
    c=make_window(13);close_on_global_peek=c;post(b,WM_CHAR,'D');input->width=777;
    require(platform_window_poll_timeout(c,1,50,input)==0 && input->width==777 && test_queue_count==1 && !b->input.count,123);free_window(c);
    require(platform_window_poll_timeout(b,0,0,input)==1 && input->events[0].scalar=='D',124);
    b->closed=1;post(b,WM_KEYDOWN,VK_F5);
    require(platform_window_poll_timeout(a,0,0,input)==1 && test_queue_count==1 && !translated_keys,118);test_queue_count=0;b->closed=0;
    post(NULL,WM_QUIT,0);require(platform_window_poll_timeout(a,1,50,input)==0 && thread_quit_requested,119);
    free_window(a);free_window(b);free(input);
    puts("Auxiliary queue fake-adapter checks passed: bounded thread/helper drain, exact target/type removal, owned-key/race isolation, callback input/fault/close guards and quit");return 0;
}
