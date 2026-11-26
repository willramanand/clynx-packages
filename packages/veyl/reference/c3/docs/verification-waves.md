# Frozen verification waves

A wave captures a ready set of project inputs so a milestone can build while the
next changes add or edit live source files. It freezes source membership and
bytes; it does not freeze the operating system, compiler, Windows SDK, build
orchestration scripts or pinned native dependency caches.

Freeze after the contributing workers declare their changes ready. Keep source
and configuration edits paused until the command returns:

```powershell
pwsh -File tools/freeze-check-wave.ps1 -Name text-milestone-1
```

The command creates `build/verification-waves/text-milestone-1/inputs/` and
publishes `manifest.json` last. A safe simple name contains letters, digits,
underscores or hyphens, starts with a letter/digit, and is at most 64 characters.
An existing directory is refused, including an interrupted unpublished wave.
The command never removes or overwrites a previous wave.
It runs `tools/check-layers.py` on the workspace before capture and on the
captured `inputs/` before publishing, and publishes nothing on a violation; the
manifest records `layer_check: "passed"`, and suites refuse a wave without it
(waves frozen before this gate must be refrozen). The stamp is a local staleness
marker that anyone can edit by hand, not a trust boundary.

Run one or more suites against that manifest:

```powershell
$wave = 'build/verification-waves/text-milestone-1/manifest.json'
pwsh -File tools/check-runtime.ps1 -Wave $wave
pwsh -File tools/check-runtime.ps1 -Wave $wave -Unchecked
pwsh -File tools/check-portable.ps1 -Wave $wave
pwsh -File tools/check-text-system.ps1 -Wave $wave
pwsh -File tools/check-color-pixels.ps1 -Wave $wave
pwsh -File tools/check-wrapped-pixels.ps1 -Wave $wave
```

Each suite verifies the membership digest and every captured file's SHA256
before building. Inputs are read-only snapshots. Output directories are isolated
as `build/verification-waves/<name>/results/<suite>/<checked|unchecked>/`.
Different waves, suites and safety modes do not overwrite each other's outputs;
do not run two copies of the same suite and safety mode for one wave concurrently.
The runtime suite also separates target names in its suite directory.
Compiler source arguments use paths relative to the snapshot input root to keep
Windows process command lines compact. Only compilation temporarily changes the
working directory; a `finally` scope restores it on success or failure. Compiler,
output, native library and runtime DLL paths remain absolute.

Omitting `-Wave` preserves each script's existing live configuration, discovery
and output behavior. A later live `.c3` file does not enter an older wave, even if
it sits in a selected directory. A later live config change also does not change
that wave's selected sources or targets.

The manifest records schema version 1, the original Git HEAD, frozen project
config, exact runtime source/test/entry lists for each implemented target, exact
portable source membership, auxiliary test inputs, a source-membership digest,
and each copied file's original path, snapshot path and SHA256. Dirty ready-set
bytes are captured as they exist; the recorded HEAD identifies the base revision
and does not imply a clean checkout. All test `.c3` files are available for the
focused native and GPU entry points. Native adapter/verification C/C++ sources,
test packet C files, recursively quoted project headers/includes, and literal
C3 `$embed` inputs such as fixture fonts and renderer shaders retain their
relative hierarchy. Dependency caches and the rest of the repository are not
copied.

Native kernels and runtime DLL dependencies still build/resolve from the original
workspace. The Windows adapter receives snapshot-relative native/ABI paths and
the snapshot input root for its packet tests. This keeps project C/C++ inputs in
the same wave while preserving pinned Rust dependency builds. Project directory
paths must stay inside the workspace; linked/reparse-point paths are rejected.

Snapshots are a reproducibility aid, not OS sandboxing or a security boundary.
They do not establish platform, performance, IME, accessibility or GPU
qualification. A suite reports only what actually ran against that wave.

Focused fixture checks run without compiling project code or creating a window:

```powershell
python -m unittest discover -s tests/tools -p test_verification_wave.py -v
```
