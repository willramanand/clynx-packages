// Copyright 2021 The AccessKit Authors. All rights reserved.
// Licensed under the Apache License, Version 2.0 (found in
// the LICENSE-APACHE file) or the MIT license (found in
// the LICENSE-MIT file), at your option.

mod context;
mod filters;
mod node;
mod text;
mod util;
mod window_handle;

mod adapter;
pub use adapter::{Adapter, QueuedEvents};
// gpui-c3 local patch (see PROVENANCE.md): bounded client input.
pub use context::RejectedRequests;

/// The longest `IValueProvider::SetValue`
/// string, in UTF-16 code units, that is converted and forwarded to the
/// action handler. Longer or ill-formed (unpaired surrogate) input is
/// rejected with `E_INVALIDARG` before any conversion or allocation and
/// counted in [`Adapter::rejected_requests`].
// gpui-c3 local patch (see PROVENANCE.md).
pub const MAX_SET_VALUE_UTF16_UNITS: usize = 2048;

/// The most unit steps one `ITextRangeProvider::Move` or
/// `MoveEndpointByUnit` call takes, whatever the client `count`. Above the
/// number of text positions a bounded tree can hold; the bridge asserts that
/// at compile time.
// gpui-c3 local patch (see PROVENANCE.md).
pub const MAX_TEXT_MOVE_STEPS: u32 = 16384;

mod subclass;
pub use subclass::SubclassingAdapter;

pub use windows::Win32::Foundation::{HWND, LPARAM, LRESULT, WPARAM};

#[cfg(test)]
mod tests;
