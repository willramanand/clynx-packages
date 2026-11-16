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
	for (uint i = 0; i < p.memoryTypeCount && i < 32; i++)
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
 UNSUPPORTED.
*>
fn int memory_alloc(NativeDevice* d, uint memory, gen::VkMemoryRequirements* req, char[] what, gen::VkDeviceMemory* out)
{
	*out = (gen::VkDeviceMemory)0;
	uint type = memory_type(d, memory, req.memoryTypeBits);
	if (type == NO_MEMORY_TYPE)
	{
		say(d.log, rhift::LOG_ERROR, what, ": no memory type fits");
		return rhift::STATUS_UNSUPPORTED;
	}
	gen::VkMemoryAllocateInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
		.allocationSize = req.size,
		.memoryTypeIndex = type,
	};
	gen::VkResult r = d.vkd.allocateMemory(d.device, &info, null, out);
	if (r != gen::VK_SUCCESS)
	{
		*out = (gen::VkDeviceMemory)0;
		return quiet_oom(d, "vkAllocateMemory", r);
	}
	d.live_children++;
	return rhift::STATUS_OK;
}

fn void memory_free(NativeDevice* d, gen::VkDeviceMemory* m)
{
	if (!*m) return;
	d.vkd.freeMemory(d.device, *m, null);  // implicitly unmaps
	*m = (gen::VkDeviceMemory)0;
	d.live_children--;
}

<*
 Map the whole allocation for its life (host-coherent: no flush / invalidate needed).
*>
fn int map_persistent(NativeDevice* d, gen::VkDeviceMemory m, void** out)
{
	*out = null;
	gen::VkResult r = d.vkd.mapMemory(d.device, m, 0, gen::VK_WHOLE_SIZE, 0, out);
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
	if (r == gen::VK_ERROR_OUT_OF_HOST_MEMORY || r == gen::VK_ERROR_OUT_OF_DEVICE_MEMORY) return rhift::STATUS_OUT_OF_MEMORY;
	return fail(d.log, what, r);
}
