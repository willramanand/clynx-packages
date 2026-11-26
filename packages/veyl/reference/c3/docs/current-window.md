# Entity-to-current-window lookup

`gpui::app_context{Type}.@with_window(origin, entity_id; window)` resolves an
entity's current retained window and enters its existing checked update scope.
It returns true when the body runs and false when no association exists or the
associated window is closed or already busy. Invalid origins/thread access and
callback faults propagate through the ordinary checked path. Origin and entity
expressions are each evaluated once; temporary scopes close on all exits.

The current window is the latest successfully rendered window that accessed the
entity, or an initial creation-window seed. Lookup reads a direct App-private
map; it does not search retained dependency lists. Successful render capture is
an input to publishing the map after frame commit. Failed rendering does not
advance prior associations. Closing the latest associated window clears that
entry without falling back to a previously rendered window. Root replacement
does not change window identity.

The C3 adaptation seeds an absent entry synchronously when READY entity creation
or reserved insertion publishes successfully inside an active window scope.
Unfinished reservations never seed. This differs from the pinned source's queued
EntityCreated effect, and extends seeding to the C3 insertion path. A separately
published entity can retain its creation seed even if the surrounding render
later fails; other callback effects likewise follow existing engine semantics.

The lazy App map has 256 entries and the active route stack has 64 slots. Seed
admission reserves capacity before caller-owned state or entity leases transfer.
Render admission reserves route slots before committing a frame. Held entries
cannot be reused before cleanup. Entity retirement during capture or commit is
recorded so publication cannot resurrect its association. Entity/window/App and
registry generations protect against redirected lookup after slot reuse.

Nested scopes restore the previous active route on faults and ordinary returns,
and pop it before a requested window removal. App teardown frees private route
storage. No UI type enters core App fields, and no native window, OS focus or
platform qualification is implied.
