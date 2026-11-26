// Independent read-only SDK oracle. No window, setting write or subscription.
#include <windows.h>
#include <roapi.h>
#include <windows.ui.viewmanagement.h>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
using namespace ABI::Windows::UI;
using namespace ABI::Windows::UI::ViewManagement;
struct Packet {uint32_t abi,appearance,flags,foreground,background,accent,contrast_foreground,contrast_background,highlight,highlight_text,disabled_text;};
extern "C" int platform_preferences_query(uint32_t,Packet*);
extern "C" uint32_t platform_preferences_fact(uint32_t);
static void require(bool value,int code){if(!value){std::fprintf(stderr,"Preferences readonly SDK failed: %d\n",code);std::exit(code);}}
static uint32_t rgb(Color c){return(uint32_t(c.R)<<16)|(uint32_t(c.G)<<8)|c.B;}
static uint32_t system_rgb(int which){DWORD c=GetSysColor(which);return(uint32_t(GetRValue(c))<<16)|(uint32_t(GetGValue(c))<<8)|GetBValue(c);}
static void compare(){
 Packet actual{};require(platform_preferences_query(1,&actual)==1,1);
 HSTRING name=nullptr;require(SUCCEEDED(WindowsCreateString(RuntimeClass_Windows_UI_ViewManagement_UISettings,UINT32(wcslen(RuntimeClass_Windows_UI_ViewManagement_UISettings)),&name)),2);
 IInspectable* instance=nullptr;require(SUCCEEDED(RoActivateInstance(name,&instance)),3);
 IUISettings3* settings=nullptr;require(SUCCEEDED(instance->QueryInterface(__uuidof(IUISettings3),reinterpret_cast<void**>(&settings))),4);
 Color fore{},back{},accent{};require(SUCCEEDED(settings->GetColorValue(UIColorType_Foreground,&fore))&&SUCCEEDED(settings->GetColorValue(UIColorType_Background,&back))&&SUCCEEDED(settings->GetColorValue(UIColorType_Accent,&accent)),5);
 HIGHCONTRASTW contrast={sizeof(HIGHCONTRASTW),0,nullptr};BOOL animation=FALSE;
 require(SystemParametersInfoW(SPI_GETHIGHCONTRAST,sizeof(contrast),&contrast,0)&&SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION,0,&animation,0),6);
 Packet expected={1,5U*fore.G+2U*fore.R+fore.B>8U*128U?1U:0U,(contrast.dwFlags&HCF_HIGHCONTRASTON?1U:0U)|(!animation?2U:0U),rgb(fore),rgb(back),rgb(accent),system_rgb(COLOR_WINDOWTEXT),system_rgb(COLOR_WINDOW),system_rgb(COLOR_HIGHLIGHT),system_rgb(COLOR_HIGHLIGHTTEXT),system_rgb(COLOR_GRAYTEXT)};
 require(!memcmp(&actual,&expected,sizeof(Packet)),7);
 settings->Release();instance->Release();WindowsDeleteString(name);
}
int main(){
 require(sizeof(Packet)==44&&platform_preferences_fact(0)==1&&platform_preferences_fact(1)==sizeof(Packet)&&platform_preferences_fact(2)==12&&platform_preferences_fact(3)==24&&platform_preferences_fact(4)==40,8);
 APTTYPE before;APTTYPEQUALIFIER qualifier;require(CoGetApartmentType(&before,&qualifier)==CO_E_NOTINITIALIZED,9);
 Packet initial{};require(platform_preferences_query(1,&initial)==1&&CoGetApartmentType(&before,&qualifier)==CO_E_NOTINITIALIZED,10);
 require(SUCCEEDED(RoInitialize(RO_INIT_SINGLETHREADED)),11);compare();require(SUCCEEDED(CoGetApartmentType(&before,&qualifier))&&(before==APTTYPE_STA||before==APTTYPE_MAINSTA),12);RoUninitialize();
 require(CoGetApartmentType(&before,&qualifier)==CO_E_NOTINITIALIZED,13);
 require(SUCCEEDED(RoInitialize(RO_INIT_MULTITHREADED)),14);compare();require(SUCCEEDED(CoGetApartmentType(&before,&qualifier))&&before==APTTYPE_MTA,15);RoUninitialize();
 require(CoGetApartmentType(&before,&qualifier)==CO_E_NOTINITIALIZED,16);
 std::puts("Preferences readonly SDK oracle passed: exact UISettings/classifier/RGB, HC/motion/system colors and scoped uninitialized/STA/MTA apartment balance; no windows or writes");return 0;
}
