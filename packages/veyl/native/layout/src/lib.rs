//! Private Taffy kernel selected by the Windows GPUI C3 layout engine.
//! Uses Taffy (MIT), https://github.com/DioxusLabs/taffy, pinned to GPUI's 0.15.0.
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::ffi::c_void;
use taffy::prelude::*;

// Mirrors C3 ui::layout::NODE_LIMIT (reported by gpui_c3_layout_cache_abi field 4 and
// checked by the C3 backend). Every export checks count <= LIMIT and capacity >= produced
// length before writing caller memory; all working storage is heap Vec sized from count.
const LIMIT: usize = 1 << 19;
// Layout depth: up to two layout levels per C3 element (content + children
// lay out as grid -> flow), so 2 x ui::elements::DEPTH (256) + 1. Mirrors C3
// ui::layout::DEPTH_LIMIT (cache ABI field 5, checked by the C3 backend).
const DEPTH_LIMIT: usize = 2 * 256 + 1;

/// Copies a solved result into caller memory only when it fits the declared capacity.
unsafe fn copy_out<T: Copy>(values: &[T], output: *mut T, capacity: u32) -> i32 {
    if values.len() > capacity as usize { return 1; }
    std::ptr::copy_nonoverlapping(values.as_ptr(), output, values.len()); 0
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct Node {
    parent: u32, // Root is UINT32_MAX; every other parent precedes its children.
    display: u32, // 0 flex, 1 grid, 2 none, 3 block
    direction: u32, // 0 row, 1 column, 2 row-reverse, 3 column-reverse
    columns: u32, // Equal fractional grid columns; zero outside grid.
    width: f32, // -1 auto, otherwise nonnegative pixels
    height: f32,
    grow: f32,
    shrink: f32,
    gap_x: f32,
    gap_y: f32,
    padding: f32,
    intrinsic_width: f32,
    intrinsic_height: f32,
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct Bounds {
    x: f32,
    y: f32,
    width: f32,
    height: f32,
}

fn nonnegative(value: f32) -> bool { value.is_finite() && value >= 0.0 }
fn dimension(value: f32) -> Dimension {
    if value == -1.0 { auto() } else { length(value) }
}

#[repr(C)]
pub struct Space {
    width_kind: u32,
    height_kind: u32,
    width: f32,
    height: f32,
}

#[repr(C)]
pub struct Measurement {
    node: u32,
    known_mask: u32,
    width_kind: u32,
    height_kind: u32,
    known_width: f32,
    known_height: f32,
    available_width: f32,
    available_height: f32,
}

#[repr(C)]
#[derive(Default)]
pub struct MeasuredSize { width: f32, height: f32 }

type MeasureFn = Option<unsafe extern "C" fn(*const Measurement, *mut MeasuredSize, *mut c_void) -> i32>;

fn decode_space(kind: u32, pixels: f32) -> Result<AvailableSpace, i32> {
    match kind {
        0 if pixels.is_finite() => Ok(AvailableSpace::Definite(pixels)),
        1 if pixels == 0.0 => Ok(AvailableSpace::MinContent),
        2 if pixels == 0.0 => Ok(AvailableSpace::MaxContent),
        _ => Err(1),
    }
}

fn encode_space(space: AvailableSpace) -> (u32, f32) {
    match space {
        AvailableSpace::Definite(value) => (0, value),
        AvailableSpace::MinContent => (1, 0.0),
        AvailableSpace::MaxContent => (2, 0.0),
    }
}

fn solve(nodes: &[Node], available: Size<AvailableSpace>, callback: MeasureFn,
    callback_context: *mut c_void) -> Result<Vec<Bounds>, i32> {
    let mut parents = Vec::with_capacity(nodes.len());
    let mut styles = Vec::with_capacity(nodes.len());
    let mut intrinsic = Vec::with_capacity(nodes.len());
    for n in nodes {
        if n.display > 3 || n.direction > 3 || n.columns > 64
            || (n.display == 1 && n.columns == 0) || (n.display != 1 && n.columns != 0)
            || ![n.width, n.height].iter().all(|v| *v == -1.0 || nonnegative(*v))
            || ![n.grow, n.shrink, n.gap_x, n.gap_y, n.padding, n.intrinsic_width, n.intrinsic_height]
                .iter().all(|v| nonnegative(*v)) { return Err(1); }
        parents.push(n.parent);
        intrinsic.push(Size { width: n.intrinsic_width, height: n.intrinsic_height });
        styles.push(Style {
            display: match n.display { 0 => Display::Flex, 1 => Display::Grid, 2 => Display::None, _ => Display::Block },
            flex_direction: match n.direction { 0 => FlexDirection::Row, 1 => FlexDirection::Column,
                2 => FlexDirection::RowReverse, _ => FlexDirection::ColumnReverse },
            size: Size { width: dimension(n.width), height: dimension(n.height) },
            flex_grow: n.grow,
            flex_shrink: n.shrink,
            gap: Size { width: length(n.gap_x), height: length(n.gap_y) },
            padding: Rect { left: length(n.padding), right: length(n.padding), top: length(n.padding), bottom: length(n.padding) },
            grid_template_columns: if n.columns > 0 { vec![fr(1.0); n.columns as usize] } else { vec![] },
            ..Default::default()
        });
    }
    solve_tree(&parents, &styles, &intrinsic, available, callback, callback_context)
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct BoxEdges { left:f32, top:f32, right:f32, bottom:f32 }
#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct BoxBounds { bounds:Bounds, content:BoxEdges, border:BoxEdges }
fn solve_tree(parents: &[u32], styles: &[Style], intrinsic: &[Size<f32>],
    available: Size<AvailableSpace>, callback: MeasureFn, callback_context: *mut c_void) -> Result<Vec<Bounds>, i32> {
    Ok(solve_tree_boxes(parents,styles,intrinsic,available,callback,callback_context)?.into_iter().map(|b|b.bounds).collect())
}
fn solve_tree_boxes(parents: &[u32], styles: &[Style], intrinsic: &[Size<f32>],
    available: Size<AvailableSpace>, callback: MeasureFn, callback_context: *mut c_void) -> Result<Vec<BoxBounds>, i32> {
    if parents.is_empty() || parents.len() > LIMIT || styles.len() != parents.len() || intrinsic.len() != parents.len() { return Err(1); }
    let mut depths = vec![0; parents.len()];
    let mut children = vec![Vec::new(); parents.len()];
    for (index, &parent) in parents.iter().enumerate() {
        if (index == 0 && parent != u32::MAX) || (index > 0 && parent as usize >= index) { return Err(1); }
        if index > 0 {
            let parent = parent as usize;
            depths[index] = depths[parent] + 1;
            if depths[index] > DEPTH_LIMIT { return Err(1); }
            children[parent].push(index);
        }
    }
    let mut tree = TaffyTree::<(u32, Size<f32>)>::new();
    tree.disable_rounding();
    let mut ids = vec![None; parents.len()];
    // Children are created before their parent; no native ID crosses the ABI.
    for index in (0..parents.len()).rev() {
        let style = styles[index].clone();
        let id = if children[index].is_empty() {
            tree.new_leaf_with_context(style, (index as u32, intrinsic[index]))
        } else {
            let child_ids: Vec<_> = children[index].iter().map(|&i| ids[i].unwrap()).collect();
            tree.new_with_children(style, &child_ids)
        }.map_err(|_| 2)?;
        ids[index] = Some(id);
    }
    let ids: Vec<_> = ids.into_iter().map(Option::unwrap).collect();
    let depth = depths.iter().copied().max().unwrap_or(0);
    layout_tree_boxes(&mut tree,&ids,depth,available,callback,callback_context)
}
// Shared by stateless oracle and retained adapter: identical measurement and
// output admission, with no callback stored in the native tree.
// Taffy recursion depth tracks `depth`; stack::run keeps it off a short caller stack.
fn layout_tree_boxes(tree: &mut TaffyTree<(u32,Size<f32>)>, ids: &[taffy::tree::NodeId], depth: usize,
    available: Size<AvailableSpace>, callback: MeasureFn, callback_context: *mut c_void) -> Result<Vec<BoxBounds>,i32> {
    let mut measurement_error = false;
    stack::run(depth, || tree.compute_layout_with_measure(ids[0], available, |input, _, context, style| {
        taffy::compute_leaf_layout(input, style, |_, _| 0.0, |known, space| {
            let (node, intrinsic) = context.copied().unwrap_or_default();
            let Some(callback) = callback else {
                return Size { width: known.width.unwrap_or(intrinsic.width), height: known.height.unwrap_or(intrinsic.height) };
            };
            if measurement_error { return Size::ZERO; }
            let (width_kind, available_width) = encode_space(space.width);
            let (height_kind, available_height) = encode_space(space.height);
            let request = Measurement { node, known_mask: u32::from(known.width.is_some()) | (u32::from(known.height.is_some()) << 1),
                width_kind, height_kind, known_width: known.width.unwrap_or(0.0), known_height: known.height.unwrap_or(0.0),
                available_width, available_height };
            let mut result = MeasuredSize::default();
            let code = unsafe { callback(&request, &mut result, callback_context) };
            if code != 0 || !nonnegative(result.width) || !nonnegative(result.height) {
                measurement_error = true;
                return Size::ZERO;
            }
            Size { width: result.width, height: result.height }
        })
    }))?.map_err(|_| 2)?;
    if measurement_error { return Err(4); }
    let mut output = Vec::with_capacity(ids.len());
    for &id in ids {
        let layout = tree.layout(id).map_err(|_| 2)?;
        if ![layout.location.x, layout.location.y].iter().all(|v| v.is_finite())
            || !nonnegative(layout.size.width) || !nonnegative(layout.size.height) { return Err(2); }
        let border=BoxEdges{left:layout.border.left,top:layout.border.top,right:layout.border.right,bottom:layout.border.bottom};
        let content=BoxEdges{left:border.left+layout.padding.left,top:border.top+layout.padding.top,
            right:border.right+layout.padding.right+layout.scrollbar_size.width,bottom:border.bottom+layout.padding.bottom+layout.scrollbar_size.height};
        if ![content.left,content.top,content.right,content.bottom,border.left,border.top,border.right,border.bottom].iter().all(|v|nonnegative(*v)){return Err(2);}
        output.push(BoxBounds{bounds:Bounds { x: layout.location.x, y: layout.location.y, width: layout.size.width, height: layout.size.height },content,border});
    }
    Ok(output)
}

/// Layout is computed in temporary owned storage, then copied atomically on success.
/// Pointers must refer to valid, aligned, nonoverlapping C3-owned slices for this call.
#[no_mangle]
pub unsafe extern "C" fn gpui_taffy_probe_layout(nodes: *const Node, count: u32,
    width: f32, height: f32, output: *mut Bounds, capacity: u32) -> i32 {
    if nodes.is_null() || output.is_null() || count == 0 || count as usize > LIMIT || capacity < count
        || !nonnegative(width) || !nonnegative(height) { return 1; }
    let available = Size { width: AvailableSpace::Definite(width), height: AvailableSpace::Definite(height) };
    match catch_unwind(AssertUnwindSafe(|| solve(std::slice::from_raw_parts(nodes, count as usize), available, None, std::ptr::null_mut()))) {
        Ok(Ok(bounds)) => { copy_out(&bounds, output, capacity) }
        Ok(Err(code)) => code,
        Err(_) => 3, // A Rust unwind never crosses the C ABI; allocation abort is not recoverable.
    }
}

/// The callback and its borrowed context are used synchronously, never retained.
/// The C3 trampoline contains C3 faults; invalid callback output rejects the whole solve.
#[no_mangle]
pub unsafe extern "C" fn gpui_taffy_probe_measured(nodes: *const Node, count: u32, space: *const Space,
    callback: MeasureFn, context: *mut c_void, output: *mut Bounds, capacity: u32) -> i32 {
    if nodes.is_null() || output.is_null() || space.is_null() || callback.is_none() || context.is_null()
        || count == 0 || count as usize > LIMIT || capacity < count { return 1; }
    let width = match decode_space((*space).width_kind, (*space).width) { Ok(value) => value, Err(code) => return code };
    let height = match decode_space((*space).height_kind, (*space).height) { Ok(value) => value, Err(code) => return code };
    match catch_unwind(AssertUnwindSafe(|| solve(std::slice::from_raw_parts(nodes, count as usize), Size { width, height }, callback, context))) {
        Ok(Ok(bounds)) => { copy_out(&bounds, output, capacity) }
        Ok(Err(code)) => code,
        Err(_) => 3,
    }
}

#[no_mangle]
pub extern "C" fn gpui_taffy_probe_abi(field: u32) -> u32 {
    match field {
        0 => 2, // ABI revision
        1 => std::mem::size_of::<Node>() as u32,
        2 => std::mem::align_of::<Node>() as u32,
        3 => std::mem::size_of::<Bounds>() as u32,
        4 => std::mem::align_of::<Bounds>() as u32,
        5 => std::mem::offset_of!(Node, width) as u32,
        6 => std::mem::offset_of!(Node, intrinsic_height) as u32,
        7 => std::mem::size_of::<Measurement>() as u32,
        8 => std::mem::align_of::<Measurement>() as u32,
        9 => std::mem::size_of::<MeasuredSize>() as u32,
        10 => std::mem::size_of::<Space>() as u32,
        _ => 0,
    }
}

mod rich;
mod stack;
