// NONE backend: no GPU. Objects exist only as handle-table slots, so every ABI check (descs, handles, threads) runs
// with nothing below it (tests, ABI fuzzing). The core calls these hooks where a real backend creates / frees
// native objects (src/rhift/backend.c3). One virtual adapter; caps = the T0 floor every real backend meets.
module rhift::backend::none;
import rhift, rhift::pal;

fn int instance_open(pal::Allocator* a, Log* log, uint flags, void** out)
{
	*out = null;
	return rhift::STATUS_OK;
}

fn void instance_close(void* native) {}

fn uint adapter_count(void* native) => 1;

fn void adapter_info(void* native, uint index, AdapterInfo* out)
{
	out.type = rhift::ADAPTER_TYPE_SOFTWARE;
	char[] name = "Rhift NONE (no GPU)";
	pal::mem_copy(&out.name, name.ptr, name.len);
	out.name[name.len] = 0;
}

fn int device_open(void* native_instance, uint adapter_index, void** out)
{
	*out = null;
	return rhift::STATUS_OK;
}

fn void device_close(void* native) {}

fn void device_caps(void* native, DeviceCaps* out)
{
	out.max_texture_2d = 16384;
	out.max_push_bytes = 128;
	out.uniform_offset_align = 256;
	out.copy_row_pitch_align = 256;
	out.copy_offset_align = 512;
	out.max_color_attachments = 8;
}
