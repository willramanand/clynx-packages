// D3D12 CPU descriptors (M1 1.5 P; chained H0f): per native device one chain of CPU-only (non-shader-visible) RTV
// heaps + one of CBV_SRV_UAV heaps. A chain grows by one heap (chunk_size slots) when full, no cap; released slots go
// on a free stack and are reused first. Index = chunk * chunk_size + slot. Made on the first view, every heap released
// when the last descriptor goes (so the device's live-object check never sees them: views die before their device,
// queue.c3 device_teardown). Callers hold the instance mutex (every view create / destroy runs under it), which
// serializes this allocator. Users of a descriptor read the CPU handle stored in the view (resource.c3 NativeView),
// never the chain: it may grow meanwhile.
// Shader-visible heaps + bind groups: 1.7b.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::backend::d3d12::gen;

const uint RTV_CHUNK = 1024;  // slots per heap in the chain
const uint SRV_CHUNK = 4096;
const uint NO_DESCRIPTOR = 0xFFFF_FFFF;

enum DescriptorKind : char
{
	RTV,
	SRV,
}

struct HeapChunk
{
	void* heap;  // ID3D12DescriptorHeap
	usz start;   // CPU handle of slot 0
}

struct CpuHeap
{
	gen::D3D12DescriptorHeapType type;
	uint chunk_size;    // slots per heap
	uint stride;
	HeapChunk* chunks;  // [chunk_cap], the first chunk_count made
	uint chunk_count;
	uint chunk_cap;
	uint high_water;    // slots ever handed out (<= chunk_count * chunk_size)
	uint free_count;
	uint* free;         // [chunk_count * chunk_size] released slots (stack): a give never needs to grow it
}

struct Descriptors
{
	CpuHeap[2] heaps;  // by DescriptorKind
	uint live;
}

<*
 Append one heap to the chain (growing the chunk array + free stack to match). Failure leaves the chain as it was
 (live descriptors untouched).
*>
fn int heap_grow(NativeDevice* d, CpuHeap* h) @private
{
	pal::Allocator* a = d.inst.alloc;
	if ((ulong)(h.chunk_count + 1) * h.chunk_size >= NO_DESCRIPTOR)
	{
		say(d.log, rhift::LOG_ERROR, "descriptor chain: index space exhausted");
		return rhift::STATUS_OUT_OF_MEMORY;
	}
	if (h.chunk_count == h.chunk_cap)
	{
		uint cap = h.chunk_cap ? h.chunk_cap * 2 : 4;
		HeapChunk* chunks = pal::mem_alloc(a, (usz)cap * HeapChunk::size, HeapChunk::alignment) ?? null;
		if (!chunks) return rhift::STATUS_OUT_OF_MEMORY;
		if (h.chunks)
		{
			pal::mem_copy(chunks, h.chunks, (usz)h.chunk_count * HeapChunk::size);
			pal::mem_free(a, h.chunks);
		}
		h.chunks = chunks;
		h.chunk_cap = cap;
	}
	uint slots = (h.chunk_count + 1) * h.chunk_size;
	uint* free = pal::mem_alloc(a, (usz)slots * uint::size, uint::alignment) ?? null;
	if (!free) return rhift::STATUS_OUT_OF_MEMORY;
	gen::D3D12DescriptorHeapDesc desc = { .type = h.type, .numDescriptors = h.chunk_size,
		.flags = gen::D3D12_DESCRIPTOR_HEAP_FLAG_NONE, .nodeMask = 0 };
	void* heap;
	int hr = ((gen::FnID3D12Device_CreateDescriptorHeap)slot(d.device, gen::ID3D12DEVICE_CREATEDESCRIPTORHEAP))(
		d.device, &desc, &gen::iid_ID3D12DescriptorHeap, &heap);
	if (hr < 0)
	{
		pal::mem_free(a, free);
		return fail(d.log, "ID3D12Device::CreateDescriptorHeap", hr);
	}
	gen::D3D12CpuDescriptorHandle start;
	((gen::FnID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart)slot(heap,
		gen::ID3D12DESCRIPTORHEAP_GETCPUDESCRIPTORHANDLEFORHEAPSTART))(heap, &start);
	if (!h.stride)
	{
		h.stride = ((gen::FnID3D12Device_GetDescriptorHandleIncrementSize)slot(d.device,
			gen::ID3D12DEVICE_GETDESCRIPTORHANDLEINCREMENTSIZE))(d.device, h.type);
	}
	if (!start.ptr || !h.stride)
	{
		release(&heap);
		pal::mem_free(a, free);
		say(d.log, rhift::LOG_ERROR, "descriptor heap: no CPU start / increment");
		return rhift::STATUS_INTERNAL;
	}
	if (h.free)
	{
		pal::mem_copy(free, h.free, (usz)h.free_count * uint::size);
		pal::mem_free(a, h.free);
	}
	h.free = free;
	h.chunks[h.chunk_count++] = { .heap = heap, .start = start.ptr };
	return rhift::STATUS_OK;
}

fn void descriptors_close(NativeDevice* d) @private
{
	Descriptors* ds = d.descriptors;
	if (!ds) return;
	foreach (&h : ds.heaps)
	{
		for (uint i = 0; i < h.chunk_count; i++) release(&h.chunks[i].heap);
		if (h.chunks) pal::mem_free(d.inst.alloc, h.chunks);
		if (h.free) pal::mem_free(d.inst.alloc, h.free);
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
	ds.heaps[DescriptorKind.RTV.ordinal].type = gen::D3D12_DESCRIPTOR_HEAP_TYPE_RTV;
	ds.heaps[DescriptorKind.RTV.ordinal].chunk_size = RTV_CHUNK;
	ds.heaps[DescriptorKind.SRV.ordinal].type = gen::D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV;
	ds.heaps[DescriptorKind.SRV.ordinal].chunk_size = SRV_CHUNK;
	d.descriptors = ds;
	return rhift::STATUS_OK;
}

<*
 Take a free descriptor of `kind`: `*index` (for descriptor_give) + `*cpu` (its CPU handle; the caller keeps it).
 Chain full → one more heap; OUT_OF_MEMORY / INTERNAL only when that heap cannot be made.
*>
fn int descriptor_take(NativeDevice* d, DescriptorKind kind, uint* index, gen::D3D12CpuDescriptorHandle* cpu)
{
	*index = NO_DESCRIPTOR;
	cpu.ptr = 0;
	int status = descriptors_open(d);
	if (status) return status;
	Descriptors* ds = d.descriptors;
	CpuHeap* h = &ds.heaps[kind.ordinal];
	uint i;
	if (h.free_count)
	{
		i = h.free[--h.free_count];
	}
	else
	{
		if (h.high_water == h.chunk_count * h.chunk_size)
		{
			status = heap_grow(d, h);
			if (status)
			{
				if (!ds.live) descriptors_close(d);
				return status;
			}
		}
		i = h.high_water++;
	}
	ds.live++;
	*index = i;
	cpu.ptr = h.chunks[i / h.chunk_size].start + (usz)(i % h.chunk_size) * h.stride;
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
