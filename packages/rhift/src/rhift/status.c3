// RhiftStatus (include/rhift.h): int32, append-only, numbers never reused.
module rhift;

// STATUS_OK .. STATUS_INTERNAL: generated into abi_layout.c3 from rhift.h.
const int STATUS_COUNT = STATUS_INTERNAL + 1;

<*
 Static NUL-terminated name. Unknown status → "?" + INVALID_ARG. Null out → INVALID_ARG.
*>
fn int status_name(int status, char** out)
{
	if (!out) return STATUS_INVALID_ARG;
	switch (status)
	{
		case STATUS_OK: *out = "OK";
		case STATUS_INVALID_ARG: *out = "INVALID_ARG";
		case STATUS_STALE_HANDLE: *out = "STALE_HANDLE";
		case STATUS_WRONG_DEVICE: *out = "WRONG_DEVICE";
		case STATUS_WRONG_THREAD: *out = "WRONG_THREAD";
		case STATUS_OUT_OF_MEMORY: *out = "OUT_OF_MEMORY";
		case STATUS_UNSUPPORTED: *out = "UNSUPPORTED";
		case STATUS_LOST: *out = "LOST";
		case STATUS_OUT_OF_DATE: *out = "OUT_OF_DATE";
		case STATUS_NOT_READY: *out = "NOT_READY";
		case STATUS_TIMEOUT: *out = "TIMEOUT";
		case STATUS_INTERNAL: *out = "INTERNAL";
		default:
			*out = "?";
			return STATUS_INVALID_ARG;
	}
	return STATUS_OK;
}
