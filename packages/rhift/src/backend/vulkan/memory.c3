// Vulkan memory (VK-1.5a, mirror of D3D12 1.4 P): every resource gets its own VkDeviceMemory (DeviceDesc
// memory_strategy COMMITTED) of the type its RhiftMemory names, picked from the requirements' memoryTypeBits in the
// driver's order (the spec orders types so the first match is the preferred one):
//   DEVICE   → DEVICE_LOCAL, else any allowed type;
//   UPLOAD   → HOST_VISIBLE | HOST_COHERENT;
//   READBACK → HOST_VISIBLE | HOST_COHERENT | HOST_CACHED, else HOST_VISIBLE | HOST_COHERENT.
// Host types always coherent: the ABI has no flush / invalidate entry. Heaps / suballocation / the ring are F.
module rhift::backend::vulkan;
import rhift, rhift::backend::vulkan::gen;

const uint NO_MEMORY_TYPE = 0xFFFF_FFFF;

fn uint first_type(NativeDevice* d, uint bits, uint want) @private
{
	gen::VkPhysicalDeviceMemoryProperties* p = &d.memory_props;
	for (uint i = 0; i < p.memoryTypeCount && i < 32; i++)  // H.3j E16: VK_MAX_MEMORY_TYPES (and the 32-bit mask)
	{
		if (bits & (1u << i) && (p.memoryTypes[i].propertyFlags & want) == want) return i;
	}
	return NO_MEMORY_TYPE;
}

<*
 Memory type index for `memory` (RHIFT_MEMORY_*) among `bits`, or NO_MEMORY_TYPE.
*>
fn uint memory_type(NativeDevice* d, uint memory, uint bits)
{
	uint host = gen::VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | gen::VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
	switch (memory)
	{
		case rhift::MEMORY_UPLOAD:
			return first_type(d, bits, host);
		case rhift::MEMORY_READBACK:
			uint t = first_type(d, bits, host | gen::VK_MEMORY_PROPERTY_HOST_CACHED_BIT);
			return t != NO_MEMORY_TYPE ? t : first_type(d, bits, host);
		default:
			uint t = first_type(d, bits, gen::VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
			return t != NO_MEMORY_TYPE ? t : first_type(d, bits, 0);
	}
}

<*
 vkAllocateMemory for `req` on the type `memory` names; `*out` = the allocation (counted in live_children).
 Out of memory → OUT_OF_MEMORY without an ERROR line (a host-sized request, as D3D12); no fitting type → ERROR +
 UNSUPPORTED. `min_size`: the bytes the resource needs (a buffer's byte_size: the host writes that much through the
 persistent map); a driver size below it or 0 → ERROR + INTERNAL (H.3j G06). req.alignment is not read: every
 allocation is dedicated and bound at offset 0.
*>
fn int memory_alloc(NativeDevice* d, uint memory, gen::VkMemoryRequirements* req, ulong min_size, char[] what,
	gen::VkDeviceMemory* out)
{
	*out = (gen::VkDeviceMemory)0;
	if (!req.size || req.size < min_size)  // H.3j G06
	{
		say(d.log, rhift::LOG_ERROR, what, ": driver memory requirements smaller than the resource (driver contract)");
		return rhift::STATUS_INTERNAL;
	}
	uint type = memory_type(d, memory, req.memoryTypeBits);
	if (type == NO_MEMORY_TYPE)
	{
		say(d.log, rhift::LOG_ERROR, what, ": no memory type fits");
		return rhift::STATUS_UNSUPPORTED;
	}
	uint heap_index = d.memory_props.memoryTypes[type].heapIndex;
	if (heap_index >= d.memory_props.memoryHeapCount || heap_index >= gen::VK_MAX_MEMORY_HEAPS)  // H.3j E17
	{
		say(d.log, rhift::LOG_ERROR, what, ": driver memory type names a heap past the heap list (driver contract)");
		return rhift::STATUS_INTERNAL;  // H.2e; H.3j: a driver lie, not a capability
	}
	gen::VkDeviceSize heap = d.memory_props.memoryHeaps[heap_index].size;
	if (!allocation_fits(req.size, d.max_allocation_size, heap, d.allocations, d.limits.maxMemoryAllocationCount))
	{
		return rhift::STATUS_OUT_OF_MEMORY;  // H.1 C2 / C4: past a device limit; quiet like a driver OOM
	}
	gen::VkMemoryAllocateInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
		.allocationSize = req.size,
		.memoryTypeIndex = type,
	};
	gen::VkResult r = d.vkd.allocateMemory(d.device, &info, null, out);
	r = made(r, (ulong)*out != 0);  // H.3j G07
	if (r != gen::VK_SUCCESS)
	{
		*out = (gen::VkDeviceMemory)0;
		return quiet_oom(d, "vkAllocateMemory", r);
	}
	d.live_children++;
	d.allocations++;
	return rhift::STATUS_OK;
}

<*
 H.1 C2 / C4: one more allocation of `size` stays within maxMemoryAllocationSize, the heap's size and
 maxMemoryAllocationCount (`live` allocations now). Allocating past any of them is a VU violation, not an OOM.
*>
fn bool allocation_fits(ulong size, ulong max_size, ulong heap_size, uint live, uint max_count)
{
	return size <= max_size && size <= heap_size && count_fits(live, max_count);
}

<*
 H.1 C4 / C19: one more object with `live` alive now stays under a device count limit.
*>
fn bool count_fits(uint live, uint max_count) @inline => live < max_count;

fn void memory_free(NativeDevice* d, gen::VkDeviceMemory* m)
{
	if (!*m) return;
	d.vkd.freeMemory(d.device, *m, null);  // implicitly unmaps
	*m = (gen::VkDeviceMemory)0;
	d.live_children--;
	d.allocations--;
}

<*
 Map the whole allocation for its life (host-coherent: no flush / invalidate needed).
*>
fn int map_persistent(NativeDevice* d, gen::VkDeviceMemory m, void** out)
{
	*out = null;
	gen::VkResult r = d.vkd.mapMemory(d.device, m, 0, gen::VK_WHOLE_SIZE, 0, out);
	r = made(r, (void*)*out != null);  // H.3j G08: the host writes through this pointer
	if (r != gen::VK_SUCCESS)
	{
		*out = null;
		return quiet_oom(d, "vkMapMemory", r);
	}
	return rhift::STATUS_OK;
}

<*
 Status of a failed create / allocate: out of host / device memory → OUT_OF_MEMORY silently, else `fail` (ERROR).
*>
fn int quiet_oom(NativeDevice* d, char[] what, gen::VkResult r)
{
	if (status_of(r) == rhift::STATUS_OUT_OF_MEMORY) return rhift::STATUS_OUT_OF_MEMORY;  // C9: every OOM-class code
	return fail(d.log, what, r);
}
