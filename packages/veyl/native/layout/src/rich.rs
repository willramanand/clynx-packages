//! Private rich packets. Style mapping follows pinned GPUI's taffy.rs.
//! GPUI layout-conversion reference: Copyright 2022-2025 Zed Industries, Inc.,
//! Apache-2.0; retained notice: third_party/gpui/LICENSE-APACHE.txt.
use super::*;
use taffy::geometry::Point;
use taffy::style::{Overflow,CheapCloneStr};

#[repr(C)]
#[derive(Clone, Copy)]
pub struct Value { kind: u32, value: f32 }
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Edges { left: Value, top: Value, right: Value, bottom: Value }
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Placement { kind: u32, value: i32 }
#[repr(C)]
pub struct RichStyle {
    display: u32, direction: u32, wrap: u32, position: u32,
    overflow_x: u32, overflow_y: u32,
    align_items: u32, align_self: u32, align_content: u32, justify_content: u32,
    columns: u32, rows: u32, column_min: u32, row_min: u32,
    width: Value, height: Value, min_width: Value, min_height: Value, max_width: Value, max_height: Value, basis: Value,
    margin: Edges, inset: Edges, padding: Edges, border: Edges,
    gap_x: Value, gap_y: Value,
    scrollbar_width: f32, grow: f32, shrink: f32, aspect_ratio: f32, has_aspect_ratio: u32,
    column_start: Placement, column_end: Placement, row_start: Placement, row_end: Placement,
}
#[repr(C)]
pub struct RichNode { parent: u32, style: RichStyle }

fn value(v: Value, auto: bool, signed: bool) -> Result<(), i32> {
    if v.kind > 2 || (!auto && v.kind == 0) || !v.value.is_finite()
        || (!signed && v.value < 0.0) || (v.kind == 0 && v.value != 0.0) { return Err(1); }
    Ok(())
}
fn dimension(v: Value) -> Result<Dimension, i32> {
    value(v, true, false)?;
    Ok(match v.kind { 0 => auto(), 1 => length(v.value), _ => percent(v.value) })
}
fn lpa(v: Value, signed: bool) -> Result<LengthPercentageAuto, i32> {
    value(v, true, signed)?;
    Ok(match v.kind { 0 => auto(), 1 => length(v.value), _ => percent(v.value) })
}
fn metric(v: Value, absolute: bool) -> Result<LengthPercentage, i32> {
    value(v, false, false)?;
    if absolute && v.kind != 1 { return Err(1); }
    Ok(if v.kind == 1 { length(v.value) } else { percent(v.value) })
}
fn edges_auto(e: Edges) -> Result<Rect<LengthPercentageAuto>, i32> {
    Ok(Rect { left: lpa(e.left,true)?, right: lpa(e.right,true)?, top: lpa(e.top,true)?, bottom: lpa(e.bottom,true)? })
}
fn edges_metric(e: Edges, absolute: bool) -> Result<Rect<LengthPercentage>, i32> {
    Ok(Rect { left: metric(e.left,absolute)?, right: metric(e.right,absolute)?, top: metric(e.top,absolute)?, bottom: metric(e.bottom,absolute)? })
}
fn align(v: u32) -> Result<AlignItems, i32> {
    Ok(match v {
        0 => AlignItems::default(), 1 => AlignItems::START, 2 => AlignItems::END,
        3 => AlignItems::FLEX_START, 4 => AlignItems::FLEX_END, 5 => AlignItems::CENTER,
        6 => AlignItems::BASELINE, 7 => AlignItems::STRETCH, _ => return Err(1),
    })
}
fn content(v: u32) -> Result<AlignContent, i32> {
    Ok(match v {
        0 => AlignContent::default(), 1 => AlignContent::START, 2 => AlignContent::END,
        3 => AlignContent::FLEX_START, 4 => AlignContent::FLEX_END, 5 => AlignContent::CENTER,
        6 => AlignContent::STRETCH, 7 => AlignContent::SPACE_BETWEEN,
        8 => AlignContent::SPACE_EVENLY, 9 => AlignContent::SPACE_AROUND, _ => return Err(1),
    })
}
fn overflow(v: u32) -> Result<Overflow, i32> {
    Ok(match v { 0 => Overflow::Visible, 1 => Overflow::Clip, 2 => Overflow::Hidden, 3 => Overflow::Scroll, _ => return Err(1) })
}
fn placement(v: Placement) -> Result<GridPlacement, i32> {
    Ok(match v.kind {
        0 if v.value == 0 => GridPlacement::Auto,
        1 if v.value != 0 && (-65..=65).contains(&v.value) => line(v.value as i16),
        2 if (1..=64).contains(&v.value) => span(v.value as u16),
        _ => return Err(1),
    })
}
fn template<S: CheapCloneStr>(count: u32, minimum: u32) -> Result<Vec<GridTemplateComponent<S>>, i32> {
    if count > 64 || minimum > 2 { return Err(1); }
    if count == 0 { return Ok(vec![]); }
    let track: TrackSizingFunction = match minimum {
        0 => minmax(length(0.0_f32),fr(1.0_f32)),
        1 => minmax(min_content(),fr(1.0_f32)),
        _ => minmax(length(0.0_f32),max_content()),
    };
    Ok(vec![repeat(count as u16,vec![track])])
}
fn style(s: &RichStyle) -> Result<Style, i32> {
    if s.display > 3 || s.direction > 3 || s.wrap > 2 || s.position > 1 || s.has_aspect_ratio > 1
        || ![s.scrollbar_width,s.grow,s.shrink,s.aspect_ratio].iter().all(|v| nonnegative(*v))
        || (s.has_aspect_ratio == 0 && s.aspect_ratio != 0.0) || (s.has_aspect_ratio == 1 && s.aspect_ratio <= 0.0) { return Err(1); }
    Ok(Style {
        display: match s.display { 0 => Display::Flex, 1 => Display::Grid, 2 => Display::None, _ => Display::Block },
        flex_direction: match s.direction { 0 => FlexDirection::Row, 1 => FlexDirection::Column, 2 => FlexDirection::RowReverse, _ => FlexDirection::ColumnReverse },
        flex_wrap: match s.wrap { 0 => FlexWrap::NoWrap, 1 => FlexWrap::Wrap, _ => FlexWrap::WrapReverse },
        position: if s.position == 0 { Position::Relative } else { Position::Absolute },
        overflow: Point { x: overflow(s.overflow_x)?, y: overflow(s.overflow_y)? },
        scrollbar_width: s.scrollbar_width,
        size: Size { width: dimension(s.width)?, height: dimension(s.height)? },
        min_size: Size { width: lpa(s.min_width,false)?, height: lpa(s.min_height,false)? },
        max_size: Size { width: lpa(s.max_width,false)?, height: lpa(s.max_height,false)? },
        aspect_ratio: (s.has_aspect_ratio == 1).then_some(s.aspect_ratio),
        inset: edges_auto(s.inset)?, margin: edges_auto(s.margin)?, padding: edges_metric(s.padding,false)?, border: edges_metric(s.border,true)?,
        align_items: align(s.align_items)?, align_self: if s.align_self == 0 { None } else { Some(align(s.align_self)?) },
        align_content: content(s.align_content)?, justify_content: content(s.justify_content)?,
        gap: Size { width: metric(s.gap_x,false)?, height: metric(s.gap_y,false)? },
        flex_basis: dimension(s.basis)?, flex_grow: s.grow, flex_shrink: s.shrink,
        grid_template_columns: template(s.columns,s.column_min)?, grid_template_rows: template(s.rows,s.row_min)?,
        grid_column: Line { start: placement(s.column_start)?, end: placement(s.column_end)? },
        grid_row: Line { start: placement(s.row_start)?, end: placement(s.row_end)? },
        ..Default::default()
    })
}

/// Fixed-layout private packets and borrowed callbacks; output is success-only.
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_layout_compute(nodes: *const RichNode, count: u32, space: *const Space,
    callback: MeasureFn, context: *mut c_void, output: *mut Bounds, capacity: u32) -> i32 {
    if nodes.is_null() || output.is_null() || space.is_null() || callback.is_none() || context.is_null()
        || count == 0 || count as usize > LIMIT || capacity < count { return 1; }
    let width = match decode_space((*space).width_kind,(*space).width) { Ok(value) => value, Err(code) => return code };
    let height = match decode_space((*space).height_kind,(*space).height) { Ok(value) => value, Err(code) => return code };
    match catch_unwind(AssertUnwindSafe(|| -> Result<Vec<Bounds>,i32> {
        let nodes = std::slice::from_raw_parts(nodes,count as usize);
        let mut parents = Vec::with_capacity(nodes.len());
        let mut styles = Vec::with_capacity(nodes.len());
        for node in nodes { parents.push(node.parent); styles.push(style(&node.style)?); }
        let intrinsic = vec![Size::ZERO;nodes.len()];
        solve_tree(&parents,&styles,&intrinsic,Size { width,height },callback,context)
    })) {
        Ok(Ok(bounds)) => { std::ptr::copy_nonoverlapping(bounds.as_ptr(),output,bounds.len()); 0 },
        Ok(Err(code)) => code,
        Err(_) => 3,
    }
}
#[no_mangle]
pub extern "C" fn gpui_c3_layout_abi(field: u32) -> u32 {
    use std::mem::{size_of,align_of,offset_of};
    match field {
        0 => 1,
        1 => size_of::<RichNode>() as u32, 2 => align_of::<RichNode>() as u32,
        3 => size_of::<RichStyle>() as u32, 4 => offset_of!(RichNode,style) as u32,
        5 => (offset_of!(RichNode,style)+offset_of!(RichStyle,width)) as u32,
        6 => (offset_of!(RichNode,style)+offset_of!(RichStyle,padding)) as u32,
        7 => (offset_of!(RichNode,style)+offset_of!(RichStyle,column_start)) as u32,
        8 => size_of::<Measurement>() as u32, 9 => size_of::<Space>() as u32, 10 => size_of::<Bounds>() as u32,
        _ => 0,
    }
}
