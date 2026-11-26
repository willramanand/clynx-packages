#include "preferences.h"
#include <stddef.h>
static __declspec(thread) int preferences_busy;
static void WINAPI preferences_uninitialize(void){RoUninitialize();}
static PreferencesApi preferences_api(void){PreferencesApi api={CoGetApartmentType,RoInitialize,preferences_uninitialize,WindowsCreateString,WindowsDeleteString,RoActivateInstance,SystemParametersInfoW,GetSysColor};return api;}
int platform_preferences_query(uint32_t abi,PreferencesPacket* output){PreferencesApi api=preferences_api();return preferences_read(&api,abi,output,&preferences_busy);}
uint32_t platform_preferences_fact(uint32_t field){
 static const uint32_t facts[]={1,sizeof(PreferencesPacket),offsetof(PreferencesPacket,foreground),offsetof(PreferencesPacket,contrast_foreground),offsetof(PreferencesPacket,disabled_text),sizeof(struct __x_ABI_CWindows_CUI_CColor),UIColorType_Foreground,UIColorType_Background,UIColorType_Accent,SPI_GETHIGHCONTRAST,SPI_GETCLIENTAREAANIMATION,HCF_HIGHCONTRASTON};
 return field<sizeof(facts)/sizeof(facts[0])?facts[field]:UINT32_MAX;
}
