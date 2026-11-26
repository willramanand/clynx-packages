# Local prototype candidate packaging

Build the optimized checked prototype against a frozen wave first, then run:

```powershell
./tools/package-prototype.ps1 -Wave build/verification-waves/<wave>/manifest.json -Name <fresh-name> -InternalTestOnly
```

Creates `build/packages/<fresh-name>/`, its zip and a zip SHA-256 sidecar. Existing
outputs are refused. It verifies frozen source and executable hashes, inventories
PE imports using the installed MSVC dumpbin, copies only the executable, seven
declared native DLLs, dependency records and retained attribution, then runs a
bounded headless smoke from the staged folder with only Windows directories in
PATH. Embedded sample assets require no source checkout. Every packaged file
except the package manifest itself has a SHA-256 record inside that manifest.

This is **internal test only**. Complete upstream/transitive notices for the
pinned prebuilt wgpu-native binary are missing from the local dependency records;
the script refuses redistributable packaging. The staged README records the gap,
Windows x64/UCRT/VC runtime and GPU-driver prerequisites, unbundled DXC/compiler
dependencies, and the absence of clean-host/GPU/release qualification. Native DLL
hashes are observations at packaging time; existing build-inputs does not attest
their build-time bytes. Incomplete output is retained on failure for inspection;
choose a new name after correcting the cause.

Focused refusal checks:

```powershell
python -m unittest discover -s tests/tools -p test_package_prototype.py
```
