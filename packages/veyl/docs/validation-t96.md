# T96: font family/face selection and explicit progress baseline

Executed 2026-11-10 on Windows x64. Copied `text::Font` selectors flow through
label intrinsic measurement/rasterization and editable caret/selection/hit
geometry. DirectWrite resolves the requested installed primary family before
creating the selected format. The public value is independent of native COM
objects; atlas keys contain canonical family/weight/slant/stretch.

Portable checked and unchecked runs execute copied temporary/Unicode names,
canonical defaults and trailing-byte independence, malformed UTF8/control/length/
weight/enum rejection, frame admission rollback and copied selector lifetime.
Windows CPU runs query the actual selected format attributes, distinguish default,
Arial, bold, italic and stretch cache entries, verify shared text storage, compare
actual face metrics and matching caret/selection/hit geometry, and render an
editable frame with the selected copied face. A nonexistent primary family leaves
atlas packing/cache/string state and the previous committed field snapshot intact.
Native collection/format/layout cleanup returns the tracked COM count to zero.

`tools/check-portable.ps1` and its `-Unchecked` variant pass. The complete
`tools/check.ps1 -Headless` passes checked/unchecked execution, generated bindings,
nine tooling regressions, 30 independent DirectWrite SDK facts, existing WIC/wgpu
ABI checks and 43 expected compile-time rejections. Final checked application and
check executables build. No native windows or GPU presentation are required.

The [progress ledger](port-progress.json) fixes a 100-capability GPUI-core planning
baseline, with 90 Windows/shared milestones. Kit and the future bundle/VM/QuickJS/
C API/backdrop-material product layers are excluded. T96 advances the initial
45/100 baseline to 46/100, and Windows/shared work from 45/90 to 46/90 (rounded
50% to 51%). These are equally weighted planning estimates, not exported-symbol
audit coverage, hours completed or release readiness. The transitive API audit
remains incomplete and its percentage remains unset. Scope revisions require an
explicit baseline version/rescore; missing work cannot be dropped to reach 100%.

Installed fonts only: no font files are bundled/registered by this slice. Rich
runs/wrapping/axes/features, native macOS/Linux text, live typography/IME/clipboard/
multi-window/DPI review, accessibility and broad performance remain unqualified.
