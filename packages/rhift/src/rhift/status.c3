// RhiftStatus (include/rhift.h): int32, append-only, numbers never reused.
module rhift;

const int STATUS_OK = 0;
const int STATUS_INVALID_ARG = 1;
const int STATUS_STALE_HANDLE = 2;
const int STATUS_WRONG_DEVICE = 3;
const int STATUS_WRONG_THREAD = 4;
const int STATUS_OUT_OF_MEMORY = 5;
const int STATUS_UNSUPPORTED = 6;
const int STATUS_LOST = 7;
const int STATUS_OUT_OF_DATE = 8;
const int STATUS_NOT_READY = 9;
const int STATUS_TIMEOUT = 10;
const int STATUS_INTERNAL = 11;
const int STATUS_COUNT = 12;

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
