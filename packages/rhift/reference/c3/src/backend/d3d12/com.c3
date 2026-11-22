// D3D12 backend COM helpers: vtable slot lookup (slots + fn types from the generated bindings only), Release /
// QueryInterface, HRESULT → RhiftStatus, bounded failure logging.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::core::text, rhift::backend::d3d12::gen;

struct ComObject { void** vtbl; }

macro void* slot(void* object, usz index) => ((ComObject*)object).vtbl[index];

fn void release(void** object)
{
	if (!*object) return;
	((gen::FnIUnknown_Release)slot(*object, gen::IUNKNOWN_RELEASE))(*object);
	*object = null;
}

<*
 QueryInterface; null when the object does not implement `iid`.
*>
fn void* query(void* object, Guid* iid)
{
	void* out;
	int hr = ((gen::FnIUnknown_QueryInterface)slot(object, gen::IUNKNOWN_QUERYINTERFACE))(object, iid, &out);
	return hr < 0 ? null : out;
}

fn int status_of(int hr)
{
	if (hr >= 0) return rhift::STATUS_OK;
	switch (hr)
	{
		case gen::E_OUTOFMEMORY: return rhift::STATUS_OUT_OF_MEMORY;
		case gen::E_NOINTERFACE:
		case gen::E_NOTIMPL:
		case gen::DXGI_ERROR_UNSUPPORTED:
		case gen::DXGI_ERROR_NOT_FOUND:
		case gen::DXGI_ERROR_SDK_COMPONENT_MISSING:
		case gen::D3D12_ERROR_ADAPTER_NOT_FOUND:
		case gen::D3D12_ERROR_DRIVER_VERSION_MISMATCH:
			return rhift::STATUS_UNSUPPORTED;
		case gen::DXGI_ERROR_DEVICE_REMOVED:
		case gen::DXGI_ERROR_DEVICE_HUNG:
		case gen::DXGI_ERROR_DEVICE_RESET:
		case gen::DXGI_ERROR_DRIVER_INTERNAL_ERROR:
			return rhift::STATUS_LOST;
		default: return rhift::STATUS_INTERNAL;
	}
}

fn void say(Log* log, uint level, char[] a, char[] b = "")
{
	TextBuf t;
	t.put("rhift d3d12: ");
	t.put(a);
	t.put(b);
	log.line(level, t.view());
}

<*
 Log "<what> failed (hr 0x...)" at ERROR; returns the mapped status.
*>
fn int fail(Log* log, char[] what, int hr)
{
	TextBuf t;
	t.put("rhift d3d12: ");
	t.put(what);
	t.put(" failed (hr ");
	t.put_hex((uint)hr);
	t.put(")");
	log.line(rhift::LOG_ERROR, t.view());
	return status_of(hr);
}
