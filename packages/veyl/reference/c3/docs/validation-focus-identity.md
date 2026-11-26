# Checked focus identity

T206 follows pinned GPUI key_dispatch.rs reflexive containment and window.rs weak identity behavior. The frozen focus-identity-worker-20261112b1008-input worker snapshot passes four O1 native/portable compiler-check modes, all five existing focus groups, immutable source verification and ownership/lifetime checks. Complete1020-input native/portable four O1 integration modes now pass; see validation-cursors-cache-focus.md.

Live owner self/clone containment succeeds before binding. Logically focused self satisfies contains_focused/within_focused while unmounted; different identities retain committed ancestry. Existing owner/App/Tree/thread/staging/layout checks run first. Old binding-only code fails the new unbound-self regression; corrected modes pass.

WeakFocusHandle.id returns copied identity and equals compares two checked copied identities without upgrading or consuming leases. Tests fill256 leases, compare retired generations against replacement IDs, validate both operands and exercise malformed/future tokens and moved/closed/wrong-thread parents. Two valid different Apps compare false. Parent/registry headers must remain address-stable and alive; a copied identity grants no resource access.

C3 retains explicit clone/take/release, checked weak upgrades and main-thread ownership. Shared FocusInfo uses controlled setters/copied queries instead of Rust's directly writable per-wrapper tab fields; committed tab traversal reads painted snapshots. Immediate action traversal uses the scoped C3 visitor, separately from source deferred Window/global callback machinery. No broad native focus/IME/accessibility qualification or full exported-API percentage is claimed.
