# Missing-grapheme reporting lifecycle

`TextSystem` provides a generation-scoped reporting channel with one explicitly
owned `MissingGlyphReceiver`. Reports copy up to256 UTF8 bytes and a proportional
or monospace class; class participates in equality. Empty, control-containing and
multiscalar strings are valid. The byte bound is a C3 adaptation.

`take_missing_glyph_receiver` writes an empty caller handle once and returns false
on subsequent attempts. Receiver assignment aliases that owner; explicit
`take`, `release` and `dispose` control it. Release permanently closes/drains the
channel and expires aliases. A live receiver prevents parent close. All operations
retain parent identity, address and main-thread checks with compiler safety off.

Polling fills a nonempty caller slice, returning `READY`, `PENDING` or `CLOSED`
and a count. Work is bounded to1024 raw entries; duplicate/stale-only work returns
pending. Excess queued entries remain for later calls. Queue and dedup history
each hold1024 entries. Within-call producer dedup preserves first-seen order;
queue overflow drops the remaining send tail without retry. Receiver history is
FIFO, and duplicate sightings do not refresh eviction order.

Enable installs a service-local private sink without resetting history. Disable
detaches and advances reporting generation. Reset leaves old entries physically
queued until polling filters them, preserving source overflow behavior. Successful
provider/font changes reset once; failed changes, identical-provider replacement
and empty font additions preserve reporting state. Explicit clear and primary
fallback replacement also reset, as C3 extensions. Generation overflow rejects
before configuration mutation or sink detachment.

The pinned Windows DirectWrite implementation inherits an empty sink hook.
Synthetic injection demonstrates channel delivery and independent service hooks;
ordinary Windows shaping does not establish missing-grapheme detection. App
callback replacement, subscriptions and foreground delivery remain a separate
integration package. The implementation is main-thread owned and uses explicit
nonblocking polls; it does not claim Rust shared ownership or an async receiver.

See [verification](validation-history.md#validation-t160-t162). Broad platform, font/language, IME,
accessibility and performance qualification remains deferred.
