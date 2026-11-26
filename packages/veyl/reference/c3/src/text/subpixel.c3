// Gamma table follows GPUI platform.rs at f0d896f2, Zed Industries,
// Apache-2.0, adapted there from Microsoft Terminal dwrite.cpp (MIT).
// Copyright (c) Microsoft Corporation. Native settings objects stay private.
module text;
import std::math;
// contrast is the RGB-subpixel scalar; grayscale_contrast is independent.
// Zero ratios and zero grayscale contrast preserve raw A8 paint coverage.
struct SubpixelSettings { float[4] gamma_ratios; float contrast; bool bgr; float grayscale_contrast; }
fn bool SubpixelSettings.valid(self)
{
    if (!math::is_finite(self.grayscale_contrast) || self.grayscale_contrast<0 || self.grayscale_contrast>10) return false;
    if (!math::is_finite(self.contrast) || self.contrast<0 || self.contrast>10) return false;
    foreach (ratio : self.gamma_ratios) if (!math::is_finite(ratio) || math::abs(ratio)>4) return false;
    return true;
}
fn SubpixelSettings subpixel_settings(float gamma=1.8f,float contrast=1,bool bgr=false,float grayscale_contrast=0)
{
    const float[4][13] RATIOS={
        {0,0,0,0},{0.0166f,-0.0807f,0.2227f,-0.0751f},
        {0.0350f,-0.1760f,0.4325f,-0.1370f},{0.0543f,-0.2821f,0.6302f,-0.1876f},
        {0.0739f,-0.3963f,0.8167f,-0.2287f},{0.0933f,-0.5161f,0.9926f,-0.2616f},
        {0.1121f,-0.6395f,1.1588f,-0.2877f},{0.1300f,-0.7649f,1.3159f,-0.3080f},
        {0.1469f,-0.8911f,1.4644f,-0.3234f},{0.1627f,-1.0170f,1.6051f,-0.3347f},
        {0.1773f,-1.1420f,1.7385f,-0.3426f},{0.1908f,-1.2652f,1.8650f,-0.3476f},
        {0.2031f,-1.3864f,1.9851f,-0.3501f}};
    // Clamp before converting to keep malformed/extreme input out of integer casts.
    if (!math::is_finite(gamma)) return {.gamma_ratios={gamma,gamma,gamma,gamma},.contrast=contrast,.bgr=bgr,.grayscale_contrast=grayscale_contrast};
    uint index=(uint)math::round(math::clamp(gamma,1.0f,2.2f)*10)-10;
    float[4] ratios=RATIOS[index];
    const float NORM13=(float)(65536.0/(255.0*255.0));
    const float NORM24=(float)(256.0/255.0);
    return {{ratios[0]*NORM13,ratios[1]*NORM24,ratios[2]*NORM13,ratios[3]*NORM24},contrast,bgr,grayscale_contrast};
}
fn SubpixelSettings? system_subpixel_settings() => read_subpixel_settings();
fn bool system_subpixel_rendering() => read_subpixel_rendering();
