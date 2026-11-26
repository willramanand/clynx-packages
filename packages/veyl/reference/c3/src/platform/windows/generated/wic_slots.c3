// GENERATED from Windows SDK wincodec.h; declarations, no implementation.
// Microsoft SDK terms; see docs/third-party-notices.md.
module platform::windows::wic::slots @private;
struct Guid { uint a; ushort b, c; char[8] d; }
const IWICIMAGINGFACTORY_CREATEDECODERFROMSTREAM = 4;
const IWICIMAGINGFACTORY_CREATEFORMATCONVERTER = 10;
const IWICIMAGINGFACTORY_CREATESTREAM = 14;
const IWICIMAGINGFACTORY_CREATECOLORCONTEXT = 15;
const IWICSTREAM_INITIALIZEFROMMEMORY = 16;
const IWICBITMAPDECODER_GETFRAMECOUNT = 12;
const IWICBITMAPDECODER_GETFRAME = 13;
const IWICBITMAPSOURCE_GETSIZE = 3;
const IWICBITMAPSOURCE_GETPIXELFORMAT = 4;
const IWICBITMAPSOURCE_COPYPIXELS = 7;
const IWICBITMAPFRAMEDECODE_GETCOLORCONTEXTS = 9;
const IWICFORMATCONVERTER_INITIALIZE = 8;
const IWICCOLORCONTEXT_GETTYPE = 6;
const IWICCOLORCONTEXT_GETEXIFCOLORSPACE = 8;
Guid factory_class = {0xcacaf262, 0x9370, 0x4615, {0xa1, 0x3b, 0x9f, 0x55, 0x39, 0xda, 0x4c, 0xa}};
Guid vendor_microsoft = {0xf0e749ca, 0xedef, 0x4589, {0xa7, 0x3a, 0xee, 0xe, 0x62, 0x6a, 0x2a, 0x2b}};
Guid pixel_rgba = {0xf5c7ad2d, 0x6a8d, 0x43dd, {0xa7, 0xa8, 0xa2, 0x99, 0x35, 0x26, 0x1a, 0xe9}};
Guid factory_iid = {0xec5ec8a9, 0xc395, 0x4314, {0x9c, 0x77, 0x54, 0xd7, 0xa9, 0x35, 0xff, 0x70}};
