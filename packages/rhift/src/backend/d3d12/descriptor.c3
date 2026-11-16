// D3D12 CPU descriptors (M1 1.5 P): one CPU-only (non-shader-visible) RTV heap + one CBV_SRV_UAV heap per native
// device, fixed capacity, free list per heap. Made on the first view, released when the last descriptor goes (so the
// device's live-object check never sees them: views die before their device, queue.c3 device_teardown). Callers hold
// the instance mutex (every view create / destroy runs under it), which serializes this allocator.
// Shader-visible heaps + bind groups: 1.7b.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::backend::d3d12::gen;

const uint RTV_CAPACITY = 1024;
const uint SRV_CAPACITY = 4096;
const uint NO_DESCRIPTOR = 0xFFFF_FFFF;

enum DescriptorKind : char
{
	RTV,
	SRV,
}

struct CpuHeap
{
	void* heap;     // ID3D12DescriptorHeap
	usz start;      // CPU handle of slot 0
	uint stride;
	uint capacity;
	uint high_water;
	uint free_count;
	uint* free;     // [capacity] released slots (stack)
}

struct Descriptors
{
	CpuHeap[2] heaps;  // by DescriptorKind
	uint live;
}

fn int heap_open(NativeDevice* d, CpuHeap* h, gen::D3D12DescriptorHeapType type, uint capacity) @private
{
	gen::D3D12DescriptorHeapDesc desc = { .type = type, .numDescriptors = capacity,
		.flags = gen::D3D12_DESCRIPTOR_HEAP_FLAG_NONE, .nodeMask = 0 };
	int hr = ((gen::FnID3D12Device_CreateDescriptorHeap)slot(d.device, gen::ID3D12DEVICE_CREATEDESCRIPTORHEAP))(
		d.device, &desc, &gen::iid_ID3D12DescriptorHeap, &h.heap);
	if (hr < 0)
	{
		h.heap = null;
		return fail(d.log, "ID3D12Device::CreateDescriptorHeap", hr);
	}
	gen::D3D12CpuDescriptorHandle start;
	((gen::FnID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart)slot(h.heap,
		gen::ID3D12DESCRIPTORHEAP_GETCPUDESCRIPTORHANDLEFORHEAPSTART))(h.heap, &start);
	h.start = start.ptr;
	h.stride = ((gen::FnID3D12Device_GetDescriptorHandleIncrementSize)slot(d.device,
		gen::ID3D12DEVICE_GETDESCRIPTORHANDLEINCREMENTSIZE))(d.device, type);
	h.capacity = capacity;
	h.free = pal::mem_alloc(d.inst.alloc, (usz)capacity * uint::size, uint::alignment) ?? null;
	if (!h.free) return rhift::STATUS_OUT_OF_MEMORY;
	if (!h.start || !h.stride)
	{
		say(d.log, rhift::LOG_ERROR, "descriptor heap: no CPU start / increment");
		return rhift::STATUS_INTERNAL;
	}
	return rhift::STATUS_OK;
}

fn void descriptors_close(NativeDevice* d) @private
{
	Descriptors* ds = d.descriptors;
	if (!ds) return;
	foreach (&h : ds.heaps)
	{
		if (h.free) pal::mem_free(d.inst.alloc, h.free);
		release(&h.heap);
	}
	pal::mem_free(d.inst.alloc, ds);
	d.descriptors = null;
}

fn int descriptors_open(NativeDevice* d) @private
{
	if (d.descriptors) return rhift::STATUS_OK;
	Descriptors* ds = pal::mem_alloc(d.inst.alloc, Descriptors::size, Descriptors::alignment) ?? null;
	if (!ds) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(ds, 0, Descriptors::size);
	d.descriptors = ds;
	int status = heap_open(d, &ds.heaps[DescriptorKind.RTV.ordinal], gen::D3D12_DESCRIPTOR_HEAP_TYPE_RTV, RTV_CAPACITY);
	if (!status) status = heap_open(d, &ds.heaps[DescriptorKind.SRV.ordinal], gen::D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV, SRV_CAPACITY);
	if (status) descriptors_close(d);
	return status;
}

<*
 Take a free descriptor of `kind`: `*index` + `*cpu` (its CPU handle). Full heap → OUT_OF_MEMORY.
*>
fn int descriptor_take(NativeDevice* d, DescriptorKind kind, uint* index, gen::D3D12CpuDescriptorHandle* cpu)
{
	*index = NO_DESCRIPTOR;
	int status = descriptors_open(d);
	if (status) return status;
	Descriptors* ds = d.descriptors;
	CpuHeap* h = &ds.heaps[kind.ordinal];
	uint i;
	if (h.free_count)
	{
		i = h.free[--h.free_count];
	}
	else if (h.high_water < h.capacity)
	{
		i = h.high_water++;
	}
	else
	{
		if (!ds.live) descriptors_close(d);
		say(d.log, rhift::LOG_WARNING, kind == RTV ? "RTV descriptor heap full" : "SRV descriptor heap full");
		return rhift::STATUS_OUT_OF_MEMORY;
	}
	ds.live++;
	*index = i;
	cpu.ptr = h.start + (usz)i * h.stride;
	return rhift::STATUS_OK;
}

fn void descriptor_give(NativeDevice* d, DescriptorKind kind, uint index)
{
	Descriptors* ds = d.descriptors;
	if (!ds || index == NO_DESCRIPTOR) return;
	CpuHeap* h = &ds.heaps[kind.ordinal];
	h.free[h.free_count++] = index;
	if (!--ds.live) descriptors_close(d);  // last one: no heap outlives the views (live-object check)
}
