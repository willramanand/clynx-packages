// Rhift root module (no C3 stdlib: --use-stdlib=no; OS services only via rhift::pal). 0.2 skeleton: the real C ABI
// (rhift.h, RhiftApiV1, status set) lands in 0.3.
// C exports are listed in rhift.def (`windef` in project.json): the static lib then carries no /EXPORT directive
// (a host exe linking it re-exports nothing) while the DLL target exports exactly the .def names.
module rhift;

const char[] VERSION = "0.0.1";
const uint VERSION_PACKED = 0x0000_0001; // major << 16 | minor << 8 | patch

// Subset of RhiftStatus (m0-foundation.md §Step 0.3, append-only).
const int STATUS_OK = 0;
const int STATUS_INVALID_ARG = 1;
const int STATUS_UNSUPPORTED = 6;

<*
 C entry point. 0.2 stub: no table exists yet → *out = null, UNSUPPORTED. Null out → INVALID_ARG.
*>
fn int get_api(uint version, void** out) @export("rhift_get_api")
{
	if (!out) return STATUS_INVALID_ARG;
	*out = null;
	return STATUS_UNSUPPORTED;
}
