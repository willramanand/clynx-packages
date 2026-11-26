# Named asset sources

`assets::Source` maps canonical relative names to immutable owned binary blobs,
or reports MISSING. A found zero-byte asset is a real Blob and differs from a
missing asset. Source and Blob use explicit clone/take/release and checked weak
upgrades. Assignment aliases a lease. SourceRegistry and Registry stay on their
main thread, remain address-stable, and outlive every handle/context access.
Closing a registry with live owners rejects.

`assets::memory(sources,items)` copies all names and binary bytes before returning
a source; embedded input may then be changed or released. Duplicate or invalid
names, byte limits and source admission failure preserve caller input and publish
no partial source. `assets::empty` matches the default GPUI source's missing load
and empty list behavior. Normal source operations perform no filesystem/network
access; a custom provider controls its own loading work.

```c3
assets::SourceRegistry sources; sources.init()!!;
assets::Registry blobs; blobs.init()!!;
assets::Item[1] items={{"icons/play.svg",icon_xml_bytes}};
assets::Source source=assets::memory(&sources,items[..])!!;
assets::Blob data=source.load(&blobs,"icons/play.svg")!!;
char[] copy=mem::new_array(char,(sz)data.size()!!);
(void)data.copy_bytes(copy)!!;
data.release()!!;
// Use the caller-owned copy; no slice borrowed from blob storage escapes.
mem::free(copy);
source.release()!!;
blobs.close()!!; sources.close()!!;
```

Names contain at most 256 UTF8 bytes. Empty load names, leading/repeated/trailing
slashes, `.`/`..` components, backslashes, colons, NUL/control bytes and malformed
UTF8 reject. Empty or slash-terminated list prefixes are allowed. These are
identifier rules, not filesystem isolation. Name values copy their bytes;
`copy_text` writes caller-owned text. Embedded listing uses lexical prefix matching.
Custom providers define which names match their query. Lists contain valid unique
names sorted by UTF8 bytes and publish only after the callback and output-capacity
checks succeed. The maximum result is 64 names. Individual blobs are bounded to
32 MiB; one embedded snapshot contains at most 64 assets/64 MiB of source bytes.

Typed `assets::provider::adopt{Type}` consumes the model only after successful
source admission. A model with a disposer requires explicit adoption; plain models
may use `create`. Private adapters erase the typed callbacks, and final source
retirement calls the model's explicit disposer once. User-owned nested resources
still need an appropriate disposer; no compiler-enforced move is promised.

The load callback receives `Type*`, a copied Name and a LoadContext, and returns a
fallible found flag. For found=true, call exactly one of `context.write(bytes)`
or `context.clone_blob(blob)`. The former copies bytes into the requested Blob
registry; the latter explicitly clones an existing blob in that registry. For
found=false, write nothing. The list callback receives a ListContext and calls
`add(path)` for each result. Callback faults propagate; caught sink faults poison
publication, and partial owned outputs are released. Model side effects are not
rolled back. Callback model pointers must not outlive their call.

A temporary independent source lease pins the model through the callback, so
external owners may retire without destroying a running payload. Load/list scopes
validate registry identity, monotonic serial, thread and call kind. Saved scopes
expire before output cleanup and provider disposal. Recursive calls in the same
source registry and lifecycle mutation during a callback reject with BUSY; separate
registries may call one another. Scoped output does not rely on C3 destructors.

This is a synchronous main-thread adaptation of GPUI AssetSource.load/list.
Thread-safe Send/Sync providers, generic asynchronous Asset/CachedLoad tasks,
URI/file services and App-global asset integration remain separate.
[SVG caching](svg-cache.md) builds on this source layer; see
[T105 evidence](validation-history.md#validation-t105).
