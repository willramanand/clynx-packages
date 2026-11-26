# Portable accessibility semantics

`accessibility::Store` is an address-stable main-thread owner tied to an App.
Build semantic frames transactionally, then copy a self-contained Snapshot into
caller-owned storage. Snapshots remain readable after the Store and App close;
their actions require a live checked Store. Keep large snapshots on the heap.

The model includes all 182 pinned AccessKit roles and 22 actions, copied optional
states, strings, numeric/set/table properties, relations, logical/device bounds,
authored text-run character lengths and selection. Character lengths count UTF8
bytes per authored character unit. Absent, false and mixed states stay distinct.
Numeric source values are preserved rather than silently clamped.

Caller keys determine stable node IDs. Removal/reintroduction changes incarnation;
action stamps include tree, revision and incarnation. Invalid topology, references,
UTF8, numbers, focus, selection or capacity reject the entire staged frame.
Previous nodes and listeners remain committed after failure.

Typed action callbacks use explicit adoption for resources and checked scoped
views. Dispatch validates advertised actions and payload kinds. Unhandled
Click/Focus/Blur can return a copied fallback description for the caller to apply;
the portable model does not pretend to change native focus.

`request_active` represents an activation/deactivation event and requests a fresh
App frame, including repeated activation. Invoke it on new demand, rather than
on every poll. Forced-disabled stores remain non-demanding.

This is the portable semantic foundation. Native UIA delivery, automatic Tree
generation and live assistive-technology qualification are separate work.
AccessKit and Chromium notices accompany the adapted definitions in
[the source directory](../src/accessibility/LICENSE.AccessKit-MIT).
