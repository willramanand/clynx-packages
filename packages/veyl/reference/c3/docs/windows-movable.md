# Custom window movement policy

`platform::windowing::Options.movable` controls custom client-chrome drag regions
and disabled minimize/maximize hit fallback. `options()` defaults it to `true`.
Set it to `false` before `Host.open_options` or native option-based creation.
The copied value survives canonical admission and the Host driver boundary.

With movement disabled, a drag region falls back to the client area. Enabled
minimize/maximize/close controls keep their hit behavior. A disabled minimize or
maximize region returns nowhere instead of becoming a caption drag area. Resize
edges still follow the independent `resizable` option. This matches the pinned
Windows `is_movable` policy; it does not prohibit OS commands, programmatic moves
or ordinary native-titlebar behavior.

The native transport uses a private opt-out bit, so existing legacy flags remain
movable. No HWND, native hit code or platform flag enters the public C3 API.
Other OS adapters and live movement/snap qualification remain pending.
