// Copyright 2022 The AccessKit Authors. All rights reserved.
// Licensed under the Apache License, Version 2.0 (found in
// the LICENSE-APACHE file) or the MIT license (found in
// the LICENSE-MIT file), at your option.

#![allow(non_upper_case_globals)]

use accesskit::{Action, ActionData, ActionRequest, ScrollHint, VerticalOffset};
use accesskit_consumer::{
    Node, TextPosition as Position, TextRange as Range, Tree, TreeState, WeakTextRange as WeakRange,
};
use std::sync::{Arc, RwLock, Weak};
use windows::{
    Win32::{
        System::{Com::*, Variant::*},
        UI::Accessibility::*,
    },
    core::*,
};

use crate::{context::Context, util::*};

fn upgrade_range<'a>(weak: &WeakRange, tree_state: &'a TreeState) -> Result<Range<'a>> {
    if let Some(range) = weak.upgrade(tree_state) {
        // gpui-c3 local patch (see PROVENANCE.md): `WeakTextRange::upgrade`
        // resolves each endpoint's run by id without checking that it is
        // still under the range root. After an update moves that run
        // elsewhere, `comparable()` walks past the root and `unwrap()`s
        // `None` (abort in a COM method). Treat such a range as stale.
        let root = range.node();
        if range.start().inner_node().is_descendant_of(root)
            && range.end().inner_node().is_descendant_of(root)
        {
            Ok(range)
        } else {
            Err(element_not_available())
        }
    } else {
        Err(element_not_available())
    }
}

fn upgrade_range_node<'a>(weak: &WeakRange, tree_state: &'a TreeState) -> Result<Node<'a>> {
    if let Some(node) = weak.upgrade_node(tree_state) {
        Ok(node)
    } else {
        Err(element_not_available())
    }
}

fn weak_comparable_position_from_endpoint(
    range: &WeakRange,
    endpoint: TextPatternRangeEndpoint,
) -> Result<&(Vec<usize>, usize)> {
    match endpoint {
        TextPatternRangeEndpoint_Start => Ok(range.start_comparable()),
        TextPatternRangeEndpoint_End => Ok(range.end_comparable()),
        _ => Err(invalid_arg()),
    }
}

fn position_from_endpoint<'a>(
    range: &Range<'a>,
    endpoint: TextPatternRangeEndpoint,
) -> Result<Position<'a>> {
    match endpoint {
        TextPatternRangeEndpoint_Start => Ok(range.start()),
        TextPatternRangeEndpoint_End => Ok(range.end()),
        _ => Err(invalid_arg()),
    }
}

fn set_endpoint_position<'a>(
    range: &mut Range<'a>,
    endpoint: TextPatternRangeEndpoint,
    pos: Position<'a>,
) -> Result<()> {
    match endpoint {
        TextPatternRangeEndpoint_Start => {
            range.set_start(pos);
        }
        TextPatternRangeEndpoint_End => {
            range.set_end(pos);
        }
        _ => {
            return Err(invalid_arg());
        }
    }
    Ok(())
}

fn back_to_unit_start(start: Position, unit: TextUnit) -> Result<Position> {
    match unit {
        TextUnit_Character => {
            // If we get here, this position is at the start of a non-degenerate
            // range, so it's always at the start of a character.
            debug_assert!(!start.is_document_end());
            Ok(start)
        }
        TextUnit_Format => {
            if start.is_format_start() {
                Ok(start)
            } else {
                Ok(start.backward_to_format_start())
            }
        }
        TextUnit_Word => {
            if start.is_word_start() {
                Ok(start)
            } else {
                Ok(start.backward_to_word_start())
            }
        }
        TextUnit_Line => {
            if start.is_line_start() {
                Ok(start)
            } else {
                Ok(start.backward_to_line_start())
            }
        }
        TextUnit_Paragraph => {
            if start.is_paragraph_start() {
                Ok(start)
            } else {
                Ok(start.backward_to_paragraph_start())
            }
        }
        TextUnit_Page => {
            if start.is_page_start() {
                Ok(start)
            } else {
                Ok(start.backward_to_page_start())
            }
        }
        TextUnit_Document => {
            if start.is_document_start() {
                Ok(start)
            } else {
                Ok(start.document_start())
            }
        }
        _ => Err(invalid_arg()),
    }
}

fn move_forward_to_start(pos: Position, unit: TextUnit) -> Result<Position> {
    match unit {
        TextUnit_Character => Ok(pos.forward_to_character_start()),
        TextUnit_Format => Ok(pos.forward_to_format_start()),
        TextUnit_Word => Ok(pos.forward_to_word_start()),
        TextUnit_Line => Ok(pos.forward_to_line_start()),
        TextUnit_Paragraph => Ok(pos.forward_to_paragraph_start()),
        TextUnit_Page => Ok(pos.forward_to_page_start()),
        TextUnit_Document => Ok(pos.document_end()),
        _ => Err(invalid_arg()),
    }
}

fn move_forward_to_end(pos: Position, unit: TextUnit) -> Result<Position> {
    // gpui-c3 local patch (see PROVENANCE.md): from the end of a run that a
    // trailing empty run follows, the consumer returns an index past that
    // empty run. ExpandToEnclosingUnit and Move stored it as a range end, so
    // every later call failed. Keep `pos` (an empty unit) instead.
    let end = move_forward_to_end_unchecked(pos, unit)?;
    if end.to_raw().character_index > end.inner_node().data().character_lengths().len() {
        Ok(pos)
    } else {
        Ok(end)
    }
}

fn move_forward_to_end_unchecked(pos: Position, unit: TextUnit) -> Result<Position> {
    match unit {
        TextUnit_Character => Ok(pos.forward_to_character_end()),
        TextUnit_Format => Ok(pos.forward_to_format_end()),
        TextUnit_Word => Ok(pos.forward_to_word_end()),
        TextUnit_Line => Ok(pos.forward_to_line_end()),
        TextUnit_Paragraph => Ok(pos.forward_to_paragraph_end()),
        TextUnit_Page => Ok(pos.forward_to_page_end()),
        TextUnit_Document => Ok(pos.document_end()),
        _ => Err(invalid_arg()),
    }
}

fn move_backward(pos: Position, unit: TextUnit) -> Result<Position> {
    match unit {
        TextUnit_Character => Ok(pos.backward_to_character_start()),
        TextUnit_Format => Ok(pos.backward_to_format_start()),
        TextUnit_Word => Ok(pos.backward_to_word_start()),
        TextUnit_Line => Ok(pos.backward_to_line_start()),
        TextUnit_Paragraph => Ok(pos.backward_to_paragraph_start()),
        TextUnit_Page => Ok(pos.backward_to_page_start()),
        TextUnit_Document => Ok(pos.document_start()),
        _ => Err(invalid_arg()),
    }
}

fn move_position(
    mut pos: Position,
    unit: TextUnit,
    to_end: bool,
    count: i32,
) -> Result<(Position, i32)> {
    let forward = count > 0;
    // gpui-c3 local patch (see PROVENANCE.md): `i32::MIN.abs()` overflows (panics
    // with overflow checks); client-supplied `count` must not abort.
    // Steps are also capped at `MAX_TEXT_MOVE_STEPS` (more than a bounded
    // document has positions), and the loop stops when a consumer step makes
    // no progress or leaves an index past its run, so a client count of
    // `i32::MAX` cannot spin with the tree read lock held.
    let count = count.unsigned_abs().min(crate::MAX_TEXT_MOVE_STEPS);
    let mut moved = 0i32;
    for _ in 0..count {
        let at_end = if forward {
            pos.is_document_end()
        } else {
            pos.is_document_start()
        };
        if at_end {
            break;
        }
        let next = if forward {
            if to_end {
                move_forward_to_end(pos, unit)
            } else {
                move_forward_to_start(pos, unit)
            }
        } else {
            move_backward(pos, unit)
        }?;
        let length = next.inner_node().data().character_lengths().len();
        if next == pos || next.to_raw().character_index > length {
            break;
        }
        pos = next;
        moved = moved.saturating_add(1);
    }
    if !forward {
        moved = -moved;
    }
    Ok((pos, moved))
}

#[implement(ITextRangeProvider)]
pub(crate) struct PlatformRange {
    context: Weak<Context>,
    state: RwLock<WeakRange>,
}

impl PlatformRange {
    pub(crate) fn new(context: &Weak<Context>, range: Range) -> Self {
        Self {
            context: context.clone(),
            state: RwLock::new(range.downgrade()),
        }
    }

    fn upgrade_context(&self) -> Result<Arc<Context>> {
        upgrade(&self.context)
    }

    fn with_tree_state_and_context<F, T>(&self, f: F) -> Result<T>
    where
        F: FnOnce(&TreeState, &Context) -> Result<T>,
    {
        let context = self.upgrade_context()?;
        let tree = context.read_tree();
        f(tree.state(), &context)
    }

    fn with_tree_state<F, T>(&self, f: F) -> Result<T>
    where
        F: FnOnce(&TreeState) -> Result<T>,
    {
        self.with_tree_state_and_context(|state, _| f(state))
    }

    fn upgrade_node<'a>(&self, tree_state: &'a TreeState) -> Result<Node<'a>> {
        let state = self.state.read().unwrap();
        upgrade_range_node(&state, tree_state)
    }

    fn upgrade_for_read<'a>(&self, tree_state: &'a TreeState) -> Result<Range<'a>> {
        let state = self.state.read().unwrap();
        upgrade_range(&state, tree_state)
    }

    fn read_with_context<F, T>(&self, f: F) -> Result<T>
    where
        F: FnOnce(Range, &Context) -> Result<T>,
    {
        self.with_tree_state_and_context(|tree_state, context| {
            let range = self.upgrade_for_read(tree_state)?;
            f(range, context)
        })
    }

    fn read<F, T>(&self, f: F) -> Result<T>
    where
        F: FnOnce(Range) -> Result<T>,
    {
        self.read_with_context(|range, _| f(range))
    }

    fn write<F, T>(&self, f: F) -> Result<T>
    where
        F: FnOnce(&mut Range) -> Result<T>,
    {
        self.with_tree_state(|tree_state| {
            let mut state = self.state.write().unwrap();
            let mut range = upgrade_range(&state, tree_state)?;
            let result = f(&mut range);
            *state = range.downgrade();
            result
        })
    }

    fn do_action<F>(&self, f: F) -> Result<()>
    where
        for<'a> F: FnOnce(Range<'a>, &Tree) -> ActionRequest,
    {
        let context = self.upgrade_context()?;
        let tree = context.read_tree();
        let range = self.upgrade_for_read(tree.state())?;
        let request = f(range, &tree);
        drop(tree);
        context.do_action(request);
        Ok(())
    }

    // gpui-c3 local patch (see PROVENANCE.md): checked downcast of a
    // client-supplied range. A UIA client can pass a text range from any
    // provider in this process (for example a common file dialog), so an
    // unchecked `as_impl` would reinterpret a foreign object as
    // `PlatformRange`. A foreign range is rejected with `E_INVALIDARG`.
    fn range_param<'a>(other: &'a Ref<ITextRangeProvider>) -> Result<&'a PlatformRange> {
        let outer = required_param(other)?
            .cast_object_ref::<PlatformRange>()
            .map_err(|_| invalid_arg())?;
        Ok(outer)
    }

    fn require_same_context(&self, other: &PlatformRange) -> Result<()> {
        if self.context.ptr_eq(&other.context) {
            Ok(())
        } else {
            Err(invalid_arg())
        }
    }
}

impl Clone for PlatformRange {
    fn clone(&self) -> Self {
        PlatformRange {
            context: self.context.clone(),
            state: RwLock::new(self.state.read().unwrap().clone()),
        }
    }
}

// Some text range methods take another text range interface pointer as a
// parameter. We need to cast these interface pointers to their underlying
// implementations. We assume that AccessKit is the only UIA provider
// within this process. This seems a safe assumption for most AccessKit users.
// gpui-c3 local patch (see PROVENANCE.md): that assumption does not hold
// (common file dialogs, TaskDialog), so `PlatformRange::range_param` checks.

#[allow(non_snake_case)]
impl ITextRangeProvider_Impl for PlatformRange_Impl {
    fn Clone(&self) -> Result<ITextRangeProvider> {
        Ok(self.this.clone().into())
    }

    fn Compare(&self, other: Ref<ITextRangeProvider>) -> Result<BOOL> {
        let other = PlatformRange::range_param(&other)?;
        // gpui-c3 local patch (see PROVENANCE.md): a range equals itself;
        // taking its read lock twice could block behind a queued writer.
        if std::ptr::eq(other, &self.this) {
            return Ok(true.into());
        }
        Ok((self.context.ptr_eq(&other.context)
            && *self.state.read().unwrap() == *other.state.read().unwrap())
        .into())
    }

    fn CompareEndpoints(
        &self,
        endpoint: TextPatternRangeEndpoint,
        other: Ref<ITextRangeProvider>,
        other_endpoint: TextPatternRangeEndpoint,
    ) -> Result<i32> {
        let other = PlatformRange::range_param(&other)?;
        if std::ptr::eq(other, &self.this) {
            // Comparing endpoints within the same range can be done
            // safely without upgrading the range. This allows ATs
            // to determine whether an old range is degenerate even if
            // that range is no longer valid.
            // gpui-c3 local patch (see PROVENANCE.md): `other` is `self`, so
            // take the read lock once; a second shared acquire could block
            // behind a queued writer.
            let state = self.state.read().unwrap();
            let pos = weak_comparable_position_from_endpoint(&state, endpoint)?;
            let other_pos = weak_comparable_position_from_endpoint(&state, other_endpoint)?;
            let result = pos.cmp(other_pos);
            return Ok(result as i32);
        }
        self.require_same_context(other)?;
        self.with_tree_state(|tree_state| {
            let range = self.upgrade_for_read(tree_state)?;
            let other_range = other.upgrade_for_read(tree_state)?;
            if range.node().id() != other_range.node().id() {
                return Err(invalid_arg());
            }
            let pos = position_from_endpoint(&range, endpoint)?;
            let other_pos = position_from_endpoint(&other_range, other_endpoint)?;
            // gpui-c3 local patch (see PROVENANCE.md): no panic in a COM method.
            let result = pos.partial_cmp(&other_pos).ok_or_else(invalid_arg)?;
            Ok(result as i32)
        })
    }

    fn ExpandToEnclosingUnit(&self, unit: TextUnit) -> Result<()> {
        if unit == TextUnit_Document {
            // Handle document as a special case so we can get to a document
            // range even if the current endpoints are now invalid.
            // Based on observed behavior, Narrator needs this ability.
            return self.with_tree_state(|tree_state| {
                let mut state = self.state.write().unwrap();
                let node = upgrade_range_node(&state, tree_state)?;
                *state = node.document_range().downgrade();
                Ok(())
            });
        }
        self.write(|range| {
            let start = range.start();
            if unit == TextUnit_Character && start.is_document_end() {
                // We know from experimentation that some Windows ATs
                // expect ExpandToEnclosingUnit(TextUnit_Character)
                // to do nothing if the range is degenerate at the end
                // of the document.
                return Ok(());
            }
            let start = back_to_unit_start(start, unit)?;
            range.set_start(start);
            if !start.is_document_end() {
                let end = move_forward_to_end(start, unit)?;
                range.set_end(end);
            }
            Ok(())
        })
    }

    fn FindAttribute(
        &self,
        _id: UIA_TEXTATTRIBUTE_ID,
        _value: &VARIANT,
        _backward: BOOL,
    ) -> Result<ITextRangeProvider> {
        // TODO: implement when we support variable formatting (part of rich text)
        // Justification: JUCE doesn't implement this.
        Err(Error::empty())
    }

    fn FindText(
        &self,
        _text: &BSTR,
        _backward: BOOL,
        _ignore_case: BOOL,
    ) -> Result<ITextRangeProvider> {
        // TODO: implement when there's a real-world use case that requires it
        // Justification: Quorum doesn't implement this and is being used
        // by blind students.
        Err(Error::empty())
    }

    fn GetAttributeValue(&self, id: UIA_TEXTATTRIBUTE_ID) -> Result<VARIANT> {
        self.read(|range| match id {
            UIA_IsReadOnlyAttributeId => {
                // TBD: do we ever want to support mixed read-only/editable text?
                let value = range.node().is_read_only();
                Ok(value.into())
            }
            UIA_CaretPositionAttributeId => {
                let mut value = CaretPosition_Unknown;
                if range.is_degenerate() {
                    let pos = range.start();
                    if pos.is_line_start() {
                        value = CaretPosition_BeginningOfLine;
                    } else if pos.is_line_end() {
                        value = CaretPosition_EndOfLine;
                    }
                }
                Ok(value.0.into())
            }
            UIA_CultureAttributeId => Ok(Variant::from(range.language().map(LocaleName)).into()),
            UIA_FontNameAttributeId => {
                let mut buffer = StringBuffer::acquire();
                Ok(
                    Variant::from(range.font_family().map(|s| StrWrapper::new(s, &mut buffer)))
                        .into(),
                )
            }
            UIA_FontSizeAttributeId => {
                Ok(Variant::from(range.font_size().map(|value| value as f64)).into())
            }
            UIA_FontWeightAttributeId => {
                Ok(Variant::from(range.font_weight().map(|value| value as i32)).into())
            }
            UIA_IsItalicAttributeId => Ok(Variant::from(range.is_italic()).into()),
            UIA_BackgroundColorAttributeId => Ok(Variant::from(range.background_color()).into()),
            UIA_ForegroundColorAttributeId => Ok(Variant::from(range.foreground_color()).into()),
            UIA_OverlineStyleAttributeId => {
                Ok(Variant::from(range.overline().map(|d| d.style)).into())
            }
            UIA_OverlineColorAttributeId => {
                Ok(Variant::from(range.overline().map(|d| d.color)).into())
            }
            UIA_StrikethroughStyleAttributeId => {
                Ok(Variant::from(range.strikethrough().map(|d| d.style)).into())
            }
            UIA_StrikethroughColorAttributeId => {
                Ok(Variant::from(range.strikethrough().map(|d| d.color)).into())
            }
            UIA_UnderlineStyleAttributeId => {
                Ok(Variant::from(range.underline().map(|d| d.style)).into())
            }
            UIA_UnderlineColorAttributeId => {
                Ok(Variant::from(range.underline().map(|d| d.color)).into())
            }
            UIA_HorizontalTextAlignmentAttributeId => Ok(Variant::from(range.text_align()).into()),
            UIA_IsSubscriptAttributeId => Ok(Variant::from(
                range
                    .vertical_offset()
                    .map(|o| o == VerticalOffset::Subscript),
            )
            .into()),
            UIA_IsSuperscriptAttributeId => Ok(Variant::from(
                range
                    .vertical_offset()
                    .map(|o| o == VerticalOffset::Superscript),
            )
            .into()),
            // TODO: implement more attributes
            _ => {
                // gpui-c3 local patch (see PROVENANCE.md): propagate, never panic.
                let value = unsafe { UiaGetReservedNotSupportedValue() }?;
                Ok(value.into())
            }
        })
    }

    fn GetBoundingRectangles(&self) -> Result<*mut SAFEARRAY> {
        self.read_with_context(|range, context| {
            let rects = range.bounding_boxes();
            if rects.is_empty() {
                return Ok(std::ptr::null_mut());
            }
            let client_top_left = context.client_top_left()?;
            let mut result = Vec::<f64>::with_capacity(rects.len() * 4);
            for rect in rects {
                result.push(rect.x0 + client_top_left.x);
                result.push(rect.y0 + client_top_left.y);
                result.push(rect.width());
                result.push(rect.height());
            }
            Ok(safe_array_from_f64_slice(&result))
        })
    }

    fn GetEnclosingElement(&self) -> Result<IRawElementProviderSimple> {
        // Revisit this if we eventually support embedded objects.
        let context = self.upgrade_context()?;
        let tree = context.read_tree();
        let id = self.upgrade_node(tree.state())?.id();
        Ok(context.get_or_create_platform_node(id).into_interface())
    }

    fn GetText(&self, _max_length: i32) -> Result<BSTR> {
        // The Microsoft docs imply that the provider isn't _required_
        // to truncate text at the max length, so we just ignore it.
        self.read(|range| {
            let mut buffer = StringBuffer::acquire();
            let mut result = WideString::new(&mut buffer);
            range.write_text(&mut result).unwrap();
            Ok(result.into())
        })
    }

    fn Move(&self, unit: TextUnit, count: i32) -> Result<i32> {
        self.write(|range| {
            let degenerate = range.is_degenerate();
            let start = range.start();
            let start = if degenerate {
                start
            } else {
                back_to_unit_start(start, unit)?
            };
            let (start, moved) = move_position(start, unit, false, count)?;
            if moved != 0 {
                range.set_start(start);
                let end = if degenerate || start.is_document_end() {
                    start
                } else {
                    move_forward_to_end(start, unit)?
                };
                range.set_end(end);
            }
            Ok(moved)
        })
    }

    fn MoveEndpointByUnit(
        &self,
        endpoint: TextPatternRangeEndpoint,
        unit: TextUnit,
        count: i32,
    ) -> Result<i32> {
        self.write(|range| {
            let pos = position_from_endpoint(range, endpoint)?;
            let (pos, moved) =
                move_position(pos, unit, endpoint == TextPatternRangeEndpoint_End, count)?;
            set_endpoint_position(range, endpoint, pos)?;
            Ok(moved)
        })
    }

    fn MoveEndpointByRange(
        &self,
        endpoint: TextPatternRangeEndpoint,
        other: Ref<ITextRangeProvider>,
        other_endpoint: TextPatternRangeEndpoint,
    ) -> Result<()> {
        let other = PlatformRange::range_param(&other)?;
        self.require_same_context(other)?;
        // We have to obtain the tree state and ranges manually to avoid
        // lifetime issues, and work with the two locks in a specific order
        // to avoid deadlock.
        self.with_tree_state(|tree_state| {
            let other_range = other.upgrade_for_read(tree_state)?;
            let mut state = self.state.write().unwrap();
            let mut range = upgrade_range(&state, tree_state)?;
            if range.node().id() != other_range.node().id() {
                return Err(invalid_arg());
            }
            let pos = position_from_endpoint(&other_range, other_endpoint)?;
            set_endpoint_position(&mut range, endpoint, pos)?;
            *state = range.downgrade();
            Ok(())
        })
    }

    fn Select(&self) -> Result<()> {
        self.do_action(|range, tree| {
            let (target_node, target_tree) = tree.state().locate_node(range.node().id()).unwrap();
            ActionRequest {
                action: Action::SetTextSelection,
                target_tree,
                target_node,
                data: Some(ActionData::SetTextSelection(range.to_text_selection())),
            }
        })
    }

    fn AddToSelection(&self) -> Result<()> {
        // AccessKit doesn't support multiple text selections.
        Err(invalid_operation())
    }

    fn RemoveFromSelection(&self) -> Result<()> {
        // AccessKit doesn't support multiple text selections.
        Err(invalid_operation())
    }

    fn ScrollIntoView(&self, align_to_top: BOOL) -> Result<()> {
        self.do_action(|range, tree| {
            let position = if align_to_top.into() {
                range.start()
            } else {
                range.end()
            };
            let (target_node, target_tree) = tree
                .state()
                .locate_node(position.inner_node().id())
                .unwrap();
            ActionRequest {
                action: Action::ScrollIntoView,
                target_tree,
                target_node,
                data: Some(ActionData::ScrollHint(if align_to_top.into() {
                    ScrollHint::TopEdge
                } else {
                    ScrollHint::BottomEdge
                })),
            }
        })
    }

    fn GetChildren(&self) -> Result<*mut SAFEARRAY> {
        // We don't support embedded objects in text.
        Ok(safe_array_from_com_slice(&[]))
    }
}

// Ensures that `PlatformRange` is actually safe to use in the free-threaded
// manner that we advertise via `ProviderOptions`.
#[test]
fn platform_range_impl_send_sync() {
    fn assert_send_sync<T: Send + Sync>() {}
    assert_send_sync::<PlatformRange>();
}

// gpui-c3 local patch (see PROVENANCE.md): a range from another provider in
// the same process must be rejected, not reinterpreted as `PlatformRange`.
#[cfg(test)]
mod gpui_c3_foreign_range_tests {
    use super::*;
    use accesskit::{Node as NodeProvider, NodeId, Role, Tree as TreeData, TreeId, TreeUpdate};
    use windows::Win32::Foundation::{E_INVALIDARG, E_NOTIMPL};

    // Another in-process ITextRangeProvider (stand-in for a common file
    // dialog or TaskDialog range). The payload is zeroed so the pre-patch
    // unchecked cast reads deterministic bytes instead of crashing at random.
    #[implement(ITextRangeProvider)]
    struct ForeignRange {
        _payload: [usize; 16],
    }

    #[allow(non_snake_case)]
    impl ITextRangeProvider_Impl for ForeignRange_Impl {
        fn Clone(&self) -> Result<ITextRangeProvider> {
            Err(E_NOTIMPL.into())
        }
        fn Compare(&self, _: Ref<ITextRangeProvider>) -> Result<BOOL> {
            Err(E_NOTIMPL.into())
        }
        fn CompareEndpoints(
            &self,
            _: TextPatternRangeEndpoint,
            _: Ref<ITextRangeProvider>,
            _: TextPatternRangeEndpoint,
        ) -> Result<i32> {
            Err(E_NOTIMPL.into())
        }
        fn ExpandToEnclosingUnit(&self, _: TextUnit) -> Result<()> {
            Err(E_NOTIMPL.into())
        }
        fn FindAttribute(
            &self,
            _: UIA_TEXTATTRIBUTE_ID,
            _: &VARIANT,
            _: BOOL,
        ) -> Result<ITextRangeProvider> {
            Err(E_NOTIMPL.into())
        }
        fn FindText(&self, _: &BSTR, _: BOOL, _: BOOL) -> Result<ITextRangeProvider> {
            Err(E_NOTIMPL.into())
        }
        fn GetAttributeValue(&self, _: UIA_TEXTATTRIBUTE_ID) -> Result<VARIANT> {
            Err(E_NOTIMPL.into())
        }
        fn GetBoundingRectangles(&self) -> Result<*mut SAFEARRAY> {
            Err(E_NOTIMPL.into())
        }
        fn GetEnclosingElement(&self) -> Result<IRawElementProviderSimple> {
            Err(E_NOTIMPL.into())
        }
        fn GetText(&self, _: i32) -> Result<BSTR> {
            Err(E_NOTIMPL.into())
        }
        fn Move(&self, _: TextUnit, _: i32) -> Result<i32> {
            Err(E_NOTIMPL.into())
        }
        fn MoveEndpointByUnit(
            &self,
            _: TextPatternRangeEndpoint,
            _: TextUnit,
            _: i32,
        ) -> Result<i32> {
            Err(E_NOTIMPL.into())
        }
        fn MoveEndpointByRange(
            &self,
            _: TextPatternRangeEndpoint,
            _: Ref<ITextRangeProvider>,
            _: TextPatternRangeEndpoint,
        ) -> Result<()> {
            Err(E_NOTIMPL.into())
        }
        fn Select(&self) -> Result<()> {
            Err(E_NOTIMPL.into())
        }
        fn AddToSelection(&self) -> Result<()> {
            Err(E_NOTIMPL.into())
        }
        fn RemoveFromSelection(&self) -> Result<()> {
            Err(E_NOTIMPL.into())
        }
        fn ScrollIntoView(&self, _: BOOL) -> Result<()> {
            Err(E_NOTIMPL.into())
        }
        fn GetChildren(&self) -> Result<*mut SAFEARRAY> {
            Err(E_NOTIMPL.into())
        }
    }

    fn text_tree() -> Tree {
        let update = TreeUpdate {
            nodes: vec![
                (NodeId(0), {
                    let mut node = NodeProvider::new(Role::TextInput);
                    node.set_children(vec![NodeId(1)]);
                    node
                }),
                (NodeId(1), {
                    let mut node = NodeProvider::new(Role::TextRun);
                    node.set_value("ab");
                    node.set_character_lengths([1, 1]);
                    node
                }),
            ],
            tree: Some(TreeData::new(NodeId(0))),
            tree_id: TreeId::ROOT,
            focus: NodeId(0),
        };
        Tree::new(update, false)
    }

    fn own_range(tree: &Tree) -> ITextRangeProvider {
        let root = tree.state().root();
        let range = root.document_range();
        PlatformRange::new(&Weak::new(), range).into()
    }

    fn foreign_range() -> ITextRangeProvider {
        ForeignRange { _payload: [0; 16] }.into()
    }

    fn assert_invalid_arg<T: std::fmt::Debug>(result: Result<T>, method: &str) {
        match result {
            Err(error) => assert_eq!(error.code(), E_INVALIDARG, "{method}"),
            Ok(value) => panic!("{method} accepted a foreign range: Ok({value:?})"),
        }
    }

    #[test]
    fn compare_rejects_foreign_range() {
        let tree = text_tree();
        let range = own_range(&tree);
        let foreign = foreign_range();
        assert_invalid_arg(unsafe { range.Compare(&foreign) }, "Compare");
    }

    #[test]
    fn compare_endpoints_rejects_foreign_range() {
        let tree = text_tree();
        let range = own_range(&tree);
        let foreign = foreign_range();
        assert_invalid_arg(
            unsafe {
                range.CompareEndpoints(
                    TextPatternRangeEndpoint_Start,
                    &foreign,
                    TextPatternRangeEndpoint_Start,
                )
            },
            "CompareEndpoints",
        );
    }

    #[test]
    fn move_endpoint_by_range_rejects_foreign_range() {
        let tree = text_tree();
        let range = own_range(&tree);
        let foreign = foreign_range();
        assert_invalid_arg(
            unsafe {
                range.MoveEndpointByRange(
                    TextPatternRangeEndpoint_Start,
                    &foreign,
                    TextPatternRangeEndpoint_Start,
                )
            },
            "MoveEndpointByRange",
        );
    }

    #[test]
    fn own_ranges_still_compare() {
        let tree = text_tree();
        let range = own_range(&tree);
        let copy = unsafe { range.Clone() }.unwrap();
        assert!(unsafe { range.Compare(&range) }.unwrap().as_bool());
        assert!(unsafe { range.Compare(&copy) }.unwrap().as_bool());
        let order = unsafe {
            range.CompareEndpoints(
                TextPatternRangeEndpoint_Start,
                &range,
                TextPatternRangeEndpoint_End,
            )
        }
        .unwrap();
        assert!(order < 0);
    }
}

// gpui-c3 local patch (see PROVENANCE.md): guards in front of
// `accesskit_consumer` text navigation (docs/reviews/accesskit-consumer-sweep-2026-11-13.md).
// No COM: `upgrade_range` and `move_position` are called directly.
#[cfg(test)]
mod gpui_c3_consumer_guard_tests {
    use super::*;
    use accesskit::{Node as NodeProvider, NodeId, Role, Tree as TreeData, TreeId, TreeUpdate};
    use accesskit_consumer::TreeChangeHandler;
    use std::{sync::mpsc, time::Duration};

    struct NoChanges;
    impl TreeChangeHandler for NoChanges {
        fn node_added(&mut self, _: &Node) {}
        fn node_updated(&mut self, _: &Node, _: &Node) {}
        fn focus_moved(&mut self, _: Option<&Node>, _: Option<&Node>) {}
        fn node_removed(&mut self, _: &Node) {}
    }

    fn run(text: &str) -> NodeProvider {
        let mut node = NodeProvider::new(Role::TextRun);
        node.set_value(text);
        node.set_character_lengths(vec![1u8; text.len()]);
        node
    }

    fn document(runs: Vec<NodeProvider>) -> Tree {
        let ids: Vec<_> = (0..runs.len()).map(|i| NodeId(10 + i as u64)).collect();
        let mut root = NodeProvider::new(Role::Document);
        root.set_children(ids.clone());
        let mut nodes = vec![(NodeId(0), root)];
        nodes.extend(ids.into_iter().zip(runs));
        Tree::new(
            TreeUpdate {
                nodes,
                tree: Some(TreeData::new(NodeId(0))),
                tree_id: TreeId::ROOT,
                focus: NodeId(0),
            },
            false,
        )
    }

    // A pre-fix run of `f` may loop for minutes; fail instead of hanging.
    fn within<T: Send + 'static>(name: &str, f: impl FnOnce() -> T + Send + 'static) -> T {
        let (sender, receiver) = mpsc::channel();
        std::thread::spawn(move || {
            let _ = sender.send(f());
        });
        match receiver.recv_timeout(Duration::from_secs(10)) {
            Ok(value) => value,
            Err(mpsc::RecvTimeoutError::Timeout) => panic!("{name} hung for 10 s"),
            Err(_) => panic!("{name} panicked"),
        }
    }

    // Two text inputs; `first` and `second` list their run ids.
    fn two_inputs(first: &[u64], second: &[u64]) -> TreeUpdate {
        let mut root = NodeProvider::new(Role::Window);
        root.set_children(vec![NodeId(1), NodeId(2)]);
        let mut a = NodeProvider::new(Role::TextInput);
        a.set_children(first.iter().map(|id| NodeId(*id)).collect::<Vec<_>>());
        let mut b = NodeProvider::new(Role::TextInput);
        b.set_children(second.iter().map(|id| NodeId(*id)).collect::<Vec<_>>());
        let mut nodes = vec![(NodeId(0), root), (NodeId(1), a), (NodeId(2), b)];
        for id in first.iter().chain(second) {
            nodes.push((NodeId(*id), run(if *id == 11 { "xy" } else { "ab" })));
        }
        TreeUpdate {
            nodes,
            tree: Some(TreeData::new(NodeId(0))),
            tree_id: TreeId::ROOT,
            focus: NodeId(0),
        }
    }

    // Sweep D: a client keeps a range on input 1 while an update moves the
    // same-id run into input 2. Upstream upgrades it; the next `comparable()`
    // walks past the root and `unwrap()`s `None` (abort in a COM method).
    #[test]
    fn upgrade_range_rejects_run_moved_out_of_root() {
        let mut tree = Tree::new(two_inputs(&[10], &[20]), false);
        let weak = tree
            .state()
            .root()
            .children()
            .next()
            .unwrap()
            .document_range()
            .downgrade();
        assert!(upgrade_range(&weak, tree.state()).is_ok());
        tree.update_and_process_changes(two_inputs(&[11], &[20, 10]), &mut NoChanges);
        match upgrade_range(&weak, tree.state()) {
            Err(error) => assert_eq!(error.code(), element_not_available().code()),
            Ok(range) => panic!(
                "stale range upgraded with start run {:?} outside root {:?}",
                range.start().inner_node().id(),
                range.node().id()
            ),
        }
    }

    // Sweep C: `forward_to_format_end` stops making progress after the first
    // format run; `MoveEndpointByUnit(End, Format, i32::MAX)` then spun
    // 2^31 times holding the tree read lock.
    #[test]
    fn move_position_stops_without_progress() {
        let moved = within("Format move", || {
            let mut first = run("ab");
            first.set_language("en");
            let mut second = run("cd");
            second.set_language("fr");
            let tree = document(vec![first, second]);
            let start = tree.state().root().document_start();
            move_position(start, TextUnit_Format, true, i32::MAX).unwrap().1
        });
        assert!((1..=2).contains(&moved), "moved {moved}");
    }

    // Sweep B3/B4 defence: a non-final empty run lets character moves store
    // an index past the run's length and keep counting.
    #[test]
    fn move_position_stops_at_invalid_index() {
        let (index, length, moved) = within("Character move", || {
            let tree = document(vec![run("ab"), run(""), run("cd")]);
            let start = tree.state().root().document_start().forward_to_line_end();
            let (pos, moved) = move_position(start, TextUnit_Character, false, i32::MAX).unwrap();
            let length = pos.inner_node().data().character_lengths().len();
            (pos.to_raw().character_index, length, moved)
        });
        assert!(index <= length, "index {index} > length {length}");
        assert!(moved < 8, "moved {moved}");
    }

    // A bridge-accepted trailing empty run: the end of the previous run is not
    // the document end, so ExpandToEnclosingUnit and Move take a unit end
    // from there. That end must stay inside its run, or the stored range
    // fails the next upgrade (UIA_E_ELEMENTNOTAVAILABLE).
    #[test]
    fn move_forward_to_end_stays_in_run() {
        let tree = document(vec![run("ab"), run("")]);
        let mut pos = tree.state().root().document_start();
        let mut checked = 0;
        for _ in 0..8 {
            if pos.is_document_end() {
                break;
            }
            for unit in [
                TextUnit_Character,
                TextUnit_Format,
                TextUnit_Word,
                TextUnit_Line,
                TextUnit_Paragraph,
                TextUnit_Page,
            ] {
                let end = move_forward_to_end(pos, unit).unwrap();
                let length = end.inner_node().data().character_lengths().len();
                let index = end.to_raw().character_index;
                assert!(index <= length, "unit {unit:?}: index {index} > length {length}");
                checked += 1;
            }
            let next = move_forward_to_end(pos, TextUnit_Character).unwrap();
            if next == pos {
                break;
            }
            pos = next;
        }
        assert!(checked >= 18, "checked {checked}");
    }

    // Valid documents keep upstream counts in both directions.
    #[test]
    fn move_position_counts_valid_characters() {
        let tree = document(vec![run("ab"), run("cd")]);
        let state = tree.state();
        let (end, moved) =
            move_position(state.root().document_start(), TextUnit_Character, false, i32::MAX)
                .unwrap();
        assert_eq!(moved, 4);
        assert!(end.is_document_end());
        let (start, moved) = move_position(end, TextUnit_Character, false, i32::MIN).unwrap();
        assert_eq!(moved, -4);
        assert!(start.is_document_start());
    }
}
