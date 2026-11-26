// Delivery is explicitly enabled per Window. No apartment/global DPI setting
// or filesystem operation is implied by enabling or accepting copied paths.
module platform::windowing;
excuse { DROP_APARTMENT_MISMATCH,DROP_FAILED }
enum FileDropError : uint {NONE,INVALID_DATA,CAPACITY,QUEUE_FAILED,REVOKE_FAILED}
// enabled is local delivery authority. A failed OS revoke still detaches that
// authority; disable returns DROP_FAILED and later query reports REVOKE_FAILED.
// window/session are copied identities, not owning handles or native pointers.
struct FileDropStatus {bool enabled;ulong window,session;FileDropError error;}

module platform::desktop;
import platform::windowing;
alias WindowFileDropFn=fn windowing::FileDropStatus?(void* user,void* target,bool enabled);
alias WindowFileDropQueryFn=fn windowing::FileDropStatus?(void* user,void* target);
