# Draw opacity

`Element.opacity(alpha)` sets an optional0..1factor; `clear_opacity()` returns to
an absent local factor. `ui::style::Refinement.with_opacity(alpha)` participates
in normal explicit-field merging, including zero. It is a paint property, so
zero does not remove a node from layout, focus or hit testing.

Ancestors multiply per-primitive alpha. Deferred drawing uses full original path
ancestry. Text, images, paths, shadows, custom paint and focus output share that
paint boundary. This matches multiplicative GPUI element opacity; it does not
create an isolated offscreen compositing group. Gradient alpha is distinct from
overloaded shader geometry. Cached views include ancestor opacity in their key
and replay their already shaded copied packets once.

Direct Scene callers can scope appended drawing:

```c3
scene.@opacity(0.5)
{
    scene.quad({0,0,20,20},ui::rgb(0xff0000))!;
    scene.@opacity(0.5) { scene.quad({8,8,20,20},ui::rgb(0x0000ff))!; }!;
}!;
```

The scoped operation affects appended packets and also closes on a fault or
nonlocal return; a failed outer Tree frame still keeps the committed Scene.
Keep Scene storage stable through the scoped call. No assignment retain,
implicit destruction, compiler-enforced move or memory-safety guarantee is added.

See [interaction validation](validation-windows-interaction.md) for actual cache,
CPU and offscreen GPU evidence. Full layers/transforms/platform surfaces remain.
