/* Actual SDK DEVMODEW and production helper, fake readonly API only. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
static unsigned int calls,frequency;
static BOOL succeed=TRUE;
static LPCWSTR expected_device;
static BOOL WINAPI fake_settings(LPCWSTR device,DWORD mode,DEVMODEW *output) {
    ++calls;
    if(device!=expected_device || mode!=ENUM_CURRENT_SETTINGS || !output ||
       output->dmSize!=sizeof(*output) || output->dmDriverExtra || output->dmFields || output->dmDisplayFrequency) return FALSE;
    output->dmDisplayFrequency=frequency;
    return succeed;
}
#define EnumDisplaySettingsW fake_settings
#include "../../../src/platform/windows/native/display_refresh.c"
#undef EnumDisplaySettingsW
#define CHECK(value) do {if(!(value)){fprintf(stderr,"refresh SDK adapter failed line %d\n",__LINE__);return 1;}} while(0)
int main(void) {
    unsigned short device[32]={'D',0},unterminated[32];
    unsigned int output=777,i;
    expected_device=device;
    CHECK(!gpui_display_refresh_hz(NULL,&output) && !gpui_display_refresh_hz(device,NULL) && output==777 && !calls);
    for(i=0;i<32;i++)unterminated[i]='D';
    CHECK(!gpui_display_refresh_hz(unterminated,&output) && !calls && output==777);
    device[0]=0;CHECK(!gpui_display_refresh_hz(device,&output) && !calls);device[0]='D';
    frequency=144;succeed=FALSE;CHECK(!gpui_display_refresh_hz(device,&output) && calls==1 && output==777);
    succeed=TRUE;CHECK(gpui_display_refresh_hz(device,&output) && output==144 && calls==2);
    frequency=0;CHECK(gpui_display_refresh_hz(device,&output) && output==0);
    frequency=1;CHECK(gpui_display_refresh_hz(device,&output) && output==1);
    frequency=MAXDWORD;CHECK(gpui_display_refresh_hz(device,&output) && output==MAXDWORD);
    puts("Readonly display refresh production SDK adapter checks passed");return 0;
}
