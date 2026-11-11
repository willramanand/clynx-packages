# Pinned development source cache

The public API inventory reads the complete source corpus listed in
[the pinned source index](../config/upstream-api-sources.json). Its cached files
live under ignored `.local/gpui-pinned/`; a fresh clone does not contain them.
The cache supports development review and audit generation. It is not a runtime
dependency, and neither the sync tool nor the lexical inventory executes Rust
source or invokes a Rust build.

From the repository root, provision missing files before checking the inventory:

```powershell
python tools/sync-api-sources.py
python tools/sync-api-sources.py --check
python tools/audit-public-api.py --check
```

Use the available Python 3 interpreter; all sync dependencies are in the standard
library. The sync command contacts only URLs constructed as
`https://raw.githubusercontent.com/<owner>/<repository>/<40-hex-commit>/<source-path>`.
The repository, exact commit, upstream paths, cache paths, SHA256 values and Git
blob identities come from the committed index. Branch names, alternate hosts,
protocol overrides and HTTP redirects are rejected.

Default sync verifies every existing cached file first, then downloads only
missing entries in sorted upstream-path order. An altered cache stops the run
before any fetching. To explicitly replace altered cached bytes with verified
pinned bytes:

```powershell
python tools/sync-api-sources.py --repair
```

Both the manifest SHA256 and the Git blob identity
(`SHA1("blob " + byte_length + NUL + bytes)`) must agree before publication.
Original bytes, line endings, attribution and license comments are preserved.
A failed download, hash check or replacement leaves an existing cache file
untouched. Publication uses a temporary file in the destination directory and an
atomic replacement; temporary files are removed on ordinary failure. Atomicity
is per file, so files successfully fetched earlier in a run remain available if
a later file fails. Individual files are bounded to 16 MiB.

`--check` is offline and performs no cache, directory or generated-output writes.
It fails for missing or changed entries; it does not repair them or update the
index. This makes it suitable after an explicit cache-provisioning step in a
fresh checkout or CI workspace.

For another checkout or a fixture workspace:

```powershell
python tools/sync-api-sources.py --root C:/repos/gpui-c3 --index config/upstream-api-sources.json --check
```

`--root` selects an existing workspace. The index path is relative to that root.
Source and cache paths must be canonical contained POSIX paths; caches must stay
under `.local/`. Traversal, absolute or drive-qualified paths, Windows reserved
names, symlinks and junctions are rejected. The index cannot also be a cache
destination. These checks establish the tool's file-handling conventions; they
do not establish OS sandboxing against concurrent hostile filesystem changes.

Fixture tests use temporary workspaces and fake transport, without network:

```powershell
python tests/tools/test_api_source_sync.py
```

The resulting [API inventory](api-inventory.md) remains a lexical checklist.
Ordinary module and simple export routes can be recorded; macro expansion,
conditional compilation, external exports, aliases and semantic type resolution
remain unresolved where the scanner cannot establish them. Matching names do
not prove implemented behavior, and lexical item totals are not a denominator
for a full-port completion percentage. Reviewed mappings and executed evidence
remain separate from cache integrity and source enumeration.
