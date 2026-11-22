// Rhift root module (no C3 stdlib: --use-stdlib=no; OS services only via rhift::pal). The C ABI = include/rhift.h;
// mirror + rhift_get_api in abi.c3, entries in instance.c3 / device.c3, status set in status.c3.
// C exports are listed in rhift.def (`windef` in project.json): the static lib then carries no /EXPORT directive
// (a host exe linking it re-exports nothing) while the DLL target exports exactly the .def names.
// ABI entry rule: host input is validated by explicit code only (no contracts, no `!!`: those trap in safe builds and
// vanish under --safe=no); out-params zeroed first; every failure is a status.
module rhift;

const char[] VERSION = "0.0.1";
const uint VERSION_PACKED = 0x0000_0001; // major << 16 | minor << 8 | patch
