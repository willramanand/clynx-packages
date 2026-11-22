// Process-wide registry of the native D3D12 devices Rhift holds (H.1 B1 / B6 / B7). D3D12CreateDevice hands back the
// SAME ID3D12Device per adapter process-wide, and the debug layer / GPU-based validation / DRED are process-global (on
// until d3d12.dll unloads): enabling the debug layer while a device is alive removes that device. So:
//   - enable_debug_tools turns a tool on only while no registered device is alive (else UNSUPPORTED + WARNING);
//   - every D3D12CreateDevice (device_open + the transient adapter probe) runs under the registry lock, so no tool
//     can be switched on between a create and its registration;
//   - an entry remembers whether DRED was on when its device was created (B7: GPU_CRASH_INFO is honest);
//   - holders = NativeDevices (one per instance + adapter) sharing the entry's device: the live-object check runs
//     only when the last one closes (B6: another instance's objects are not this instance's leaks);
//   - the entry's drain lock orders every holder's info-queue drain (H.2a OC5: the stored-message queue belongs to the
//     ID3D12Device, so two instances sharing it must not interleave count / get / clear).
// Lock order: instance mutex -> registry lock -> entry drain lock (drain never takes the registry lock: device_close
// drains under it). The InfoQueue callback takes none.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal;

const uint MAX_LIVE_DEVICES = 32;  // distinct ID3D12Devices = physical adapters + WARP

struct LiveDevice
{
	void* device;  // ID3D12Device (identity only; each holder owns its own reference)
	uint holders;
	bool dred;     // DRED settings were on when the device was created
	pal::Mutex drain;  // zero = SRWLOCK_INIT; held by drain (device.c3), valid while holders > 0
}

pal::Mutex g_reg @private;  // zero = SRWLOCK_INIT: usable without init, never destroyed
LiveDevice[MAX_LIVE_DEVICES] g_live @private;
uint g_live_count @private;  // entries with holders > 0
bool g_debug_on @private;    // what Rhift switched on (a host enabling a tool itself is invisible here)
bool g_gbv_on @private;
bool g_dred_on @private;
// Instances holding d3d12.dll open (H.2 close). The tool state above lives in d3d12.dll: when it is not resident
// (pal::lib_resident false) with no Rhift holder, it unloaded and took the state along, so the flags reset (a DEBUG
// instance created after every earlier instance was destroyed got a non-debug device: no InfoQueue, no live-object
// check). Checked under the registry lock at the last close (unloaded with it) and at the first open (mapped past the
// last close, unloaded later). Switching a tool on again is safe then: an unloaded DLL means no D3D12 device alive in
// the process. While anyone keeps it mapped, the flags stay: the tools are still on, and switching the debug layer on
// again would remove the host's devices. Blind spot: the host holding it past Rhift's last close, then freeing and
// loading it again before the next instance looks resident throughout (rhift.h).
uint g_lib_holders @private;

fn void reg_lock() @inline => g_reg.lock();
fn void reg_unlock() @inline => g_reg.unlock();

fn LiveDevice* reg_find(void* device) @private
{
	foreach (&e : g_live)
	{
		if (e.holders && e.device == device) return e;
	}
	return null;
}

<*
 Caller holds the registry lock. One more holder of `device` (a fresh entry records whether DRED is on now): its
 entry (stable address, valid until this holder's reg_drop), null = registry full.
*>
fn LiveDevice* reg_add(void* device, bool* dred) @private
{
	LiveDevice* e = reg_find(device);
	if (!e)
	{
		foreach (&f : g_live)
		{
			if (f.holders) continue;
			*f = { .device = device, .dred = g_dred_on };
			g_live_count++;
			e = f;
			break;
		}
		if (!e) return null;
	}
	e.holders++;
	*dred = e.dred;
	return e;
}

<*
 Caller holds the registry lock. Holders of `device` (0 = not registered).
*>
fn uint reg_holders(void* device) @private
{
	LiveDevice* e = reg_find(device);
	return e ? e.holders : 0;
}

<*
 Caller holds the registry lock. Drop one holder of `device`.
*>
fn void reg_drop(void* device) @private
{
	LiveDevice* e = reg_find(device);
	if (!e) return;
	if (--e.holders) return;
	*e = {};
	g_live_count--;
}
