// Vulkan barriers (VK-1.9, mirror of D3D12 1.9 P): one core batch = one vkCmdPipelineBarrier2 (synchronization2, a
// T0 device feature) carrying image, buffer and global barriers. No per-image state: the caller's before / after
// access bits name both sides (1.9 design), so the image layout comes from the side's access group:
//   0 → UNDEFINED (before only; the core refuses after 0 on a texture), COLOR_ATTACHMENT → COLOR_ATTACHMENT_OPTIMAL,
//   SAMPLED → SHADER_READ_ONLY_OPTIMAL, STORAGE_* → GENERAL, COPY_SRC → TRANSFER_SRC_OPTIMAL,
//   COPY_DST → TRANSFER_DST_OPTIMAL, PRESENT → PRESENT_SRC_KHR.
// DISCARD → old layout UNDEFINED (the source stage / access stay: later writes still wait for earlier ones).
// Access + stage per bit: shader accesses (UNIFORM, SAMPLED, STORAGE_*) take the side's stage bits (0 = vertex +
// fragment shader), the rest their fixed stage (vertex / index input, colour output, copy, draw-indirect, host).
// Access 0 / PRESENT = stage NONE + access NONE (nothing to wait for / make available; a present acquire is the
// swapchain semaphore's job; VK-1.10: on a swapchain image a NONE source stage becomes COLOR_ATTACHMENT_OUTPUT so the
// layout transition chains after the submit's acquire-semaphore wait). UPLOAD / READBACK buffers are barriered like any other (HOST_READ → HOST stage makes the
// copy visible to the mapped pointer). Whole resource, queue family IGNORED (T0: one queue).
module rhift::backend::vulkan;
import rhift, rhift::pal, rhift::backend::vulkan::gen;

struct SyncScope @private
{
	gen::VkPipelineStageFlags2 stages;
	gen::VkAccessFlags2 access;
}

fn gen::VkPipelineStageFlags2 shader_stages(uint stages) @private
{
	gen::VkPipelineStageFlags2 s;
	if (stages & rhift::STAGE_VERTEX) s |= gen::VK_PIPELINE_STAGE_2_VERTEX_SHADER_BIT;
	if (stages & rhift::STAGE_FRAGMENT) s |= gen::VK_PIPELINE_STAGE_2_FRAGMENT_SHADER_BIT;
	if (stages & rhift::STAGE_COMPUTE) s |= gen::VK_PIPELINE_STAGE_2_COMPUTE_SHADER_BIT;
	if (!s) s = gen::VK_PIPELINE_STAGE_2_VERTEX_SHADER_BIT | gen::VK_PIPELINE_STAGE_2_FRAGMENT_SHADER_BIT;
	return s;
}

fn SyncScope sync_scope(uint access, uint stages) @private
{
	SyncScope r;
	gen::VkPipelineStageFlags2 shader = shader_stages(stages);
	if (access & rhift::ACCESS_BIT_VERTEX_INPUT)
	{
		r.stages |= gen::VK_PIPELINE_STAGE_2_VERTEX_ATTRIBUTE_INPUT_BIT;
		r.access |= gen::VK_ACCESS_2_VERTEX_ATTRIBUTE_READ_BIT;
	}
	if (access & rhift::ACCESS_BIT_INDEX)
	{
		r.stages |= gen::VK_PIPELINE_STAGE_2_INDEX_INPUT_BIT;
		r.access |= gen::VK_ACCESS_2_INDEX_READ_BIT;
	}
	if (access & rhift::ACCESS_BIT_UNIFORM)
	{
		r.stages |= shader;
		r.access |= gen::VK_ACCESS_2_UNIFORM_READ_BIT;
	}
	if (access & rhift::ACCESS_BIT_SAMPLED)
	{
		r.stages |= shader;
		r.access |= gen::VK_ACCESS_2_SHADER_SAMPLED_READ_BIT;
	}
	if (access & rhift::ACCESS_BIT_STORAGE_READ)
	{
		r.stages |= shader;
		r.access |= gen::VK_ACCESS_2_SHADER_STORAGE_READ_BIT;
	}
	if (access & rhift::ACCESS_BIT_STORAGE_WRITE)
	{
		r.stages |= shader;
		r.access |= gen::VK_ACCESS_2_SHADER_STORAGE_WRITE_BIT;
	}
	if (access & rhift::ACCESS_BIT_COLOR_ATTACHMENT)
	{
		r.stages |= gen::VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT;
		r.access |= gen::VK_ACCESS_2_COLOR_ATTACHMENT_READ_BIT | gen::VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT;
	}
	if (access & rhift::ACCESS_BIT_COPY_SRC)
	{
		r.stages |= gen::VK_PIPELINE_STAGE_2_COPY_BIT;
		r.access |= gen::VK_ACCESS_2_TRANSFER_READ_BIT;
	}
	if (access & rhift::ACCESS_BIT_COPY_DST)
	{
		r.stages |= gen::VK_PIPELINE_STAGE_2_COPY_BIT;
		r.access |= gen::VK_ACCESS_2_TRANSFER_WRITE_BIT;
	}
	if (access & rhift::ACCESS_BIT_INDIRECT)
	{
		r.stages |= gen::VK_PIPELINE_STAGE_2_DRAW_INDIRECT_BIT;
		r.access |= gen::VK_ACCESS_2_INDIRECT_COMMAND_READ_BIT;
	}
	if (access & rhift::ACCESS_BIT_HOST_READ)
	{
		r.stages |= gen::VK_PIPELINE_STAGE_2_HOST_BIT;
		r.access |= gen::VK_ACCESS_2_HOST_READ_BIT;
	}
	return r;  // 0 / PRESENT: NONE + NONE
}

<*
 One layout group per texture side (core-checked).
*>
fn gen::VkImageLayout image_layout(uint access) @private
{
	if (!access) return gen::VK_IMAGE_LAYOUT_UNDEFINED;
	if (access & rhift::ACCESS_BIT_COLOR_ATTACHMENT) return gen::VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
	if (access & (rhift::ACCESS_BIT_STORAGE_READ | rhift::ACCESS_BIT_STORAGE_WRITE)) return gen::VK_IMAGE_LAYOUT_GENERAL;
	if (access & rhift::ACCESS_BIT_SAMPLED) return gen::VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
	if (access & rhift::ACCESS_BIT_COPY_SRC) return gen::VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
	if (access & rhift::ACCESS_BIT_COPY_DST) return gen::VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
	if (access & rhift::ACCESS_BIT_PRESENT) return gen::VK_IMAGE_LAYOUT_PRESENT_SRC_KHR;
	return gen::VK_IMAGE_LAYOUT_GENERAL;  // unreachable (core: texture bits are the groups above)
}

fn int cmd_barrier(void* native, BarrierItem* items, uint count)
{
	NativeList* l = native;
	NativeDevice* d = l.dev;
	uint images;
	uint buffers;
	uint globals;
	for (uint i = 0; i < count; i++)
	{
		switch (items[i].kind)
		{
			case rhift::BARRIER_KIND_TEXTURE: images++;
			case rhift::BARRIER_KIND_BUFFER: buffers++;
			default: globals++;
		}
	}
	usz image_bytes = (usz)images * gen::VkImageMemoryBarrier2::size;
	usz buffer_bytes = (usz)buffers * gen::VkBufferMemoryBarrier2::size;
	usz global_bytes = (usz)globals * gen::VkMemoryBarrier2::size;
	char* scratch = pal::mem_alloc(d.inst.alloc, image_bytes + buffer_bytes + global_bytes, 8) ?? null;
	if (!scratch) return rhift::STATUS_OUT_OF_MEMORY;
	defer pal::mem_free(d.inst.alloc, scratch);
	gen::VkImageMemoryBarrier2* ib = (gen::VkImageMemoryBarrier2*)scratch;
	gen::VkBufferMemoryBarrier2* bb = (gen::VkBufferMemoryBarrier2*)(scratch + image_bytes);
	gen::VkMemoryBarrier2* gb = (gen::VkMemoryBarrier2*)(scratch + image_bytes + buffer_bytes);
	uint ni;
	uint nb;
	uint ng;
	for (uint i = 0; i < count; i++)
	{
		BarrierItem* it = &items[i];
		SyncScope src = sync_scope(it.before, it.stages_before);
		SyncScope dst = sync_scope(it.after, it.stages_after);
		switch (it.kind)
		{
			case rhift::BARRIER_KIND_TEXTURE:
				NativeTexture* t = it.native;
				if (t.swapchain && !src.stages) src.stages = gen::VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT;
				ib[ni++] = {
					.sType = gen::VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2,
					.srcStageMask = src.stages,
					.srcAccessMask = src.access,
					.dstStageMask = dst.stages,
					.dstAccessMask = dst.access,
					.oldLayout = it.flags & rhift::BARRIER_FLAG_DISCARD ? gen::VK_IMAGE_LAYOUT_UNDEFINED : image_layout(it.before),
					.newLayout = image_layout(it.after),
					.srcQueueFamilyIndex = gen::VK_QUEUE_FAMILY_IGNORED,
					.dstQueueFamilyIndex = gen::VK_QUEUE_FAMILY_IGNORED,
					.image = t.image,
					.subresourceRange = { .aspectMask = gen::VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0,
						.levelCount = gen::VK_REMAINING_MIP_LEVELS, .baseArrayLayer = 0,
						.layerCount = gen::VK_REMAINING_ARRAY_LAYERS },
				};
			case rhift::BARRIER_KIND_BUFFER:
				bb[nb++] = {
					.sType = gen::VK_STRUCTURE_TYPE_BUFFER_MEMORY_BARRIER_2,
					.srcStageMask = src.stages,
					.srcAccessMask = src.access,
					.dstStageMask = dst.stages,
					.dstAccessMask = dst.access,
					.srcQueueFamilyIndex = gen::VK_QUEUE_FAMILY_IGNORED,
					.dstQueueFamilyIndex = gen::VK_QUEUE_FAMILY_IGNORED,
					.buffer = ((NativeBuffer*)it.native).buffer,
					.offset = 0,
					.size = gen::VK_WHOLE_SIZE,
				};
			default:  // GLOBAL (storage accesses only, core)
				gb[ng++] = {
					.sType = gen::VK_STRUCTURE_TYPE_MEMORY_BARRIER_2,
					.srcStageMask = src.stages,
					.srcAccessMask = src.access,
					.dstStageMask = dst.stages,
					.dstAccessMask = dst.access,
				};
		}
	}
	gen::VkDependencyInfo dep = {
		.sType = gen::VK_STRUCTURE_TYPE_DEPENDENCY_INFO,
		.memoryBarrierCount = ng,
		.pMemoryBarriers = ng ? gb : null,
		.bufferMemoryBarrierCount = nb,
		.pBufferMemoryBarriers = nb ? bb : null,
		.imageMemoryBarrierCount = ni,
		.pImageMemoryBarriers = ni ? ib : null,
	};
	d.vkd.cmdPipelineBarrier2(l.cb, &dep);
	return rhift::STATUS_OK;
}
